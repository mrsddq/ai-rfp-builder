terraform {
  required_version = ">= 1.0.0"

  required_providers {
    null = {
      version = "3.1.1"
      source  = "hashicorp/null"
    }

    random = {
      source  = "hashicorp/random"
      version = ">= 3.1.0"
    }

    external = {
      source  = "hashicorp/external"
      version = ">= 2.0.0"
    }
  }
}
