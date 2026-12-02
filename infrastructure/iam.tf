resource "aws_iam_openid_connect_provider" "github" {
  count = var.existing_github_oidc_provider_arn == null ? 1 : 0

  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  # The provider ARN is predictable; this also supports reusing a shared provider.
  github_oidc_provider_arn = var.existing_github_oidc_provider_arn != null ? var.existing_github_oidc_provider_arn : "arn:aws:iam::${var.aws_account_id}:oidc-provider/token.actions.githubusercontent.com"
  # GitHub's immutable subject binds the trust to the owner and repository IDs.
  github_oidc_subject = format(
    "repo:%s@%s/%s@%s:ref:refs/heads/main",
    split("/", var.github_repository)[0], var.github_owner_id,
    split("/", var.github_repository)[1], var.github_repository_id
  )
}

data "aws_iam_policy_document" "github_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.github_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [local.github_oidc_subject]
    }
  }
}

resource "aws_iam_role" "ci" {
  name               = "${var.project_name}-ci"
  description        = "Publish the scanned frontend and backend images from GitHub main"
  assume_role_policy = data.aws_iam_policy_document.github_trust.json

  depends_on = [aws_iam_openid_connect_provider.github]
}

resource "aws_iam_role_policy" "ci" {
  name = "publish-project-images"
  role = aws_iam_role.ci.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRLogin"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid    = "PublishAndVerifyImages"
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart",
          "ecr:CompleteLayerUpload",
          "ecr:PutImage",
          "ecr:BatchGetImage",
          "ecr:DescribeImages"
        ]
        Resource = [aws_ecr_repository.frontend.arn, aws_ecr_repository.backend.arn]
      }
    ]
  })
}

resource "aws_iam_role" "deployment" {
  name               = "${var.project_name}-deploy"
  description        = "Rolling releases and rollback of the project Auto Scaling group"
  assume_role_policy = data.aws_iam_policy_document.github_trust.json

  depends_on = [aws_iam_openid_connect_provider.github]
}

