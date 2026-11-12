variable "entity" {
  description = "Entity name"
  type        = string
  default     = "aisolutions"
}

variable "project" {
  description = "Project name"
  type        = string
  default     = "rfp-builder"
}

variable "env" {
  description = "Environment"
  type        = string
  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "region" {
  description = "AWS region"
  type        = string
}

variable "name_prefix" {
  description = "Optional name prefix"
  type        = string
  default     = null
}

variable "additional_tags" {
  description = "Additional tags to merge"
  type        = map(string)
  default     = {}
}

variable "owner" {
  description = "Owner tag value"
  type        = string
}

variable "role_name" {
  description = "Optional custom role name"
  type        = string
  default     = null
}

variable "policy_arns" {
  description = "List of IAM policy ARNs to attach"
  type        = list(string)
}

variable "oidc_providers" {
  description = "Map of OIDC providers for service account role assumption"
  type        = map(any)
}

variable "role_permissions_boundary_arn" {
  description = "ARN of the IAM permissions boundary to attach to the IRSA role"
  type        = string
  default     = null
}
