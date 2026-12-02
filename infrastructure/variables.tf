variable "aws_region" {
  description = "AWS region for the application infrastructure."
  type        = string
  default     = "ap-southeast-2"
}

variable "aws_account_id" {
  description = "Expected AWS account ID; prevents using the wrong account."
  type        = string

  validation {
    condition     = can(regex("^[0-9]{12}$", var.aws_account_id))
    error_message = "aws_account_id must contain exactly 12 digits."
  }
}

variable "project_name" {
  description = "Project name used in AWS resource tags."
  type        = string
  default     = "url-shortener"
}

variable "availability_zones" {
  description = "Two different availability zones in aws_region."
  type        = list(string)
  default     = ["ap-southeast-2a", "ap-southeast-2b"]

  validation {
    condition     = length(var.availability_zones) == 2 && length(distinct(var.availability_zones)) == 2
    error_message = "Choose exactly two different availability zones."
  }
}

variable "vpc_cidr" {
  description = "IPv4 address range for the project VPC."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.vpc_cidr))
    error_message = "vpc_cidr must be a valid IPv4 CIDR."
  }
}

variable "public_subnet_cidrs" {
  description = "Two public subnet CIDRs within vpc_cidr, in zone order."
  type        = list(string)
  default     = ["10.20.1.0/24", "10.20.2.0/24"]

  validation {
    condition     = length(var.public_subnet_cidrs) == 2
    error_message = "Provide exactly two public subnet CIDRs."
  }
}

variable "private_subnet_cidrs" {
  description = "Two private subnet CIDRs within vpc_cidr, in zone order."
  type        = list(string)
  default     = ["10.20.11.0/24", "10.20.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) == 2
    error_message = "Provide exactly two private subnet CIDRs."
  }
}

variable "table_name" {
  description = "Shared DynamoDB table; must match the application's TABLE_NAME."
  type        = string
  default     = "url-mappings"
}

variable "budget_email" {
  description = "Email address for account-wide AWS spending alerts."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", var.budget_email))
    error_message = "Provide a valid email address for budget alerts."
  }
}

variable "monthly_budget_usd" {
  description = "Monthly account-wide alert threshold in USD; this does not cap spending."
  type        = number
  default     = 100

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be greater than zero."
  }
}

variable "github_repository" {
  description = "GitHub owner/repository allowed to assume the CI and deployment roles from main."
  type        = string
  default     = "laibulous/devops-project"

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the GitHub owner/repository format."
  }
}

variable "github_owner_id" {
  description = "Immutable GitHub owner ID from the repository API; update when transferring the repository."
  type        = string
  default     = "115396492"

  validation {
    condition     = can(regex("^[0-9]+$", var.github_owner_id))
    error_message = "Use the numeric GitHub owner ID."
  }
}

variable "github_repository_id" {
  description = "Immutable GitHub repository ID from the repository API."
  type        = string
  default     = "1476892593"

  validation {
    condition     = can(regex("^[0-9]+$", var.github_repository_id))
    error_message = "Use the numeric GitHub repository ID."
  }
}

variable "existing_github_oidc_provider_arn" {
  description = "Existing GitHub OIDC provider ARN, or null to create one."
  type        = string
  default     = null

  validation {
    condition     = var.existing_github_oidc_provider_arn == null || var.existing_github_oidc_provider_arn == "arn:aws:iam::${var.aws_account_id}:oidc-provider/token.actions.githubusercontent.com"
    error_message = "An existing provider must be the GitHub OIDC provider in the expected AWS account."
  }
}

variable "cloudwatch_namespace" {
  description = "Custom metrics namespace to agree with Member E."
  type        = string
  default     = "CWAgent"
}

variable "deployment_ami_id" {
  description = "Pinned Amazon Linux 2023 x86_64 AMI; required before enabling the application."
  type        = string
  default     = null

  validation {
    condition     = var.deployment_ami_id == null ? true : can(regex("^ami-([0-9a-f]{8}|[0-9a-f]{17})$", var.deployment_ami_id))
    error_message = "deployment_ami_id must be null or a valid AMI ID."
  }
}

variable "enable_application" {
  description = "Create ALB and compute only after both scanned release images exist and provisioning is approved."
  type        = bool
  default     = false

  validation {
    condition     = !var.enable_application || (var.deployment_ami_id != null && var.initial_release_tag != null && var.application_domain_name != null && (var.alb_certificate_arn != null || var.manage_application_dns))
    error_message = "Enabling the application requires an AMI, release tag, hostname and either an existing certificate or Terraform-managed DNS/certificate."
  }
}

variable "alb_certificate_arn" {
  description = "Issued/imported ACM certificate in this account and region for the ALB HTTPS listener."
  type        = string
  default     = null

  validation {
    condition     = var.alb_certificate_arn == null ? true : can(regex("^arn:aws:acm:${var.aws_region}:${var.aws_account_id}:certificate/[0-9a-f-]{36}$", var.alb_certificate_arn))
    error_message = "Use an ACM certificate ARN from aws_account_id in aws_region."
  }
}

variable "manage_application_dns" {
  description = "Create a delegated Route 53 zone and DNS-validated ACM certificate for application_domain_name."
  type        = bool
  default     = false

  validation {
    condition     = !var.manage_application_dns || (var.application_domain_name != null && var.alb_certificate_arn == null)
    error_message = "Managed DNS requires application_domain_name and no existing alb_certificate_arn."
  }
}

variable "application_domain_name" {
  description = "DNS name covered by the ACM certificate; point this name to alb_dns_name before smoke tests."
  type        = string
  default     = null

  validation {
    condition     = var.application_domain_name == null ? true : (length(var.application_domain_name) <= 253 && can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.application_domain_name)))
    error_message = "Use a lowercase DNS hostname, without a scheme, port or path."
  }
}

variable "initial_release_tag" {
  description = "Same published immutable tag in both ECR repositories; used only for first provisioning."
  type        = string
  default     = null

  validation {
    condition     = var.initial_release_tag == null ? true : (can(regex("^[A-Za-z0-9_][A-Za-z0-9_.-]{0,127}$", var.initial_release_tag)) && lower(var.initial_release_tag) != "latest")
    error_message = "Use a valid immutable Docker tag, such as a commit SHA or semantic version; latest is forbidden."
  }
}

variable "instance_type" {
  description = "Small x86_64 instance size allowed by the deployment IAM policy."
  type        = string
  default     = "t3.micro"

  validation {
    condition     = contains(["t3.micro", "t3.small"], var.instance_type)
    error_message = "Choose t3.micro or t3.small to match deployment permissions."
  }
}
