terraform {
  required_version = ">= 1.11, < 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 6.59"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17"
    }
  }

  # Deliberately no backend block: this directory must stay impossible to apply against shared
  # state. terraform/projects/base-infra (RFPB-206) is the real, deployable consumer.
}
