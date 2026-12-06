terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

locals {
  region = "eu-central-1"
}

provider "aws" {
  region = local.region

  default_tags {
    tags = {
      Project   = "PulseSurvey"
      ManagedBy = "Terraform"
    }
  }
}
