data "aws_caller_identity" "current" {}

locals {
  deploy_region    = "eu-central-1"
  deploy_account   = data.aws_caller_identity.current.account_id
  regional_account = "${local.deploy_region}:${local.deploy_account}"
  api_repository   = "arn:aws:ecr:${local.regional_account}:repository/pulsesurvey-api"
  survey_queue     = "arn:aws:sqs:${local.regional_account}:pulsesurvey-surveys"
  mysql_instance   = "arn:aws:rds:${local.regional_account}:db:pulsesurvey"
  rds_secrets      = "arn:aws:secretsmanager:${local.regional_account}:secret:rds!db-*"
  app_log_groups = [
    for name in ["/aws/apigateway/pulsesurvey", "/aws/lambda/pulsesurvey-worker", "/ecs/pulsesurvey-api"] :
    "arn:aws:logs:${local.regional_account}:log-group:${name}"
  ]
}

# The app stack attaches this boundary to its ECS and Lambda roles.
resource "aws_iam_policy" "workload_boundary" {
  name = "pulsesurvey-workload-boundary"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface", "ec2:DescribeNetworkInterfaces", "ec2:DescribeSubnets",
          "ec2:DeleteNetworkInterface", "ec2:AssignPrivateIpAddresses", "ec2:UnassignPrivateIpAddresses",
          "ecr:GetAuthorizationToken",
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect   = "Allow"
        Action   = ["ecr:BatchCheckLayerAvailability", "ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer"]
        Resource = local.api_repository
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:SendMessage", "sqs:ReceiveMessage", "sqs:DeleteMessage", "sqs:GetQueueAttributes"]
        Resource = local.survey_queue
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = [for arn in local.app_log_groups : "${arn}:log-stream:*"]
      },
      {
        Effect   = "Allow"
        Action   = "secretsmanager:GetSecretValue"
        Resource = local.rds_secrets
        Condition = {
          StringEquals = { "secretsmanager:ResourceTag/aws:rds:primaryDBInstanceArn" = local.mysql_instance }
        }
      }
    ]
  })
}
