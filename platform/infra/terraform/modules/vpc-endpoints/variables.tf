# ---------------------------------------------------------------------------
# Identity and tagging (standard across every module in this repo)
# ---------------------------------------------------------------------------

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
  description = "Environment (dev, dev1, uat, prod, dr). Drives resource names and tags only."
  type        = string
  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "region" {
  description = "AWS region. Feeds the naming factory's region short code. Upstream VPC endpoint service lookup uses the aws provider's region."
  type        = string
}

variable "name_prefix" {
  description = "Optional extra name segment, passed to the naming factory. Leave null unless you need multiple endpoint sets in the same env and region."
  type        = string
  default     = null
}

variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}

variable "owner" {
  description = "Owner tag value"
  type        = string
}

# ---------------------------------------------------------------------------
# VPC Endpoints (terraform/modules/vpc-endpoints)
# ---------------------------------------------------------------------------

variable "create_endpoints" {
  description = "Global on/off switch for VPC endpoints. When false nothing is created and all endpoint outputs are empty maps."
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "ID of the VPC to attach the endpoints to. Any VPC — this module is decoupled from the sibling vpc module."
  type        = string
}

variable "route_table_ids" {
  description = "Default route table IDs for Gateway endpoints (s3, dynamodb). Per-endpoint overrides can be set in the endpoints map."
  type        = list(string)
  default     = []
}

variable "subnet_ids" {
  description = "Default subnet IDs for Interface endpoint ENIs. Per-endpoint overrides can be set in the endpoints map."
  type        = list(string)
  default     = []
}

variable "security_group_ids" {
  description = "Security group IDs to attach to Interface endpoints. Per-endpoint overrides can be set in the endpoints map."
  type        = list(string)
  default     = []
}

variable "endpoints" {
  description = <<-EOT
    Map of VPC endpoints to create, passed straight through to terraform-aws-modules/vpc/aws//modules/vpc-endpoints.
    Each key becomes the endpoint's Name tag. Per-entry keys: service (required), service_type (required, "Gateway" or "Interface"),
    create, policy, private_dns_enabled, tags, and optional per-entry route_table_ids/subnet_ids/security_group_ids overrides.
  EOT
  type        = any
  default     = {}
}
