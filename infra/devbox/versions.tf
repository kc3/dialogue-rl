terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # Partial config: bucket, region and profile come from backend.hcl
  # (copy backend.hcl.example). S3-native locking, no DynamoDB table needed.
  backend "s3" {
    key          = "devbox/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region  = var.region
  profile = var.profile

  default_tags {
    tags = {
      Project   = "dialogue-rl"
      ManagedBy = "terraform"
    }
  }
}
