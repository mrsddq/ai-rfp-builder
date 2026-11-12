variable "entity" {
  description = "Entity name"
  type        = string
  default     = "ai-solutions"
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

variable "create" {
  description = "Whether to create the ALB and its listeners, target groups and security group. The upstream module's native top-level boolean, surfaced unchanged so a D4-style swap to an externally-provided ALB is a one-variable change."
  type        = bool
  default     = true
}

variable "internal" {
  description = "Whether the ALB is internal (private subnets) or internet-facing (public subnets)"
  type        = bool
  default     = true
}

variable "vpc_id" {
  description = "VPC ID the ALB and its security group are created in"
  type        = string
}

variable "subnets" {
  description = "List of subnet IDs to attach to the ALB"
  type        = list(string)
}

variable "security_group_ingress_rules" {
  description = "Security group ingress rules to add to the security group created for the ALB"
  type        = any
  default     = {}
}

variable "security_group_egress_rules" {
  description = "Security group egress rules to add to the security group created for the ALB"
  type        = any
  default     = {}
}

variable "listeners" {
  description = "Map of listener configurations to create on the ALB"
  type        = any
  default     = {}
}

variable "target_groups" {
  description = "Map of target group configurations to create. Any entry without its own `name` is named from the module's generated target-group name."
  type        = any
  default     = {}
}

variable "enable_deletion_protection" {
  description = "Whether to enable deletion protection on the ALB"
  type        = bool
  default     = true
}

variable "access_logs" {
  description = "Access-log configuration for the ALB (upstream's native object, surfaced unchanged). null (default) leaves access logging off — callers of a public-facing ALB should set this to a bucket the caller does not need to own here."
  type = object({
    bucket  = string
    enabled = optional(bool, true)
    prefix  = optional(string)
  })
  default = null
}

variable "connection_logs" {
  description = "Connection-log configuration for the ALB (upstream's native object, surfaced unchanged). null (default) leaves connection logging off."
  type = object({
    bucket  = string
    enabled = optional(bool, true)
    prefix  = optional(string)
  })
  default = null
}
