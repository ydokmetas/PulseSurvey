output "ecs_release" {
  description = "ECS service details for the deployment and migration workflow."
  value = {
    cluster_arn         = aws_ecs_cluster.app.arn
    service_name        = local.api_name
    task_definition_arn = one(aws_ecs_task_definition.api[*].arn)
    desired_count       = one(aws_ecs_service.api[*].desired_count)
    network_configuration = {
      awsvpcConfiguration = {
        subnets        = [for subnet in aws_subnet.private : subnet.id]
        securityGroups = [aws_security_group.ecs.id]
        assignPublicIp = "DISABLED"
      }
    }
  }
}
