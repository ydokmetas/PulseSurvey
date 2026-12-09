variable "api_max_task_count" {
  description = "Maximum number of API tasks managed by Application Auto Scaling."
  type        = number
  default     = 6

  validation {
    condition     = var.api_max_task_count >= 2 && floor(var.api_max_task_count) == var.api_max_task_count
    error_message = "API maximum task count must be an integer of at least two."
  }
}

variable "api_requests_per_task_per_minute" {
  description = "Target average ALB requests per healthy API task per minute."
  type        = number
  default     = 600

  validation {
    condition     = var.api_requests_per_task_per_minute > 0
    error_message = "The target request count must be positive."
  }
}

resource "aws_appautoscaling_target" "api" {
  # Register the service after the first migration so the minimum cannot start API tasks early.
  count = var.api_image_digest != null && var.api_desired_count > 0 ? 1 : 0

  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${aws_ecs_cluster.app.name}/${aws_ecs_service.api[0].name}"
  min_capacity       = 2
  max_capacity       = var.api_max_task_count
}

resource "aws_appautoscaling_policy" "api_requests" {
  count = length(aws_appautoscaling_target.api)

  name               = "pulsesurvey-api-requests"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.api[0].service_namespace
  scalable_dimension = aws_appautoscaling_target.api[0].scalable_dimension
  resource_id        = aws_appautoscaling_target.api[0].resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = var.api_requests_per_task_per_minute
    scale_out_cooldown = 60
    scale_in_cooldown  = 300

    predefined_metric_specification {
      predefined_metric_type = "ALBRequestCountPerTarget"
      resource_label         = "${aws_lb.api.arn_suffix}/${aws_lb_target_group.api.arn_suffix}"
    }
  }
}
