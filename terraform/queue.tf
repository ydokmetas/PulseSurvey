locals {
  worker_timeout_seconds = 30
}

resource "aws_sqs_queue" "surveys" {
  name                       = "pulsesurvey-surveys"
  sqs_managed_sse_enabled    = true
  visibility_timeout_seconds = 6 * local.worker_timeout_seconds
}
