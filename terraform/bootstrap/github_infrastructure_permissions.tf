locals {
  ecs_cluster = "arn:aws:ecs:${local.regional_account}:cluster/pulsesurvey"
  ecs_service = "arn:aws:ecs:${local.regional_account}:service/pulsesurvey/pulsesurvey-api"
  ecs_task    = "arn:aws:ecs:${local.regional_account}:task/pulsesurvey/*"
  ecs_family  = "arn:aws:ecs:${local.regional_account}:task-definition/pulsesurvey-api:*"
}

resource "aws_iam_role_policy" "github_infrastructure" {
  name = "pulsesurvey-infrastructure"
  role = aws_iam_role.github_deploy.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeAvailabilityZones", "ec2:DescribeNetworkAcls", "ec2:DescribeNetworkInterfaces",
          "ec2:DescribePrefixLists", "ec2:DescribeRouteTables", "ec2:DescribeSecurityGroups",
          "ec2:DescribeSecurityGroupRules", "ec2:DescribeSubnets", "ec2:DescribeTags",
          "ec2:DescribeVpcAttribute", "ec2:DescribeVpcEndpoints", "ec2:DescribeVpcEndpointServices", "ec2:DescribeVpcs",
          "ec2:CreateVpc", "ec2:ModifyVpcAttribute", "ec2:DeleteVpc",
          "ec2:CreateSubnet", "ec2:ModifySubnetAttribute", "ec2:DeleteSubnet",
          "ec2:CreateRouteTable", "ec2:AssociateRouteTable", "ec2:ReplaceRouteTableAssociation",
          "ec2:DisassociateRouteTable", "ec2:DeleteRouteTable",
          "ec2:CreateSecurityGroup", "ec2:DeleteSecurityGroup", "ec2:ModifySecurityGroupRules",
          "ec2:AuthorizeSecurityGroupIngress", "ec2:AuthorizeSecurityGroupEgress",
          "ec2:RevokeSecurityGroupIngress", "ec2:RevokeSecurityGroupEgress",
          "ec2:CreateVpcEndpoint", "ec2:ModifyVpcEndpoint", "ec2:DeleteVpcEndpoints",
          "ec2:CreateTags", "ec2:DeleteTags",
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect   = "Allow"
        Action   = ["apigateway:GET", "apigateway:POST", "apigateway:PATCH", "apigateway:PUT", "apigateway:DELETE"]
        Resource = [for path in ["apis", "apis/*", "vpclinks", "vpclinks/*", "tags/*"] : "arn:aws:apigateway:${local.deploy_region}::/${path}"]
      },
      {
        # API Gateway separately authorizes tags supplied when a VPC link or stage is created.
        Effect   = "Allow"
        Action   = "apigateway:TagResource"
        Resource = [for path in ["vpclinks", "vpclinks/*", "apis/*/stages", "apis/*/stages/*"] : "arn:aws:apigateway:${local.deploy_region}::/${path}"]
      },
      {
        Effect    = "Allow"
        Action    = "elasticloadbalancing:Describe*"
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect = "Allow"
        Action = [
          "elasticloadbalancing:CreateLoadBalancer", "elasticloadbalancing:DeleteLoadBalancer",
          "elasticloadbalancing:ModifyLoadBalancerAttributes", "elasticloadbalancing:SetSecurityGroups",
          "elasticloadbalancing:SetSubnets", "elasticloadbalancing:SetIpAddressType",
          "elasticloadbalancing:CreateTargetGroup", "elasticloadbalancing:DeleteTargetGroup",
          "elasticloadbalancing:ModifyTargetGroup", "elasticloadbalancing:ModifyTargetGroupAttributes",
          "elasticloadbalancing:CreateListener", "elasticloadbalancing:DeleteListener",
          "elasticloadbalancing:ModifyListener", "elasticloadbalancing:ModifyListenerAttributes",
          "elasticloadbalancing:AddTags", "elasticloadbalancing:RemoveTags",
        ]
        Resource = [for path in ["loadbalancer/app/pulsesurvey/*", "targetgroup/pulsesurvey-api/*", "listener/app/pulsesurvey/*/*"] : "arn:aws:elasticloadbalancing:${local.regional_account}:${path}"]
      },
      {
        Effect = "Allow"
        Action = [
          "ecs:CreateCluster", "ecs:DeleteCluster", "ecs:DescribeClusters", "ecs:UpdateCluster", "ecs:UpdateClusterSettings",
          "ecs:CreateService", "ecs:UpdateService", "ecs:DeleteService", "ecs:DescribeServices",
          "ecs:RegisterTaskDefinition",
          "ecs:ListServiceDeployments", "ecs:DescribeServiceDeployments", "ecs:StopServiceDeployment",
          "ecs:ListTagsForResource", "ecs:TagResource", "ecs:UntagResource", "ecs:DescribeTasks",
        ]
        Resource = [
          local.ecs_cluster, local.ecs_service, local.ecs_family, local.ecs_task,
          "arn:aws:ecs:${local.regional_account}:service-deployment/pulsesurvey/pulsesurvey-api/*",
        ]
      },
      {
        Effect    = "Allow"
        Action    = ["ecs:DescribeTaskDefinition", "ecs:DeregisterTaskDefinition"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect    = "Allow"
        Action    = "ecs:RunTask"
        Resource  = local.ecs_family
        Condition = { ArnEquals = { "ecs:cluster" = local.ecs_cluster } }
      },
      {
        Effect = "Allow"
        Action = [
          "rds:CreateDBInstance", "rds:ModifyDBInstance", "rds:RebootDBInstance", "rds:DeleteDBInstance",
          "rds:CreateDBSubnetGroup", "rds:ModifyDBSubnetGroup",
          "rds:DescribeDBSubnetGroups", "rds:DeleteDBSubnetGroup",
          "rds:AddTagsToResource", "rds:RemoveTagsFromResource", "rds:ListTagsForResource",
        ]
        Resource = [local.mysql_instance, "arn:aws:rds:${local.regional_account}:subgrp:pulsesurvey"]
      },
      {
        Effect   = "Allow"
        Action   = "rds:DescribeDBInstances"
        Resource = "arn:aws:rds:${local.regional_account}:db:*"
      },
      {
        Effect    = "Allow"
        Action    = ["rds:DescribeEvents", "secretsmanager:GetRandomPassword", "kms:DescribeKey"]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      },
      {
        Effect   = "Allow"
        Action   = ["secretsmanager:CreateSecret", "secretsmanager:TagResource"]
        Resource = local.rds_secrets
      },
      {
        Effect = "Allow"
        Action = [
          "sqs:CreateQueue", "sqs:DeleteQueue", "sqs:GetQueueAttributes", "sqs:SetQueueAttributes",
          "sqs:ListQueueTags", "sqs:TagQueue", "sqs:UntagQueue",
        ]
        Resource = local.survey_queue
      },
      {
        Effect = "Allow"
        Action = [
          "lambda:CreateFunction", "lambda:DeleteFunction", "lambda:GetFunction",
          "lambda:GetFunctionCodeSigningConfig", "lambda:GetFunctionConcurrency", "lambda:ListVersionsByFunction",
          "lambda:UpdateFunctionCode", "lambda:UpdateFunctionConfiguration", "lambda:ListTags",
          "lambda:TagResource", "lambda:UntagResource",
        ]
        Resource = local.worker_function
      },
      {
        Effect    = "Allow"
        Action    = ["lambda:UpdateEventSourceMapping", "lambda:DeleteEventSourceMapping", "lambda:GetEventSourceMapping"]
        Resource  = "arn:aws:lambda:${local.regional_account}:event-source-mapping:*"
        Condition = { ArnEquals = { "lambda:FunctionArn" = local.worker_function } }
      },
      {
        Effect    = "Allow"
        Action    = "lambda:CreateEventSourceMapping"
        Resource  = "*"
        Condition = { ArnEquals = { "lambda:FunctionArn" = local.worker_function } }
      },
      {
        Effect   = "Allow"
        Action   = ["lambda:ListTags", "lambda:TagResource", "lambda:UntagResource"]
        Resource = "arn:aws:lambda:${local.regional_account}:event-source-mapping:*"
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup", "logs:DeleteLogGroup", "logs:PutRetentionPolicy", "logs:DeleteRetentionPolicy",
          "logs:ListTagsForResource", "logs:TagResource", "logs:UntagResource",
          "logs:ListTagsLogGroup", "logs:TagLogGroup", "logs:UntagLogGroup",
        ]
        Resource = concat(local.app_log_groups, [for arn in local.app_log_groups : "${arn}:*"])
      },
      {
        Effect = "Allow"
        Action = [
          "logs:DescribeLogGroups", "logs:CreateLogDelivery", "logs:UpdateLogDelivery", "logs:DeleteLogDelivery",
          "logs:GetLogDelivery", "logs:ListLogDeliveries", "logs:DescribeResourcePolicies", "logs:PutResourcePolicy",
        ]
        Resource  = "*"
        Condition = { StringEquals = { "aws:RequestedRegion" = local.deploy_region } }
      }
    ]
  })
}
