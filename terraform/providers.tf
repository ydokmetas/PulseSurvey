terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

locals {
  region                = "eu-central-1"
  workload_boundary_arn = "arn:aws:iam::${data.aws_caller_identity.current.account_id}:policy/pulsesurvey-workload-boundary"
}

data "aws_caller_identity" "current" {}

provider "aws" {
  region = local.region

  default_tags {
    tags = {
      Project   = "PulseSurvey"
      ManagedBy = "Terraform"
    }
  }
}
