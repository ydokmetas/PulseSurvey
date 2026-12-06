resource "aws_ecr_repository" "api" {
  name                 = "pulsesurvey-api"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true

  image_scanning_configuration {
    scan_on_push = true
  }
}

output "api_repository_url" {
  description = "ECR repository where the release workflow pushes the API image."
  value       = aws_ecr_repository.api.repository_url
}
