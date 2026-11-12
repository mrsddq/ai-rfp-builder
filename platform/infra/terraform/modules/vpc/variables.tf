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

variable "create_vpc" {
  description = "Master switch. False creates nothing in this module."
  type        = bool
  default     = true
}

variable "cidr" {
  description = "IPv4 CIDR block for the VPC, e.g. 10.80.0.0/16"
  type        = string
}

variable "azs" {
  description = "Availability zones to spread subnets across, e.g. [\"ap-south-1a\", \"ap-south-1b\", \"ap-south-1c\"]"
  type        = list(string)
}

variable "create_public_subnets" {
  description = "Create the public subnet tier. False also suppresses the internet gateway and its routes."
  type        = bool
  default     = true
}

variable "public_subnets" {
  description = "Public subnet CIDRs, one per entry in azs. Ignored when create_public_subnets is false."
  type        = list(string)
  default     = []
}

variable "private_subnets" {
  description = "Private subnet CIDRs, one per entry in azs. This is the workload tier."
  type        = list(string)
  default     = []
}

variable "create_nat" {
  description = "Create NAT gateway(s) so private subnets get egress. Requires public subnets."
  type        = bool
  default     = false
}

variable "single_nat_gateway" {
  description = "Cost control. True = one shared NAT gateway; false = one per AZ (highly available). Only applies when create_nat is true."
  type        = bool
  default     = true
}

variable "create_data_plane" {
  description = "Create the data-plane (database/cache) subnet tier, its dedicated route table, and a DB subnet group. Ignored when database_subnets is empty."
  type        = bool
  default     = false
}

variable "database_subnets" {
  description = "Data-plane subnet CIDRs, one per entry in azs. Ignored when create_data_plane is false."
  type        = list(string)
  default     = []
}

variable "create_flow_logs" {
  description = "Enable VPC flow logs, including the CloudWatch log group and IAM role they need."
  type        = bool
  default     = false
}
