resource "aws_security_group" "ecs" {
  name        = "pulsesurvey-ecs"
  description = "FastAPI tasks and database migration task"
  vpc_id      = aws_vpc.app.id
}

resource "aws_security_group" "api_gateway_link" {
  name        = "pulsesurvey-api-gateway-link"
  description = "API Gateway VPC link to the internal load balancer"
  vpc_id      = aws_vpc.app.id
}

resource "aws_security_group" "load_balancer" {
  name        = "pulsesurvey-load-balancer"
  description = "Internal load balancer between API Gateway and ECS"
  vpc_id      = aws_vpc.app.id
}

resource "aws_vpc_security_group_egress_rule" "api_gateway_to_load_balancer" {
  security_group_id            = aws_security_group.api_gateway_link.id
  referenced_security_group_id = aws_security_group.load_balancer.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_ingress_rule" "load_balancer_from_api_gateway" {
  security_group_id            = aws_security_group.load_balancer.id
  referenced_security_group_id = aws_security_group.api_gateway_link.id
  ip_protocol                  = "tcp"
  from_port                    = 80
  to_port                      = 80
}

resource "aws_vpc_security_group_egress_rule" "load_balancer_to_ecs" {
  security_group_id            = aws_security_group.load_balancer.id
  referenced_security_group_id = aws_security_group.ecs.id
  ip_protocol                  = "tcp"
  from_port                    = local.api_port
  to_port                      = local.api_port
}

resource "aws_vpc_security_group_ingress_rule" "ecs_from_load_balancer" {
  security_group_id            = aws_security_group.ecs.id
  referenced_security_group_id = aws_security_group.load_balancer.id
  ip_protocol                  = "tcp"
  from_port                    = local.api_port
  to_port                      = local.api_port
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_ecs" {
  security_group_id            = aws_security_group.endpoints.id
  referenced_security_group_id = aws_security_group.ecs.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "ecs_to_endpoints" {
  security_group_id            = aws_security_group.ecs.id
  referenced_security_group_id = aws_security_group.endpoints.id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
}

resource "aws_vpc_security_group_egress_rule" "ecs_to_s3" {
  security_group_id = aws_security_group.ecs.id
  prefix_list_id    = aws_vpc_endpoint.s3.prefix_list_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
}

resource "aws_vpc_security_group_ingress_rule" "mysql_from_ecs" {
  security_group_id            = aws_security_group.mysql.id
  referenced_security_group_id = aws_security_group.ecs.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
}

resource "aws_vpc_security_group_egress_rule" "ecs_to_mysql" {
  security_group_id            = aws_security_group.ecs.id
  referenced_security_group_id = aws_security_group.mysql.id
  ip_protocol                  = "tcp"
  from_port                    = 3306
  to_port                      = 3306
}
