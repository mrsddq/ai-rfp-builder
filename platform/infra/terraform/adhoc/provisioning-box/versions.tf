terraform {
  required_version = ">= 1.11"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }

  backend "s3" {
    bucket         = "negd-tf-infra-state-prod"
    key            = "terraform.tfstate"
    region         = "us-east-1"
    encrypt        = true
    use_lockfile   = true
    workspace_key_prefix = "aws/000000000000/ap-south-1/aisolutions/rfp-builder-adhoc-provisioning-box"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
      owner     = var.owner
    }
  }
}
