variable "region" {
  description = "AWS region (ap-south-1 for primary, ap-south-2 for DR)"
  type        = string
  default     = "ap-south-1"

  validation {
    condition     = can(regex("^ap-south-[12]$", var.region))
    error_message = "region must be ap-south-1 or ap-south-2"
  }
}

variable "vpc_cidr" {
  description = "CIDR block of the existing shared VPC"
  type        = string
  default     = "10.75.0.0/16"
}

variable "private_subnet_tags" {
  description = "Tags to filter private subnets in the shared VPC"
  type        = map(string)
  default = {
    Name = "*-pri-*"
  }
}

variable "subnet_id" {
  description = "Optional explicit subnet ID override (uses 3rd private subnet if unset)"
  type        = string
  default     = null
}

variable "instance_type" {
  description = "EC2 instance type (m6i.xlarge, m6i.2xlarge, m7i.large, m7i.xlarge, m7i.2xlarge, etc.)"
  type        = string
  default     = "m6i.xlarge"

  validation {
    condition     = can(regex("^(m6i|m7i|m7a|t3|t4g)\\.", var.instance_type))
    error_message = "instance_type must be from m6i, m7i, m7a, t3, or t4g families (no GPU families)"
  }
}

variable "root_volume_size_gb" {
  description = "EBS root volume size in GB (minimum 100GB, default 120GB per requirements)"
  type        = number
  default     = 120

  validation {
    condition     = var.root_volume_size_gb >= 100
    error_message = "root_volume_size_gb must be at least 100GB"
  }
}

variable "root_volume_type" {
  description = "EBS volume type (gp3 recommended for provisioning box)"
  type        = string
  default     = "gp3"

  validation {
    condition     = contains(["gp3", "gp2"], var.root_volume_type)
    error_message = "root_volume_type must be gp3 or gp2"
  }
}

variable "ubuntu_version" {
  description = "Ubuntu version (22.04 or 24.04)"
  type        = string
  default     = "22.04"

  validation {
    condition     = contains(["22.04", "24.04"], var.ubuntu_version)
    error_message = "ubuntu_version must be 22.04 or 24.04"
  }
}

variable "owner" {
  description = "Owner tag value (user email)"
  type        = string
}

variable "owner_username" {
  description = "Owner username for local machine user and home directory (e.g., 'ravish' or 'ravish.tiwari')"
  type        = string
}

variable "entity" {
  description = "Entity name"
  type        = string
  default     = "ai-solutions"
}

variable "project" {
  description = "Project name"
  type        = string
  default     = "negd-rfpb"
}

variable "env" {
  description = "Environment identifier"
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.env))
    error_message = "env must be lowercase alphanumeric with hyphens"
  }
}

variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}

variable "enable_vault_tls" {
  description = "Enable self-signed TLS certificates for Vault (dev only, use proper certs in prod)"
  type        = bool
  default     = true
}

variable "vault_version" {
  description = "HashiCorp Vault version to install"
  type        = string
  default     = "1.17.0"
}

variable "terraform_version" {
  description = "Terraform version to install via tfenv"
  type        = string
  default     = "1.11.0"
}
