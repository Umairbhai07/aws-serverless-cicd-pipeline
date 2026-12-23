terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Optional: store state in S3 (see the terraform-aws-infrastructure repo's
  # bootstrap/ folder). Uncomment and fill in, then run `terraform init -migrate-state`.
  # backend "s3" {
  #   bucket       = "YOUR-STATE-BUCKET"
  #   key          = "aws-serverless-cicd-pipeline/terraform.tfstate"
  #   region       = "us-east-1"
  #   use_lockfile = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      ManagedBy = "terraform"
      Repo      = var.github_repository
    }
  }
}
