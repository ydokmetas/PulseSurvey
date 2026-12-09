locals {
  dashboard_widgets = [
    {
      title = "API Gateway requests and errors per minute"
      stat  = "Sum"
      metrics = [
        ["AWS/ApiGateway", "Count", "ApiId", aws_apigatewayv2_api.app.id, { stat = "SampleCount" }],
        ["AWS/ApiGateway", "4xx", "ApiId", aws_apigatewayv2_api.app.id],
        ["AWS/ApiGateway", "5xx", "ApiId", aws_apigatewayv2_api.app.id],
      ]
    },
    {
      title = "ALB requests per healthy API task per minute"
      stat  = "Sum"
      metrics = [
        ["AWS/ApplicationELB", "RequestCountPerTarget", "LoadBalancer", aws_lb.api.arn_suffix, "TargetGroup", aws_lb_target_group.api.arn_suffix],
      ]
    },
    {
      title = "ALB p95 response time (seconds)"
      stat  = "p95"
      metrics = [
        ["AWS/ApplicationELB", "TargetResponseTime", "LoadBalancer", aws_lb.api.arn_suffix, "TargetGroup", aws_lb_target_group.api.arn_suffix],
      ]
    },
    {
      title = "ECS API utilization (percent)"
      stat  = "Average"
      metrics = [
        ["AWS/ECS", "CPUUtilization", "ClusterName", aws_ecs_cluster.app.name, "ServiceName", local.api_name],
        ["AWS/ECS", "MemoryUtilization", "ClusterName", aws_ecs_cluster.app.name, "ServiceName", local.api_name],
      ]
    },
    {
      title = "SQS oldest message (seconds)"
      stat  = "Maximum"
      metrics = [
        ["AWS/SQS", "ApproximateAgeOfOldestMessage", "QueueName", aws_sqs_queue.surveys.name],
      ]
    },
    {
      title = "SQS backlog and Lambda failures"
      stat  = "Sum"
      metrics = [
        ["AWS/SQS", "ApproximateNumberOfMessagesVisible", "QueueName", aws_sqs_queue.surveys.name, { stat = "Maximum" }],
        ["AWS/Lambda", "Errors", "FunctionName", aws_lambda_function.worker.function_name, { yAxis = "right" }],
        ["AWS/Lambda", "Throttles", "FunctionName", aws_lambda_function.worker.function_name, { yAxis = "right" }],
      ]
    },
    {
      title = "RDS CPU (percent) and connections"
      stat  = "Average"
      metrics = [
        ["AWS/RDS", "CPUUtilization", "DBInstanceIdentifier", aws_db_instance.mysql.identifier],
        ["AWS/RDS", "DatabaseConnections", "DBInstanceIdentifier", aws_db_instance.mysql.identifier, { yAxis = "right" }],
      ]
    },
    {
      title = "RDS write latency (seconds)"
      stat  = "Average"
      metrics = [
        ["AWS/RDS", "WriteLatency", "DBInstanceIdentifier", aws_db_instance.mysql.identifier],
      ]
    },
  ]
}

resource "aws_cloudwatch_dashboard" "app" {
  dashboard_name = "pulsesurvey"

  dashboard_body = jsonencode({
    start          = "-PT1H"
    periodOverride = "inherit"
    widgets = [
      for index, widget in local.dashboard_widgets : {
        type   = "metric"
        x      = (index % 2) * 12
        y      = floor(index / 2) * 6
        width  = 12
        height = 6
        properties = {
          view    = "timeSeries"
          region  = local.region
          period  = 60
          title   = widget.title
          stat    = widget.stat
          metrics = widget.metrics
        }
      }
    ]
  })
}
