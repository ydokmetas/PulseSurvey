data "aws_caller_identity" "current" {}

locals {
  deploy_region    = "eu-central-1"
  deploy_account   = data.aws_caller_identity.current.account_id
  regional_account = "${local.deploy_region}:${local.deploy_account}"
  state_bucket_arn = aws_s3_bucket.state.arn
  state_object_arn = "${local.state_bucket_arn}/pulsesurvey/terraform.tfstate"
  api_repository   = "arn:aws:ecr:${local.regional_account}:repository/pulsesurvey-api"
  survey_queue     = "arn:aws:sqs:${local.regional_account}:pulsesurvey-surveys"
  worker_function  = "arn:aws:lambda:${local.regional_account}:function:pulsesurvey-worker"
  mysql_instance   = "arn:aws:rds:${local.regional_account}:db:pulsesurvey"
  rds_secrets      = "arn:aws:secretsmanager:${local.regional_account}:secret:rds!db-*"
  app_log_groups = [
    for name in ["/aws/apigateway/pulsesurvey", "/aws/lambda/pulsesurvey-worker", "/ecs/pulsesurvey-api"] :
    "arn:aws:logs:${local.regional_account}:log-group:${name}"
  ]
}

resource "aws_iam_policy" "github_release" {
  name = "pulsesurvey-release"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = "s3:ListBucket"
        Resource = local.state_bucket_arn
        Condition = {
          StringLike = { "s3:prefix" = ["env:/", "pulsesurvey/", "pulsesurvey/*"] }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["s3:GetObject", "s3:PutObject"]
        Resource = [local.state_object_arn, "${local.state_object_arn}.tflock"]
      },
      {
        Effect   = "Allow"
        Action   = "s3:DeleteObject"
        Resource = "${local.state_object_arn}.tflock"
      },
      {
        Effect    = "Allow"
        Action    = "ecr:GetAuthorizationToken"
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:CreateRepository", "ecr:DeleteRepository", "ecr:DescribeRepositories",
          "ecr:ListTagsForResource", "ecr:TagResource", "ecr:UntagResource",
          "ecr:PutImageScanningConfiguration", "ecr:PutImageTagMutability",
          "ecr:DescribeImages", "ecr:BatchGetImage", "ecr:BatchCheckLayerAvailability",
          "ecr:InitiateLayerUpload", "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
        ]
        Resource = local.api_repository
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "github_release" {
  role       = aws_iam_role.github_deploy.name
  policy_arn = aws_iam_policy.github_release.arn
}
