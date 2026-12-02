output "aws_region" {
  description = "Region for B and D's deployment configuration."
  value       = var.aws_region
}

output "aws_account_id" {
  description = "Expected AWS account ID for repository configuration."
  value       = var.aws_account_id
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  value = [aws_subnet.public_a.id, aws_subnet.public_b.id]
}

output "private_subnet_ids" {
  value = [aws_subnet.private_a.id, aws_subnet.private_b.id]
}

output "availability_zones" {
  value = var.availability_zones
}

output "alb_security_group_id" {
  value = aws_security_group.alb.id
}

output "application_security_group_id" {
  value = aws_security_group.application.id
}

output "frontend_ecr_url" {
  description = "Base image URL for FRONTEND_IMAGE; append the release tag."
  value       = aws_ecr_repository.frontend.repository_url
}

output "backend_ecr_url" {
  description = "Base image URL for BACKEND_IMAGE; append the release tag."
  value       = aws_ecr_repository.backend.repository_url
}

output "dynamodb_table_name" {
  description = "Value for the backend's TABLE_NAME."
  value       = aws_dynamodb_table.urls.name
}

output "dynamodb_table_arn" {
  value = aws_dynamodb_table.urls.arn
}

output "github_oidc_provider_arn" {
  description = "GitHub identity provider, either created here or reused."
  value       = local.github_oidc_provider_arn
}

output "ci_role_arn" {
  description = "Role for publishing the exact scanned images from main."
  value       = aws_iam_role.ci.arn
}

output "deployment_role_arn" {
  description = "Role for Member B's deployment and rollback jobs on main."
  value       = aws_iam_role.deployment.arn
}

output "ec2_role_arn" {
  value = aws_iam_role.ec2.arn
}

output "ec2_instance_profile_name" {
  description = "Instance profile for the C6 launch template."
  value       = aws_iam_instance_profile.application.name
}

output "deployment_parameter_prefix" {
  description = "Member B's non-secret release metadata parameters."
  value       = "/${var.project_name}/deployment/"
}

output "application_log_group_names" {
  description = "Proposed log groups for Member E to create and configure."
  value       = ["/${var.project_name}/frontend", "/${var.project_name}/backend"]
}

output "cloudwatch_namespace" {
  description = "Namespace for Member E's CloudWatch agent custom metrics."
  value       = var.cloudwatch_namespace
}

output "alb_url" {
  description = "Application HTTPS URL matching the certificate and DNS record."
  value       = var.enable_application ? "https://${var.application_domain_name}" : null
}

output "alb_dns_name" {
  description = "DNS target for application_domain_name; do not use this AWS name as the HTTPS hostname."
  value       = var.enable_application ? aws_lb.application[0].dns_name : null
}

output "application_name_servers" {
  description = "Delegate application_domain_name to these nameservers at the hostname provider."
  value       = var.manage_application_dns ? aws_route53_zone.application[0].name_servers : []
}

output "application_certificate_arn" {
  description = "The managed or supplied certificate used by the HTTPS listener."
  value       = var.manage_application_dns ? aws_acm_certificate.application[0].arn : var.alb_certificate_arn
}

output "alb_arn_suffix" {
  description = "Load balancer metric dimension for Member E."
  value       = var.enable_application ? aws_lb.application[0].arn_suffix : null
}

output "frontend_target_group_arn" {
  value = var.enable_application ? aws_lb_target_group.frontend[0].arn : null
}

output "backend_target_group_arn" {
  value = var.enable_application ? aws_lb_target_group.backend[0].arn : null
}

output "launch_template_id" {
  value = var.enable_application ? aws_launch_template.application[0].id : null
}

output "autoscaling_group_name" {
  value = var.enable_application ? aws_autoscaling_group.application[0].name : null
}

output "github_actions_variables" {
  description = "Non-secret variables for B's workflows. ASG_NAME and APP_URL are null until the application is enabled."
  value = {
    AWS_REGION          = var.aws_region
    AWS_CI_ROLE_ARN     = aws_iam_role.ci.arn
    AWS_DEPLOY_ROLE_ARN = aws_iam_role.deployment.arn
    ASG_NAME            = var.enable_application ? aws_autoscaling_group.application[0].name : null
    APP_URL             = var.enable_application ? "https://${var.application_domain_name}" : null
  }
}
