variable "api_image_digest" {
  description = "Digest of the API image pushed to ECR. Leave null for the initial infrastructure apply."
  type        = string
  default     = null

  validation {
    condition     = var.api_image_digest == null || can(regex("^sha256:[0-9a-f]{64}$", var.api_image_digest))
    error_message = "Use an ECR image digest of the form sha256:<64 lowercase hex characters>."
  }
}

variable "api_desired_count" {
  description = "Number of Fargate API tasks. Use zero while running the first database migration."
  type        = number
  default     = 2

  validation {
    condition     = var.api_desired_count == 0 || (var.api_desired_count >= 2 && floor(var.api_desired_count) == var.api_desired_count)
    error_message = "API desired count must be zero for the initial migration or an integer of at least two."
  }
}

locals {
  api_name = "pulsesurvey-api"
  api_port = 8000
}

resource "aws_ecs_cluster" "app" {
  name = "pulsesurvey"
}

resource "aws_cloudwatch_log_group" "api" {
  name              = "/ecs/${local.api_name}"
  retention_in_days = 7
}

resource "aws_ecs_task_definition" "api" {
  count = var.api_image_digest == null ? 0 : 1

  family                   = local.api_name
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = 256
  memory                   = 512
  execution_role_arn       = aws_iam_role.ecs_execution.arn
  task_role_arn            = aws_iam_role.api.arn

  lifecycle {
    create_before_destroy = true
  }

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "ARM64"
  }

  container_definitions = jsonencode([{
    name         = "api"
    image        = "${aws_ecr_repository.api.repository_url}@${var.api_image_digest}"
    essential    = true
    portMappings = [{ containerPort = local.api_port, protocol = "tcp" }]
    environment = [
      { name = "DB_HOST", value = aws_db_instance.mysql.address },
      { name = "DB_NAME", value = aws_db_instance.mysql.db_name },
      { name = "DB_PORT", value = tostring(aws_db_instance.mysql.port) },
      { name = "DB_SECRET_ARN", value = aws_db_instance.mysql.master_user_secret[0].secret_arn },
      { name = "DB_SSL_CA", value = "/app/rds-ca.pem" },
      { name = "SQS_QUEUE_URL", value = aws_sqs_queue.surveys.url },
      { name = "PYTHONDONTWRITEBYTECODE", value = "1" }
    ]
    healthCheck = {
      command = [
        "CMD", "python", "-c",
        "from urllib.request import urlopen; urlopen('http://127.0.0.1:${local.api_port}/', timeout=3).close()"
      ]
      interval    = 30
      timeout     = 5
      retries     = 3
      startPeriod = 30
    }
    logConfiguration = {
      logDriver = "awslogs"
      options = {
        awslogs-group         = aws_cloudwatch_log_group.api.name
        awslogs-region        = local.region
        awslogs-stream-prefix = "api"
      }
    }
  }])
}

resource "aws_ecs_service" "api" {
  count = var.api_image_digest == null ? 0 : 1

  name             = local.api_name
  cluster          = aws_ecs_cluster.app.arn
  task_definition  = aws_ecs_task_definition.api[0].arn
  desired_count    = var.api_desired_count
  launch_type      = "FARGATE"
  platform_version = "1.4.0"

  lifecycle {
    ignore_changes = [desired_count]
  }

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200
  availability_zone_rebalancing      = "ENABLED"
  wait_for_steady_state              = true
  health_check_grace_period_seconds  = 30

  load_balancer {
    target_group_arn = aws_lb_target_group.api.arn
    container_name   = "api"
    container_port   = local.api_port
  }

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = [for subnet in aws_subnet.private : subnet.id]
    security_groups  = [aws_security_group.ecs.id]
    assign_public_ip = false
  }

  depends_on = [
    aws_lb_listener.api,
    aws_iam_role_policy.ecs_execution,
    aws_iam_role_policy.api,
    aws_route_table_association.private,
    aws_vpc_endpoint.interface,
    aws_vpc_security_group_egress_rule.ecs_to_s3,
    aws_vpc_security_group_egress_rule.ecs_to_endpoints,
    aws_vpc_security_group_ingress_rule.endpoints_from_ecs,
    aws_vpc_security_group_egress_rule.ecs_to_mysql,
    aws_vpc_security_group_ingress_rule.mysql_from_ecs,
    aws_vpc_security_group_ingress_rule.ecs_from_load_balancer,
    aws_vpc_security_group_egress_rule.load_balancer_to_ecs,
  ]
}
