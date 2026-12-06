resource "aws_apigatewayv2_api" "app" {
  name          = "pulsesurvey"
  protocol_type = "HTTP"
}

resource "aws_apigatewayv2_vpc_link" "app" {
  name               = "pulsesurvey"
  subnet_ids         = [for subnet in aws_subnet.private : subnet.id]
  security_group_ids = [aws_security_group.api_gateway_link.id]
}

resource "aws_apigatewayv2_integration" "app" {
  api_id                 = aws_apigatewayv2_api.app.id
  integration_type       = "HTTP_PROXY"
  integration_method     = "ANY"
  integration_uri        = aws_lb_listener.api.arn
  connection_type        = "VPC_LINK"
  connection_id          = aws_apigatewayv2_vpc_link.app.id
  payload_format_version = "1.0"

  request_parameters = {
    "overwrite:path" = "$request.path"
  }
}

resource "aws_apigatewayv2_route" "app" {
  for_each = toset([
    "GET /",
    "GET /user",
    "GET /manager",
    "GET /dashboard",
    "GET /health",
    "POST /survey",
  ])

  api_id    = aws_apigatewayv2_api.app.id
  route_key = each.key
  target    = "integrations/${aws_apigatewayv2_integration.app.id}"
}

resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/pulsesurvey"
  retention_in_days = 7
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.app.id
  name        = "$default"
  auto_deploy = true

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gateway.arn
    format = jsonencode({
      requestId         = "$context.requestId"
      routeKey          = "$context.routeKey"
      status            = "$context.status"
      integrationStatus = "$context.integration.status"
      responseLatency   = "$context.responseLatency"
    })
  }
}

output "app_url" {
  description = "Public HTTPS base URL for the survey and manager dashboard."
  value       = aws_apigatewayv2_api.app.api_endpoint
}
