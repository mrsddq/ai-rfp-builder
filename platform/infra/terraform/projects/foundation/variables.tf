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
  description = "Environment (dev, dev1, uat, prod, dr)"
  type        = string
  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "assume_role_arn" {
  description = "Role the aws provider assumes. null uses the caller's own credentials; set it to an IAM role ARN to run as a scoped execution role (bootstrap phase 2, or a Jenkins pipeline's ambient Pod Identity/IRSA role assuming it)."
  type        = string
  default     = null
  validation {
    condition     = var.assume_role_arn == null || can(regex("^arn:aws[a-z-]*:iam::\\d{12}:role/.+$", var.assume_role_arn))
    error_message = "assume_role_arn must be null or an IAM role ARN, e.g. arn:aws:iam::000000000000:role/TerraformExecutionRole"
  }
}

variable "assume_role_session_name" {
  description = "Session name the assumed-role credentials carry into CloudTrail."
  type        = string
  default     = "terraform-foundation"
  validation {
    condition     = can(regex("^[\\w+=,.@-]{2,64}$", var.assume_role_session_name))
    error_message = "assume_role_session_name must be 2-64 characters from the set [A-Za-z0-9_+=,.@-]"
  }
}

variable "owner" {
  description = "Owner tag value"
  type        = string
}

variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}

# VPC Configuration (existing VPC to consume)
variable "vpc_cidr" {
  description = "CIDR block of the existing shared VPC to consume (differs per env)"
  type        = string
}

variable "private_subnet_name_pattern" {
  description = "tag:Name wildcard used to discover the private (DB-tier) subnets in the shared VPC (subnets carry no Type tag)."
  type        = string
  default     = "*-pri-*"
}

# KMS Configuration
variable "kms_key_aliases" {
  description = "Map of KMS key aliases and their configurations"
  type = map(object({
    description        = string
    key_administrators = list(string)
    key_users          = list(string)
  }))
  default = {}
}

# ECR Configuration
variable "ecr_repositories" {
  description = "Map of ECR repositories to create. Key = logical name; name_prefix feeds the naming factory."
  type = map(object({
    name_prefix = string
  }))
  default = {}
}

variable "ecr_image_tag_mutability" {
  description = "Image tag mutability setting for ECR repositories"
  type        = string
  default     = "MUTABLE"
}

# S3 Configuration
variable "s3_buckets" {
  description = "Map of S3 bucket configurations"
  type = map(object({
    versioning_enabled  = optional(bool, true)
    name_prefix         = optional(string, null)
    create              = optional(bool, true)
    object_lock_enabled = optional(bool, false)
  }))
  default = {}
}

# MLOps Artifacts S3 Bucket (RFPB-196 Phase 0) [PENDING OPUS REVIEW]
# Kept separate from var.s3_buckets (shared base.tfvars map applied to every env) so this
# bucket is created only where explicitly enabled, rather than in every environment that
# applies this shared foundation state. Enable per env in vars/<env>.tfvars.
variable "create_mlops_bucket" {
  description = "Create the MLOps artifacts S3 bucket (models, datasets, configs, checkpoints)"
  type        = bool
  default     = false
}

# Secrets Manager Configuration
variable "secrets" {
  description = "Map of secrets to create in AWS Secrets Manager"
  type = map(object({
    recovery_window_in_days = optional(number, 30)
    name_prefix             = optional(string, null)
  }))
  default = {}
}

# IAM IRSA Configuration
variable "irsa_roles" {
  description = "Map of IRSA role configurations for EKS service accounts"
  type = map(object({
    namespace_service_accounts = list(string)
    name_prefix                = optional(string, null)
  }))
  default = {}
}

# OIDC Provider (from EKS - supplied after platform project creates the cluster)
variable "oidc_provider_arn" {
  description = "EKS OIDC provider ARN (supplied after platform project creates EKS cluster, or wired via remote_state). Required for IRSA roles."
  type        = string
  default     = ""
}

variable "oidc_provider_url" {
  description = "EKS OIDC provider URL without https:// prefix (supplied after platform project creates EKS cluster). Required for IRSA roles."
  type        = string
  default     = ""
}

# S3 Cross-Region Replication
variable "enable_s3_replication" {
  description = "Enable S3 cross-region replication for critical buckets (prod only)"
  type        = bool
  default     = false
}

variable "s3_replica_region" {
  description = "AWS region for S3 replication destination (e.g., ap-south-2)"
  type        = string
  default     = "ap-south-2"
}

# RDS Database Subnet Group - Conditionally Created
# Set to true to create the DB subnet group for RDS; set to false to skip.
# Use case: dev/uat env with separate RDS gateway project (uat+) may disable here,
# while dev1 (all-in-one foundation) enables it for the data project to reference.
# When gated via count, use moved block to reindex existing resource from
# aws_db_subnet_group.rds to aws_db_subnet_group.rds[0] to avoid destroy/recreate.
variable "create_db_subnet_group" {
  description = "Create the DB subnet group for RDS (gated for multi-project RDS patterns)"
  type        = bool
  default     = false
}
