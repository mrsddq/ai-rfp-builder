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

variable "description" {
  description = "KMS key description"
  type        = string
}

variable "key_administrators" {
  description = "List of ARNs of administrators for the KMS key"
  type        = list(string)
}

variable "key_users" {
  description = "List of ARNs of users for the KMS key"
  type        = list(string)
}
