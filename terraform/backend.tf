terraform {
  required_version = ">= 1.10, < 2.0"

  backend "s3" {
    bucket       = "pulsesurvey-tfstate-653491940af25ab262cf82fbf2"
    key          = "pulsesurvey/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
