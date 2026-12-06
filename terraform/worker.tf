locals {
  worker_name    = "pulsesurvey-worker"
  worker_package = "${path.module}/.artifacts/lambda-worker.zip"
}

resource "aws_cloudwatch_log_group" "worker" {
  name              = "/aws/lambda/${local.worker_name}"
  retention_in_days = 7
}

resource "aws_lambda_function" "worker" {
  function_name    = local.worker_name
  role             = aws_iam_role.worker.arn
  runtime          = "python3.13"
  architectures    = ["arm64"]
  handler          = "handler.lambda_handler"
  filename         = local.worker_package
  source_code_hash = filebase64sha256(local.worker_package)
  timeout          = local.worker_timeout_seconds

  vpc_config {
    subnet_ids         = [for subnet in aws_subnet.private : subnet.id]
    security_group_ids = [aws_security_group.lambda.id]
  }

  environment {
    variables = {
      DB_HOST       = aws_db_instance.mysql.address
      DB_NAME       = aws_db_instance.mysql.db_name
      DB_PORT       = tostring(aws_db_instance.mysql.port)
      DB_SECRET_ARN = aws_db_instance.mysql.master_user_secret[0].secret_arn
      DB_SSL_CA     = "/var/task/rds-ca.pem"
    }
  }

  depends_on = [aws_iam_role_policy_attachment.worker_vpc, aws_cloudwatch_log_group.worker]
}

resource "aws_lambda_event_source_mapping" "surveys" {
  event_source_arn = aws_sqs_queue.surveys.arn
  function_name    = aws_lambda_function.worker.arn
  batch_size       = 10

  depends_on = [
    aws_iam_role_policy.worker,
    aws_vpc_endpoint.interface["secretsmanager"],
    aws_vpc_security_group_egress_rule.lambda_to_endpoints,
    aws_vpc_security_group_egress_rule.lambda_to_mysql,
    aws_vpc_security_group_ingress_rule.endpoints_from_lambda,
    aws_vpc_security_group_ingress_rule.mysql_from_lambda,
  ]
}