resource "aws_iam_role_policy" "deployment" {
  name = "deploy-project-release"
  role = aws_iam_role.deployment.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "ReadDeploymentStatus"
        Effect = "Allow"
        Action = [
          "autoscaling:DescribeAutoScalingGroups",
          "autoscaling:DescribeInstanceRefreshes",
          "autoscaling:DescribeScalingActivities",
          "ec2:DescribeLaunchTemplates",
          "ec2:DescribeLaunchTemplateVersions",
          "elasticloadbalancing:DescribeTargetHealth"
        ]
        Resource = "*"
      },
      {
        Sid      = "VerifyReleaseImages"
        Effect   = "Allow"
        Action   = ["ecr:DescribeImages", "ecr:BatchGetImage"]
        Resource = [aws_ecr_repository.frontend.arn, aws_ecr_repository.backend.arn]
      },
      {
        Sid      = "CreateProjectTemplateVersion"
        Effect   = "Allow"
        Action   = "ec2:CreateLaunchTemplateVersion"
        Resource = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:launch-template/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/Project" = var.project_name }
        }
      },
      {
        Sid      = "UpdateProjectGroup"
        Effect   = "Allow"
        Action   = "autoscaling:UpdateAutoScalingGroup"
        Resource = "arn:aws:autoscaling:${var.aws_region}:${var.aws_account_id}:autoScalingGroup:*:autoScalingGroupName/${var.project_name}-asg"
        Condition = {
          Bool = { "autoscaling:LaunchTemplateVersionSpecified" = "true" }
        }
      },
      {
        Sid      = "RefreshProjectGroup"
        Effect   = "Allow"
        Action   = ["autoscaling:StartInstanceRefresh", "autoscaling:CancelInstanceRefresh"]
        Resource = "arn:aws:autoscaling:${var.aws_region}:${var.aws_account_id}:autoScalingGroup:*:autoScalingGroupName/${var.project_name}-asg"
      },
      {
        Sid      = "PassOnlyProjectInstanceRole"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = aws_iam_role.ec2.arn
        Condition = {
          StringEquals = { "iam:PassedToService" = "ec2.amazonaws.com" }
        }
      },
      {
        Sid      = "UseProjectLaunchTemplates"
        Effect   = "Allow"
        Action   = "ec2:RunInstances"
        Resource = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:launch-template/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/Project" = var.project_name }
        }
      },
      {
        Sid    = "LaunchWithinPrivateNetwork"
        Effect = "Allow"
        Action = "ec2:RunInstances"
        Resource = concat([
          "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:network-interface/*",
          "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:volume/*",
          aws_subnet.private_a.arn,
          aws_subnet.private_b.arn,
          aws_security_group.application.arn
        ], var.deployment_ami_id == null ? [] : ["arn:aws:ec2:${var.aws_region}::image/${var.deployment_ami_id}"])
      },
      {
        Sid      = "LaunchTaggedSmallInstances"
        Effect   = "Allow"
        Action   = "ec2:RunInstances"
        Resource = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:instance/*"
        Condition = {
          ArnLike = {
            "ec2:LaunchTemplate" = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:launch-template/*"
          }
          StringEquals = {
            "aws:RequestTag/Project" = var.project_name
            "ec2:InstanceType"       = ["t3.micro", "t3.small"]
            "ec2:MetadataHttpTokens" = "required"
          }
        }
      },
      {
        Sid    = "TagOnlyAtInstanceLaunch"
        Effect = "Allow"
        Action = "ec2:CreateTags"
        Resource = [
          "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:instance/*",
          "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:volume/*",
          "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:network-interface/*"
        ]
        Condition = {
          StringEquals = { "ec2:CreateAction" = "RunInstances" }
        }
      },
      {
        Sid      = "SaveReleaseMetadata"
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:PutParameter"]
        Resource = "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:parameter/${var.project_name}/deployment/*"
      }
    ]
  })
}

resource "aws_iam_role" "ec2" {
  name        = "${var.project_name}-ec2"
  description = "Private application instances: ECR pulls, DynamoDB, SSM and monitoring"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_instance_profile" "application" {
  name = "${var.project_name}-ec2"
  role = aws_iam_role.ec2.name
}

resource "aws_iam_role_policy" "ec2" {
  name = "run-project-application"
  role = aws_iam_role.ec2.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ECRLogin"
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Sid      = "PullProjectImages"
        Effect   = "Allow"
        Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
        Resource = [aws_ecr_repository.frontend.arn, aws_ecr_repository.backend.arn]
      },
      {
        Sid      = "ReadAndWriteURLMappings"
        Effect   = "Allow"
        Action   = ["dynamodb:GetItem", "dynamodb:PutItem"]
        Resource = aws_dynamodb_table.urls.arn
      },
      {
        Sid      = "RegisterProjectInstances"
        Effect   = "Allow"
        Action   = "ssm:UpdateInstanceInformation"
        Resource = "arn:aws:ec2:${var.aws_region}:${var.aws_account_id}:instance/*"
        Condition = {
          StringEquals = { "aws:ResourceTag/Project" = var.project_name }
        }
      },
      {
        Sid    = "SessionManagerChannels"
        Effect = "Allow"
        Action = [
          "ssmmessages:CreateControlChannel",
          "ssmmessages:CreateDataChannel",
          "ssmmessages:OpenControlChannel"
        ]
        # These channel operations do not support resource-level permissions.
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = var.aws_region }
        }
      },
      {
        Sid      = "OpenProjectSessionData"
        Effect   = "Allow"
        Action   = "ssmmessages:OpenDataChannel"
        Resource = "arn:aws:ssm:${var.aws_region}:${var.aws_account_id}:session/*"
      },
      {
        Sid      = "PublishAgentMetrics"
        Effect   = "Allow"
        Action   = "cloudwatch:PutMetricData"
        Resource = "*"
        Condition = {
          StringEquals = { "cloudwatch:namespace" = var.cloudwatch_namespace }
        }
      },
      {
        Sid      = "ReadAgentMetadata"
        Effect   = "Allow"
        Action   = ["ec2:DescribeTags", "logs:DescribeLogGroups"]
        Resource = "*"
      },
      {
        Sid    = "DescribeApplicationLogStreams"
        Effect = "Allow"
        Action = "logs:DescribeLogStreams"
        Resource = [
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/${var.project_name}/frontend",
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/${var.project_name}/backend"
        ]
      },
      {
        Sid    = "WriteApplicationLogs"
        Effect = "Allow"
        Action = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = [
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/${var.project_name}/frontend:log-stream:*",
          "arn:aws:logs:${var.aws_region}:${var.aws_account_id}:log-group:/${var.project_name}/backend:log-stream:*"
        ]
      }
    ]
  })
}
