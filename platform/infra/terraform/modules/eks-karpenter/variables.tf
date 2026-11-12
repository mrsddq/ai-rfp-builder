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
  description = "AWS region. Feeds the naming factory's region short code."
  type        = string
}

variable "name_prefix" {
  description = "Optional extra name segment, passed to the naming factory."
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
# Karpenter (terraform/modules/eks-karpenter)
# ---------------------------------------------------------------------------

variable "create" {
  description = "Master switch. When false, nothing in this module is created."
  type        = bool
  default     = true
}

variable "cluster_name" {
  description = "Name of the EKS cluster to install Karpenter on. This module never references module.eks_cluster directly — it works against any cluster whose name and node-subnet discovery tags already exist."
  type        = string
  validation {
    condition     = length(var.cluster_name) > 0
    error_message = "cluster_name must not be empty."
  }
}

variable "cluster_endpoint" {
  description = "settings.clusterEndpoint. Empty string means the controller discovers it itself."
  type        = string
  default     = ""
}

variable "isolated_vpc" {
  description = "settings.isolatedVPC. Must be true for the private-only endpoint topology, or the controller keeps reaching for the public pricing endpoint and logs pricing-refresh failures indefinitely."
  type        = bool
  default     = false
}

variable "namespace" {
  description = "Namespace the controller and its Pod Identity association are installed into."
  type        = string
  default     = "kube-system"
}

variable "service_account" {
  description = "Name of the controller's Kubernetes ServiceAccount."
  type        = string
  default     = "karpenter"
}

variable "create_pod_identity_association" {
  description = "Create the EKS Pod Identity association for the controller (N9). The 21.x karpenter submodule has no IRSA inputs — Pod Identity is the only path."
  type        = bool
  default     = true
}

variable "enable_inline_policy" {
  description = "Attach the generated controller policy inline on the role instead of as a managed policy. The generated document exceeds the 6,144-character managed-policy limit; inline allows up to 10,240."
  type        = bool
  default     = true
}

variable "create_iam_role" {
  description = "Create the controller IAM role."
  type        = bool
  default     = true
}

variable "iam_role_name" {
  description = "Explicit controller IAM role name. Derived from cluster_name when null."
  type        = string
  default     = null
}

variable "permissions_boundary_arn" {
  description = "The single boundary input, same pattern as eks-cluster. Both role-specific overrides below fall back to it. Effectively mandatory here — the controller role is the highest-privilege identity on the cluster."
  type        = string
  default     = null
}

variable "iam_role_permissions_boundary_arn" {
  description = "Controller role permissions-boundary override (note the _arn suffix — upstream's asymmetry, modules/karpenter/variables.tf:71). Falls back to permissions_boundary_arn."
  type        = string
  default     = null
}

variable "iam_policy_name" {
  description = "Explicit name for the controller's inline/managed policy. Derived from the controller role name when null."
  type        = string
  default     = null
}

variable "create_node_iam_role" {
  description = "Create the node IAM role."
  type        = bool
  default     = true
}

variable "node_iam_role_name" {
  description = "Explicit node IAM role name. Derived from cluster_name when null."
  type        = string
  default     = null
}

variable "node_iam_role_permissions_boundary" {
  description = "Node role permissions-boundary override (no _arn suffix — modules/karpenter/variables.tf:291, unlike the controller's). Falls back to permissions_boundary_arn."
  type        = string
  default     = null
}

variable "node_iam_role_additional_policies" {
  description = "Additional policy ARNs to attach to the node role, keyed by an arbitrary map key."
  type        = map(string)
  default     = {}
}

variable "node_iam_role_attach_cni_policy" {
  description = "Attach the AmazonEKS_CNI_Policy to the node role."
  type        = bool
  default     = true
}

variable "create_instance_profile" {
  description = "Create an IAM instance profile for the node role. Defaults to false, matching upstream: with EC2NodeClass.spec.role set (what eks-nodepools emits), Karpenter creates and manages the instance profile itself. Only set true for callers using EC2NodeClass.spec.instanceProfile."
  type        = bool
  default     = false
}

variable "create_access_entry" {
  description = "Create an EKS access entry (EC2_LINUX) for the node role."
  type        = bool
  default     = true
}

variable "enable_spot_termination" {
  description = "Create the SQS interruption queue and the EventBridge rules that feed it."
  type        = bool
  default     = true
}

variable "queue_name" {
  description = "Explicit interruption queue name. Derived by the upstream submodule when null."
  type        = string
  default     = null
}

variable "install_chart" {
  description = "Install the Karpenter Helm release. Set false to take the IAM chain (roles, Pod Identity, queue) without the release."
  type        = bool
  default     = true
}

variable "chart_repository" {
  description = "OCI repository the Karpenter chart is pulled from."
  type        = string
  default     = "oci://public.ecr.aws/karpenter"
}

variable "chart_name" {
  description = "Chart name within chart_repository."
  type        = string
  default     = "karpenter"
}

variable "chart_version" {
  description = "Karpenter Helm chart version. No leading \"v\" — the OCI tag under oci://public.ecr.aws/karpenter carries none."
  type        = string
  default     = "1.14.1"
  validation {
    condition     = can(regex("^[0-9]+\\.[0-9]+\\.[0-9]+$", var.chart_version))
    error_message = "chart_version must look like \"1.14.1\" — no leading \"v\" and no range operator."
  }
}

variable "replicas" {
  description = "Controller replica count. Chart default 2, correct for uat/prod/dr. dev sets 1 in tfvars (D6) — one replica needs only one system node; two need two nodes in two zones."
  type        = number
  default     = 2
}

variable "log_level" {
  description = "Controller log level."
  type        = string
  default     = "info"
  validation {
    condition     = contains(["debug", "info", "error"], var.log_level)
    error_message = "log_level must be one of: debug, info, error."
  }
}

variable "node_selector" {
  description = "Pins the controller to the system node group (spec 4.4). Any caller overriding this must carry kubernetes.io/os = linux forward — Helm replaces maps wholesale rather than merging them, and the chart sets that key by default."
  type        = map(string)
  default = {
    "kubernetes.io/os" = "linux"
    "node-role"        = "system"
  }
}

variable "tolerations" {
  description = "Tolerate all taints so consolidation cannot evict the controller."
  type = list(object({
    key      = optional(string)
    operator = optional(string, "Exists")
    value    = optional(string)
    effect   = optional(string)
  }))
  default = [{ operator = "Exists" }]
}

variable "controller_resources" {
  description = "Container resources for the controller. Chart default is {}."
  type = object({
    requests = optional(map(string), { cpu = "500m", memory = "1Gi" })
    limits   = optional(map(string), { cpu = "1", memory = "1Gi" })
  })
  default = {}
}

variable "extra_values" {
  description = "Additional YAML-encoded values strings, appended after the generated values so callers can override them."
  type        = list(string)
  default     = []
}

variable "helm_wait" {
  description = "Wait for the release's resources to become ready."
  type        = bool
  default     = true
}

variable "helm_timeout" {
  description = "Helm release timeout, in seconds."
  type        = number
  default     = 600
}

variable "helm_atomic" {
  description = "Roll back the release on failure."
  type        = bool
  default     = true
}
