data "aws_ami" "application" {
  count  = var.enable_application ? 1 : 0
  owners = ["amazon"]

  filter {
    name   = "image-id"
    values = [coalesce(var.deployment_ami_id, "ami-00000000000000000")]
  }

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

data "aws_ecr_image" "frontend" {
  count           = var.enable_application ? 1 : 0
  repository_name = aws_ecr_repository.frontend.name
  image_tag       = var.initial_release_tag
}

data "aws_ecr_image" "backend" {
  count           = var.enable_application ? 1 : 0
  repository_name = aws_ecr_repository.backend.name
  image_tag       = var.initial_release_tag
}

resource "aws_launch_template" "application" {
  count = var.enable_application ? 1 : 0

  name_prefix   = "${var.project_name}-"
  description   = "Production Compose bootstrap; release versions owned by Member B"
  image_id      = data.aws_ami.application[0].id
  instance_type = var.instance_type

  iam_instance_profile {
    name = aws_iam_instance_profile.application.name
  }

  network_interfaces {
    device_index                = 0
    associate_public_ip_address = false
    delete_on_termination       = true
    security_groups             = [aws_security_group.application.id]
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2 # Containers need the instance role through IMDSv2.
  }

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = 12
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  credit_specification {
    cpu_credits = "standard"
  }

  tag_specifications {
    resource_type = "instance"
    tags = {
      Name    = "${var.project_name}-application"
      Project = var.project_name
    }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Project = var.project_name }
  }

  user_data = base64encode(templatefile("${path.module}/user-data.sh.tftpl", {
    release_tag             = var.initial_release_tag
    aws_region              = var.aws_region
    registry_url            = "${var.aws_account_id}.dkr.ecr.${var.aws_region}.amazonaws.com"
    frontend_repository_url = aws_ecr_repository.frontend.repository_url
    backend_repository_url  = aws_ecr_repository.backend.repository_url
    compose_base64          = filebase64("${path.module}/../docker-compose.prod.yml")
    environment_base64 = base64encode(join("\n", [
      "AWS_REGION=${var.aws_region}",
      "TABLE_NAME=${var.table_name}",
      "PUBLIC_BASE_URL=https://${var.application_domain_name}",
      ""
    ]))
  }))

  lifecycle {
    # B owns the release user data and version description after initial creation.
    ignore_changes = [user_data, description]
  }

  # A missing initial image must fail before any application instance can launch.
  depends_on = [data.aws_ecr_image.frontend, data.aws_ecr_image.backend]
}

resource "aws_autoscaling_group" "application" {
  count = var.enable_application ? 1 : 0

  name                      = "${var.project_name}-asg"
  min_size                  = 2
  desired_capacity          = 2
  max_size                  = 4
  vpc_zone_identifier       = [aws_subnet.private_a.id, aws_subnet.private_b.id]
  target_group_arns         = [aws_lb_target_group.frontend[0].arn, aws_lb_target_group.backend[0].arn]
  health_check_type         = "ELB"
  health_check_grace_period = 600
  default_instance_warmup   = 300
  min_elb_capacity          = 2
  wait_for_capacity_timeout = "20m"
  # A new account's service role can take time to propagate; still require healthy capacity.
  ignore_failed_scaling_activities = true

  launch_template {
    id      = aws_launch_template.application[0].id
    version = aws_launch_template.application[0].latest_version
  }

  instance_refresh {
    strategy = "Rolling"
    preferences {
      min_healthy_percentage = 100
      max_healthy_percentage = 150
      instance_warmup        = 300
      skip_matching          = true
    }
  }

  tag {
    key                 = "Project"
    value               = var.project_name
    propagate_at_launch = true
  }

  lifecycle {
    # Scaling owns capacity; B owns the numeric version after initial provisioning.
    ignore_changes = [desired_capacity, launch_template[0].version]
  }

  depends_on = [
    aws_lb_listener.http,
    aws_lb_listener.https,
    aws_lb_listener_rule.backend,
    aws_route.private_a_internet,
    aws_route.private_b_internet,
    aws_route.public_internet,
    aws_route_table_association.public_a,
    aws_route_table_association.public_b,
    aws_route_table_association.private_a,
    aws_route_table_association.private_b,
    aws_vpc_security_group_egress_rule.application_https,
    aws_vpc_security_group_egress_rule.alb_frontend,
    aws_vpc_security_group_egress_rule.alb_backend,
    aws_vpc_security_group_ingress_rule.frontend,
    aws_vpc_security_group_ingress_rule.backend,
    aws_iam_role_policy.ec2,
    aws_vpc_endpoint.dynamodb,
    aws_vpc_endpoint.s3
  ]
}

resource "aws_autoscaling_policy" "cpu" {
  count = var.enable_application ? 1 : 0

  name                   = "${var.project_name}-cpu"
  autoscaling_group_name = aws_autoscaling_group.application[0].name
  policy_type            = "TargetTrackingScaling"

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }
    target_value = 60
  }
}
