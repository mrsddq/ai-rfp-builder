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

# Peering

variable "create_peering" {
  description = "Master switch for this module. When false nothing is created and every output is null or an empty list."
  type        = bool
  default     = false
}

variable "vpc_id" {
  description = "ID of the local (requester) VPC that initiates the peering request."
  type        = string
}

variable "peer_vpc_id" {
  description = "ID of the peer (accepter) VPC. Required when create_peering is true; leave null when create_peering is false."
  type        = string
  default     = null

  validation {
    condition     = !var.create_peering || (var.peer_vpc_id != null && var.peer_vpc_id != "")
    error_message = "peer_vpc_id must be a non-empty VPC ID when create_peering is true."
  }
}

variable "peer_account_id" {
  description = "AWS account ID that owns the peer VPC. Leave null for same-account peering. Setting it makes the peering cross-account, which forces auto_accept to false."
  type        = string
  default     = null

  validation {
    condition     = var.peer_account_id == null || can(regex("^[0-9]{12}$", var.peer_account_id))
    error_message = "peer_account_id must be a 12-digit AWS account ID, or null for same-account peering."
  }
}

variable "peer_region" {
  description = "Region of the peer VPC. Leave null for same-region peering. Setting it makes the peering cross-region, which forces auto_accept to false. Must not equal var.region."
  type        = string
  default     = null

  validation {
    condition     = var.peer_region == null || var.peer_region != var.region
    error_message = "peer_region must be null for same-region peering; AWS rejects a peer_region equal to the requester's own region."
  }
}

variable "auto_accept" {
  description = <<-EOT
    Accept the peering request automatically. This is ONLY valid for same-account AND same-region
    peering. When peer_account_id or peer_region is set, AWS requires the peer side to accept the
    request separately, so main.tf coerces this value to false — callers do not need to unset it.
    That coercion is why no validation block rejects the combination here: this variable defaults to
    true, so a hard failure would break every cross-account/cross-region call that simply left the
    default alone.
  EOT
  type        = bool
  default     = true
}

variable "local_route_table_ids" {
  description = "Route tables on OUR side of the peering that should receive a route to peer_cidr_block. Empty list means this module manages no local routes."
  type        = list(string)
  default     = []
}

variable "peer_cidr_block" {
  description = "CIDR block of the peer VPC. Used as the destination of the routes added to local_route_table_ids. Required when local_route_table_ids is non-empty."
  type        = string
  default     = null

  validation {
    condition     = length(var.local_route_table_ids) == 0 || (var.peer_cidr_block != null && can(cidrhost(var.peer_cidr_block, 0)))
    error_message = "peer_cidr_block must be a valid CIDR block when local_route_table_ids is non-empty."
  }
}

variable "peer_route_table_ids" {
  description = "Route tables on the PEER side that should receive a return route to local_cidr_block. Only usable when this Terraform's credentials can manage the peer's route tables, i.e. same-account peering. Must be empty when peer_account_id is set."
  type        = list(string)
  default     = []

  validation {
    condition     = length(var.peer_route_table_ids) == 0 || var.peer_account_id == null
    error_message = "peer_route_table_ids cannot be managed for cross-account peering; the peer account must create its own return routes."
  }
}

variable "local_cidr_block" {
  description = "CIDR block of the local (requester) VPC. Used as the destination of the return routes added to peer_route_table_ids. Required when peer_route_table_ids is non-empty."
  type        = string
  default     = null

  validation {
    condition     = length(var.peer_route_table_ids) == 0 || (var.local_cidr_block != null && can(cidrhost(var.local_cidr_block, 0)))
    error_message = "local_cidr_block must be a valid CIDR block when peer_route_table_ids is non-empty."
  }
}
