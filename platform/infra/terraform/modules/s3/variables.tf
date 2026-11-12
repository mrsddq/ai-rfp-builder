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

variable "versioning_enabled" {
  description = "Enable versioning"
  type        = bool
  default     = true
}

variable "server_side_encryption_configuration" {
  description = "Server-side encryption configuration"
  type        = any
  default     = null
}

variable "create" {
  description = "Create the bucket. When false, look up an existing bucket by the resolved name and still emit id/arn outputs."
  type        = bool
  default     = true
}

variable "object_lock_enabled" {
  description = "Enable S3 Object Lock at creation (forces versioning on). Cannot be retrofitted to an existing bucket."
  type        = bool
  default     = false
}
