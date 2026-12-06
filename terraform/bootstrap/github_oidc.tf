locals {
  github_oidc_host = "token.actions.githubusercontent.com"
  # Match GitHub's immutable subject, which includes the owner and repository IDs.
  github_main_subject = "repo:ydokmetas@89451321/PulseSurvey@1485833016:ref:refs/heads/main"
}

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://${local.github_oidc_host}"
  client_id_list = ["sts.amazonaws.com"]
}

resource "aws_iam_role" "github_deploy" {
  name        = "pulsesurvey-github-deploy"
  description = "GitHub Actions deployment role for PulseSurvey main"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Action = "sts:AssumeRoleWithWebIdentity"
      Principal = {
        Federated = aws_iam_openid_connect_provider.github.arn
      }
      Condition = {
        StringEquals = {
          "${local.github_oidc_host}:aud" = "sts.amazonaws.com"
          "${local.github_oidc_host}:sub" = local.github_main_subject
        }
      }
    }]
  })
}

output "github_deploy_role_arn" {
  description = "IAM role ARN for the GitHub Actions AWS deployment workflow."
  value       = aws_iam_role.github_deploy.arn
}
