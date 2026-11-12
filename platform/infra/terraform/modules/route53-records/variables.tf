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

variable "zone_id" {
  description = "ID of the pre-existing Route53 hosted zone to write records into. This module never creates or destroys the zone itself."
  type        = string
}

variable "private_zone" {
  description = "Whether zone_id refers to a private hosted zone (disambiguates the zone lookup when a public and a private zone share the same name)"
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "VPC ID associated with the zone, when private_zone is true"
  type        = string
  default     = null
}

variable "records" {
  description = "Map of Route53 records to create in the zone. Each entry may carry, among others, `type`, `name` or `full_name`, `ttl`, `records` and `alias { name, zone_id, evaluate_target_health }`."
  type        = any
  default     = {}
}

variable "create" {
  description = "Whether to create the Route53 records. Surfaced unchanged for a D4-style swap to externally-managed records."
  type        = bool
  default     = true
}
