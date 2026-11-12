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
  description = "Whether to request the certificate. Maps to the upstream module's `create_certificate`; set to `false` for the branch where the certificate lives on someone else's listener."
  type        = bool
  default     = true
}

variable "domain_name" {
  description = "Domain name for which the certificate should be issued"
  type        = string
}

variable "subject_alternative_names" {
  description = "List of domains that should be SANs on the issued certificate"
  type        = list(string)
  default     = []
}

variable "validation_method" {
  description = "Certificate validation method"
  type        = string
  default     = "DNS"
}

variable "zone_id" {
  description = "Hosted zone ID the DNS validation record(s) are written into. Required when validation_method is DNS."
  type        = string
  default     = ""
}

variable "create_route53_records" {
  description = "Passthrough to the upstream module -- set false to skip creating Route53 DNS validation records when the hosted zone is externally managed (no Route53 hosted zone exists)."
  type        = bool
  default     = true
}

variable "validate_certificate" {
  description = "Passthrough to the upstream module -- set false to skip waiting on Route53 DNS validation when the hosted zone is externally managed (no Route53 hosted zone exists)."
  type        = bool
  default     = true
}

variable "wait_for_validation" {
  description = "Whether to wait for the certificate validation to complete before returning"
  type        = bool
  default     = true
}
