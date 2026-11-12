variable "region" {
  description = "AWS region"
  type        = string
  default     = "ap-south-1"
}

variable "env" {
  description = "Environment (dev|dev1|uat|prod|dr)"
  type        = string
  default     = "dev1"

  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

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

variable "owner" {
  description = "Owner tag value"
  type        = string
  default     = "owner@example.com"
}

variable "additional_tags" {
  description = "Additional tags to merge with default tags"
  type        = map(string)
  default     = {}
}

variable "cluster_access" {
  description = "Externally-managed EKS cluster access (mirrors platform)."
  type = object({
    cluster_name = string
    role_arn     = optional(string)
    profile      = optional(string)
    endpoint     = optional(string)
    ca_cert      = optional(string)
  })
}

variable "node_iam_role_name" {
  description = "Existing node IAM role name reused by EC2NodeClass"
  type        = string
}

variable "discovery_tag_value" {
  description = "Value of the karpenter.sh/discovery tag on subnets and security groups"
  type        = string
}

variable "interruption_queue" {
  description = "Existing Karpenter interruption SQS queue name"
  type        = string
}

variable "general_ami_alias" {
  description = "amiSelectorTerms alias for the general EC2NodeClass"
  type        = string
  default     = "al2023@latest"
}

variable "gpu_ami_alias" {
  description = "amiSelectorTerms alias for the GPU EC2NodeClass"
  type        = string
  default     = "al2023@latest"
}

variable "general_instance_categories" {
  description = "Instance categories for the general NodePool requirement"
  type        = list(string)
  default     = ["c", "m", "r"]
}

variable "gpu_instance_families" {
  description = "GPU instance families for the GPU NodePool requirement (g6 = NVIDIA L4)"
  type        = list(string)
  default     = ["g6"]
}
