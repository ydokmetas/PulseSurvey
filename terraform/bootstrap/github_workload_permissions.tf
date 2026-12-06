locals {
  ecs_roles = [
    "arn:aws:iam::${local.deploy_account}:role/pulsesurvey-api",
    "arn:aws:iam::${local.deploy_account}:role/pulsesurvey-ecs-execution",
  ]
  worker_role    = "arn:aws:iam::${local.deploy_account}:role/pulsesurvey-worker"
  workload_roles = concat(local.ecs_roles, [local.worker_role])
  boundary_name  = "pulsesurvey-workload-boundary"
  boundary_arn   = "arn:aws:iam::${local.deploy_account}:policy/${local.boundary_name}"
  service_linked_services = [
    "ecs.amazonaws.com",
    "elasticloadbalancing.amazonaws.com",
    "ops.apigateway.amazonaws.com",
    "rds.amazonaws.com",
  ]
}

# Terraform can manage workload roles only within this independently managed boundary.
resource "aws_iam_policy" "workload_boundary" {
  name = local.boundary_name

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

resource "aws_iam_role_policy" "github_workload_iam" {
  name = "pulsesurvey-workload-iam"
  role = aws_iam_role.github_deploy.name

  depends_on = [aws_iam_policy.workload_boundary]

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["iam:CreateRole", "iam:PutRolePermissionsBoundary"]
        Resource = local.workload_roles
        Condition = {
          StringEquals = { "iam:PermissionsBoundary" = local.boundary_arn }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole", "iam:GetRolePolicy", "iam:ListRolePolicies", "iam:ListAttachedRolePolicies",
          "iam:ListInstanceProfilesForRole", "iam:ListRoleTags", "iam:TagRole", "iam:UntagRole",
          "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:UpdateRoleDescription",
          "iam:PutRolePolicy", "iam:DeleteRolePolicy", "iam:DeleteRole",
        ]
        Resource = local.workload_roles
      },
      {
        Effect   = "Allow"
        Action   = ["iam:AttachRolePolicy", "iam:DetachRolePolicy"]
        Resource = local.worker_role
        Condition = {
          ArnEquals = { "iam:PolicyARN" = "arn:aws:iam::aws:policy/service-role/AWSLambdaVPCAccessExecutionRole" }
        }
      },
      {
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = local.ecs_roles
        Condition = { StringEquals = { "iam:PassedToService" = "ecs-tasks.amazonaws.com" } }
      },
      {
        Effect    = "Allow"
        Action    = "iam:PassRole"
        Resource  = local.worker_role
        Condition = { StringEquals = { "iam:PassedToService" = "lambda.amazonaws.com" } }
      },
      {
        Effect   = "Allow"
        Action   = "iam:CreateServiceLinkedRole"
        Resource = [for service in local.service_linked_services : "arn:aws:iam::${local.deploy_account}:role/aws-service-role/${service}/*"]
        Condition = {
          StringEquals = { "iam:AWSServiceName" = local.service_linked_services }
        }
      }
    ]
  })
}
