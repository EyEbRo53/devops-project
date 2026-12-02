# Delegate this hostname to these nameservers before the first full apply.
resource "aws_route53_zone" "application" {
  count = var.manage_application_dns ? 1 : 0

  name = var.application_domain_name
}

resource "aws_acm_certificate" "application" {
  count = var.manage_application_dns ? 1 : 0

  domain_name       = var.application_domain_name
  validation_method = "DNS"

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_route53_record" "certificate_validation" {
  count = var.manage_application_dns ? 1 : 0

  zone_id = aws_route53_zone.application[0].zone_id
  name    = one(aws_acm_certificate.application[0].domain_validation_options).resource_record_name
  type    = one(aws_acm_certificate.application[0].domain_validation_options).resource_record_type
  ttl     = 60
  records = [one(aws_acm_certificate.application[0].domain_validation_options).resource_record_value]
}

resource "aws_acm_certificate_validation" "application" {
  count = var.manage_application_dns ? 1 : 0

  certificate_arn         = aws_acm_certificate.application[0].arn
  validation_record_fqdns = aws_route53_record.certificate_validation[*].fqdn
}

resource "aws_route53_record" "application" {
  count = var.manage_application_dns && var.enable_application ? 1 : 0

  zone_id = aws_route53_zone.application[0].zone_id
  name    = var.application_domain_name
  type    = "A"

  alias {
    name                   = aws_lb.application[0].dns_name
    zone_id                = aws_lb.application[0].zone_id
    evaluate_target_health = true
  }
}

resource "aws_lb" "application" {
  count = var.enable_application ? 1 : 0

  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = [aws_subnet.public_a.id, aws_subnet.public_b.id]

  access_logs {
    bucket  = aws_s3_bucket.logs["alb"].id
    prefix  = "alb"
    enabled = true
  }

  depends_on = [
    aws_s3_bucket_policy.alb_logs,
    aws_s3_bucket_server_side_encryption_configuration.logs,
    aws_s3_bucket_public_access_block.logs
  ]
}

# Keep ALB request logs and S3 access logs separate to avoid recursive logging.
resource "aws_s3_bucket" "logs" {
  for_each = var.enable_application ? toset(["alb", "s3-access"]) : toset([])

  bucket        = "${var.project_name}-${each.key}-logs-${var.aws_account_id}-${var.aws_region}"
  force_destroy = true
}

resource "aws_s3_bucket_public_access_block" "logs" {
  for_each = aws_s3_bucket.logs

  bucket                  = each.value.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "logs" {
  for_each = aws_s3_bucket.logs

  bucket = each.value.id
  rule {
    id     = "expire-project-logs"
    status = "Enabled"
    filter {}
    expiration {
      days = 30
    }
    noncurrent_version_expiration {
      noncurrent_days = 7
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.logs]
}

resource "aws_s3_bucket_policy" "alb_logs" {
  count = var.enable_application ? 1 : 0

  bucket = aws_s3_bucket.logs["alb"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "WriteALBAccessLogs"
        Effect    = "Allow"
        Principal = { Service = "logdelivery.elasticloadbalancing.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs["alb"].arn}/alb/AWSLogs/${var.aws_account_id}/*"
        Condition = {
          ArnLike = {
            "aws:SourceArn" = "arn:aws:elasticloadbalancing:${var.aws_region}:${var.aws_account_id}:loadbalancer/*"
          }
        }
      },
      {
        Sid       = "RequireHTTPS"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.logs["alb"].arn, "${aws_s3_bucket.logs["alb"].arn}/*"]
        Condition = {
          # AWS redacts transport context on service-to-service log delivery.
          Bool = { "aws:SecureTransport" = "false", "aws:PrincipalIsAWSService" = "false" }
        }
      }
    ]
  })
}

resource "aws_s3_bucket_policy" "s3_access_logs" {
  count = var.enable_application ? 1 : 0

  bucket = aws_s3_bucket.logs["s3-access"].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "WriteS3AccessLogs"
        Effect    = "Allow"
        Principal = { Service = "logging.s3.amazonaws.com" }
        Action    = "s3:PutObject"
        Resource  = "${aws_s3_bucket.logs["s3-access"].arn}/s3-access/*"
        Condition = {
          ArnEquals    = { "aws:SourceArn" = aws_s3_bucket.logs["alb"].arn }
          StringEquals = { "aws:SourceAccount" = var.aws_account_id }
        }
      },
      {
        Sid       = "RequireHTTPS"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"
        Resource  = [aws_s3_bucket.logs["s3-access"].arn, "${aws_s3_bucket.logs["s3-access"].arn}/*"]
        Condition = {
          Bool = { "aws:SecureTransport" = "false", "aws:PrincipalIsAWSService" = "false" }
        }
      }
    ]
  })
}

resource "aws_s3_bucket_logging" "alb_logs" {
  count = var.enable_application ? 1 : 0

  bucket        = aws_s3_bucket.logs["alb"].id
  target_bucket = aws_s3_bucket.logs["s3-access"].id
  target_prefix = "s3-access/"

  depends_on = [aws_s3_bucket_policy.s3_access_logs, aws_s3_bucket_ownership_controls.logs]
}

resource "aws_lb_target_group" "frontend" {
  count = var.enable_application ? 1 : 0

  name                 = "${var.project_name}-frontend"
  port                 = 8080
  protocol             = "HTTP"
  target_type          = "instance"
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30

  health_check {
    path                = "/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_target_group" "backend" {
  count = var.enable_application ? 1 : 0

  name                 = "${var.project_name}-backend"
  port                 = 3000
  protocol             = "HTTP"
  target_type          = "instance"
  vpc_id               = aws_vpc.main.id
  deregistration_delay = 30

  health_check {
    path                = "/api/health"
    matcher             = "200"
    interval            = 15
    timeout             = 5
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }
}

resource "aws_lb_listener" "http" {
  count = var.enable_application ? 1 : 0

  load_balancer_arn = aws_lb.application[0].arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }
}

resource "aws_lb_listener" "https" {
  count = var.enable_application ? 1 : 0

  load_balancer_arn = aws_lb.application[0].arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-Res-PQ-2025-09"
  certificate_arn   = var.manage_application_dns ? aws_acm_certificate_validation.application[0].certificate_arn : var.alb_certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.frontend[0].arn
  }
}

resource "aws_lb_listener_rule" "backend" {
  count = var.enable_application ? 1 : 0

  listener_arn = aws_lb_listener.https[0].arn
  priority     = 10

  action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.backend[0].arn
  }

  condition {
    path_pattern {
      values = ["/api/*", "/r/*"]
    }
  }
}
