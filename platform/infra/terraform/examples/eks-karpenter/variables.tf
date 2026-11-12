# ---------------------------------------------------------------------------
# Identity and tagging (standard across every module/project in this repo)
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
  description = "AWS region. Configures the aws provider and feeds the naming factory's region short code."
  type        = string
  default     = "ap-south-1"
}

variable "name_prefix" {
  description = "Optional extra name segment, passed to eks-cluster."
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
# Master switches — one per module, all true by default so example.tfvars
# exercises the whole composition. See vars/example-minimal.tfvars for the
# all-off variant.
# ---------------------------------------------------------------------------

variable "create_cluster" {
  description = "Passed straight through to modules/eks-cluster's own create_cluster switch."
  type        = bool
  default     = true
}

variable "create_karpenter" {
  description = "Passed to modules/eks-karpenter's create switch."
  type        = bool
  default     = true
}

variable "create_nodepools" {
  description = "Passed to modules/eks-nodepools's create switch."
  type        = bool
  default     = true
}

variable "cluster_access" {
  description = "Existing cluster access, consumed by locals.tf whenever create_cluster = false — points eks_karpenter and eks_nodepools at a cluster this root did not create. Also the fallback for cluster_name when create_cluster is false, so it must carry a non-empty cluster_name in that case (both child modules validate it)."
  type = object({
    cluster_name = optional(string)
    role_arn     = optional(string)
    profile      = optional(string)
    endpoint     = optional(string)
    ca_cert      = optional(string)
  })
  default = {}
}

# ---------------------------------------------------------------------------
# eks-cluster inputs (terraform/modules/eks-cluster) — same names, same
# types as the module's own variables.tf; this root only fans them out.
# ---------------------------------------------------------------------------

variable "kubernetes_version" {
  description = "EKS Kubernetes minor version, e.g. \"1.36\". The module validates this even when create_cluster = false."
  type        = string
}

variable "vpc_id" {
  description = "VPC to create the cluster, security groups and node group ENIs in. The module validates this even when create_cluster = false."
  type        = string
}

variable "subnet_ids" {
  description = "Subnets for the cluster's data-plane ENIs and the system node group. The module validates this even when create_cluster = false."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Enable the public EKS API endpoint."
  type        = bool
  default     = false
}

variable "endpoint_private_access" {
  description = "Enable the private (VPC-internal) EKS API endpoint."
  type        = bool
  default     = true
}

variable "endpoint_public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public API endpoint."
  type        = list(string)
  default     = []
}

variable "addons" {
  description = "EKS addons to install, keyed by addon name. No module default — see vars/example.tfvars for the pinned set (spec section 2)."
  type        = any
  default     = {}
}

variable "access_entries" {
  description = "EKS access entries, passed straight through to modules/eks-cluster."
  type        = any
  default     = {}
}

variable "system_node_group" {
  description = "Sizing and shape for the \"system\" EKS managed node group."
  type        = any
  default     = {}
}

variable "karpenter_discovery_subnet_ids" {
  description = "Subnet ids tagged with karpenter.sh/discovery via aws_ec2_tag (cross-state — these subnets belong to projects/network)."
  type        = list(string)
  default     = []
}

variable "internal_elb_subnet_ids" {
  description = "Subnet ids tagged with kubernetes.io/role/internal-elb via aws_ec2_tag."
  type        = list(string)
  default     = []
}

variable "public_elb_subnet_ids" {
  description = "Subnet ids tagged with kubernetes.io/role/elb via aws_ec2_tag."
  type        = list(string)
  default     = []
}

variable "cloudwatch_log_group_retention_in_days" {
  description = "Retention for the control-plane CloudWatch log group."
  type        = number
  default     = 30
}

variable "create_node_security_group" {
  description = "Create the node security group. Exposed so the README's node-SG cross-validation gate can override it with -var; not overridden by either vars/*.tfvars file."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# IAM permissions boundary — one variable, fanned out to both modules
# ---------------------------------------------------------------------------

variable "permissions_boundary_arn" {
  description = "Single permissions-boundary ARN, fanned out to every IAM role modules/eks-cluster and modules/eks-karpenter create (N11). Effectively mandatory in this estate — see README."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# eks-karpenter inputs (terraform/modules/eks-karpenter)
# ---------------------------------------------------------------------------

variable "isolated_vpc" {
  description = "settings.isolatedVPC. Only needed for the private-only endpoint topology — see README."
  type        = bool
  default     = false
}

variable "karpenter_replicas" {
  description = "Controller replica count, fed to modules/eks-karpenter's replicas input. Chart default is 2 (uat/prod/dr); dev sets 1 (spec amendment D6) since the system node group only budgets for one replica's worth of headroom in dev."
  type        = number
  default     = 2
}

# ---------------------------------------------------------------------------
# eks-nodepools inputs (terraform/modules/eks-nodepools)
# ---------------------------------------------------------------------------

variable "nodepools" {
  description = "One entry per NodePool/EC2NodeClass pair, key = pool name. See modules/eks-nodepools/variables.tf for the full schema and modules/eks-nodepools/locals.tf for the five archetype defaults."
  type        = any
  default     = {}
}
