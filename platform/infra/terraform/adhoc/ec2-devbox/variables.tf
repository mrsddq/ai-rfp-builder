variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "vpc_cidr" {
  description = "CIDR block of the existing shared VPC"
  type        = string
  default     = "10.75.0.0/16"
}

variable "private_subnet_tags" {
  description = "Tags to filter private subnets in the shared VPC (Name supports wildcards)"
  type        = map(string)
  default = {
    Name = "*-pri-*"
  }
}

variable "subnet_id" {
  description = "Optional explicit subnet ID override"
  type        = string
  default     = null
}

variable "compute_profile" {
  description = "Compute profile that selects coherent AMI + storage defaults: 'gpu' (Deep Learning AMI, larger root) or 'cpu' (Ubuntu base, smaller root)."
  type        = string
  default     = "gpu"

  validation {
    condition     = contains(["gpu", "cpu"], var.compute_profile)
    error_message = "compute_profile must be either 'gpu' or 'cpu'."
  }
}

variable "instance_type" {
  description = "EC2 instance type (defaults from compute_profile if unset)"
  type        = string
  default     = null

  validation {
    condition = (
      var.instance_type == null ||
      var.compute_profile == "gpu" && can(regex("^(g|p|inf|trn|vt)", var.instance_type)) ||
      var.compute_profile == "cpu" && !can(regex("^(g|p|inf|trn|vt)", var.instance_type))
    )
    error_message = "instance_type does not match compute_profile: 'gpu' profile needs a GPU family (g/p/inf/trn/vt...), 'cpu' profile needs a non-GPU family."
  }
}

variable "ami_ssm_parameter" {
  description = "SSM parameter name that resolves to the AMI ID (defaults from compute_profile if unset)"
  type        = string
  default     = null
}

variable "root_volume_size" {
  description = "Root EBS volume size in GB (defaults from compute_profile if unset)"
  type        = number
  default     = null
}

variable "owner" {
  description = "Owner tag value"
  type        = string
  default     = "owner@example.com"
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
  description = "Environment (dev, uat, prod, dr)"
  type        = string
  default     = "dev"

  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}
