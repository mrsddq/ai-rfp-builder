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
# Cluster (terraform/modules/eks-cluster)
# ---------------------------------------------------------------------------

variable "create_cluster" {
  description = "Master switch. When false, nothing in this module is created."
  type        = bool
  default     = true
}

variable "name_override" {
  description = "Explicit cluster name, overriding the naming factory. Leave null unless you need a name outside the factory's convention."
  type        = string
  default     = null
}

variable "kubernetes_version" {
  description = "EKS Kubernetes minor version, e.g. \"1.36\". Not defaulted — every caller pins explicitly."
  type        = string
  validation {
    condition     = can(regex("^1\\.(3[0-9])$", var.kubernetes_version))
    error_message = "kubernetes_version must look like \"1.3x\" (e.g. \"1.36\")."
  }
}

variable "vpc_id" {
  description = "VPC to create the cluster, security groups and node group ENIs in."
  type        = string
  validation {
    condition     = can(regex("^vpc-", var.vpc_id))
    error_message = "vpc_id must start with \"vpc-\"."
  }
}

variable "subnet_ids" {
  description = "Subnets for the cluster's data-plane ENIs and, unless system_node_group.subnet_ids overrides it, the system node group."
  type        = list(string)
  validation {
    condition     = length(var.subnet_ids) >= 2
    error_message = "subnet_ids must contain at least 2 subnets."
  }
}

variable "control_plane_subnet_ids" {
  description = "Optional dedicated subnets for the cluster's control-plane ENIs. Passed upstream only when non-empty; otherwise upstream falls back to subnet_ids."
  type        = list(string)
  default     = []
}

variable "endpoint_public_access" {
  description = "Enable the public EKS API endpoint. Defaults to false: a cluster module whose default exposes a public API server is the worse mistake — see README."
  type        = bool
  default     = false
}

variable "endpoint_private_access" {
  description = "Enable the private (VPC-internal) EKS API endpoint. Independent of endpoint_public_access; at least one of the two must be true."
  type        = bool
  default     = true

  validation {
    condition     = var.endpoint_private_access || var.endpoint_public_access
    error_message = "at least one of endpoint_public_access / endpoint_private_access must be true; a cluster with neither has no API endpoint."
  }
}

variable "endpoint_public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public API endpoint. Required and must be non-empty when endpoint_public_access = true. Never accepts 0.0.0.0/0 or ::/0."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for c in var.endpoint_public_access_cidrs : can(cidrhost(c, 0))])
    error_message = "every endpoint_public_access_cidrs entry must be a valid CIDR block."
  }

  validation {
    condition     = !contains(var.endpoint_public_access_cidrs, "0.0.0.0/0") && !contains(var.endpoint_public_access_cidrs, "::/0")
    error_message = "endpoint_public_access_cidrs must not contain 0.0.0.0/0 or ::/0."
  }

  validation {
    condition     = !var.endpoint_public_access || length(var.endpoint_public_access_cidrs) > 0
    error_message = "endpoint_public_access_cidrs must be non-empty when endpoint_public_access = true."
  }
}

variable "authentication_mode" {
  description = "EKS cluster authentication mode."
  type        = string
  default     = "API"

  validation {
    condition     = contains(["API", "API_AND_CONFIG_MAP"], var.authentication_mode)
    error_message = "authentication_mode must be \"API\" or \"API_AND_CONFIG_MAP\"."
  }
}

variable "enable_cluster_creator_admin_permissions" {
  description = "Grant the Terraform-executing principal a cluster-admin access entry."
  type        = bool
  default     = true
}

variable "access_entries" {
  description = "EKS access entries (authentication_mode = API / API_AND_CONFIG_MAP), passed straight through to the upstream module."
  type = map(object({
    principal_arn     = string
    type              = optional(string, "STANDARD")
    kubernetes_groups = optional(list(string))
    user_name         = optional(string)
    tags              = optional(map(string), {})
    policy_associations = optional(map(object({
      policy_arn = string
      access_scope = object({
        type       = string
        namespaces = optional(list(string))
      })
    })), {})
  }))
  default = {}

  validation {
    condition = alltrue([
      for entry in var.access_entries : alltrue([
        for assoc in entry.policy_associations : contains(["cluster", "namespace"], assoc.access_scope.type)
      ])
    ])
    error_message = "every access_entries[*].policy_associations[*].access_scope.type must be \"cluster\" or \"namespace\"."
  }
}

variable "enabled_log_types" {
  description = "Control-plane log types to ship to CloudWatch."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]

  validation {
    condition     = alltrue([for t in var.enabled_log_types : contains(["api", "audit", "authenticator", "controllerManager", "scheduler"], t)])
    error_message = "enabled_log_types entries must be a subset of: api, audit, authenticator, controllerManager, scheduler."
  }
}

variable "cloudwatch_log_group_retention_in_days" {
  description = "Retention for the control-plane CloudWatch log group. Defaults to 30, below upstream's 90 — see README. 0 means never expire."
  type        = number
  default     = 30

  validation {
    condition = contains(
      [0, 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.cloudwatch_log_group_retention_in_days
    )
    error_message = "cloudwatch_log_group_retention_in_days must be one of CloudWatch's accepted retention values, or 0 for never-expire."
  }
}

variable "create_kms_key" {
  description = "Create a dedicated KMS key for secrets envelope encryption."
  type        = bool
  default     = true
}

variable "kms_key_deletion_window_in_days" {
  description = "Waiting period before the KMS key is deleted after destroy."
  type        = number
  default     = 30

  validation {
    condition     = var.kms_key_deletion_window_in_days >= 7 && var.kms_key_deletion_window_in_days <= 30
    error_message = "kms_key_deletion_window_in_days must be between 7 and 30."
  }
}

variable "kms_key_administrators" {
  description = "Additional principal ARNs granted administrative access to the KMS key, beyond the Terraform-executing principal."
  type        = list(string)
  default     = []
}

variable "encryption_config_resources" {
  description = "Resource types covered by KMS envelope encryption."
  type        = list(string)
  default     = ["secrets"]
}

variable "addons" {
  description = "EKS addons to install, keyed by addon name (e.g. vpc-cni, coredns, kube-proxy, eks-pod-identity-agent, aws-ebs-csi-driver). Deliberately has no module default for versions — kube-proxy is bound to the Kubernetes minor version, so baking a version in here would break the module on any other minor."
  type = map(object({
    addon_version               = string
    before_compute              = optional(bool, false)
    most_recent                 = optional(bool, false)
    configuration_values        = optional(string)
    resolve_conflicts_on_create = optional(string, "OVERWRITE")
    resolve_conflicts_on_update = optional(string, "OVERWRITE")
    preserve                    = optional(bool, true)
    pod_identity_association = optional(list(object({
      role_arn        = string
      service_account = string
    })))
    service_account_role_arn = optional(string)
  }))
  default = {}

  validation {
    condition     = alltrue([for a in var.addons : length(a.addon_version) > 0])
    error_message = "every addons[*].addon_version must be set and non-empty."
  }

  validation {
    condition     = alltrue([for a in var.addons : a.most_recent == false])
    error_message = "addons[*].most_recent must be false; this repo pins addon versions explicitly."
  }
}

variable "create_system_node_group" {
  description = "Create the single \"system\" EKS managed node group — Karpenter's bootstrap floor."
  type        = bool
  default     = true
}

variable "system_node_group" {
  description = "Sizing and shape for the \"system\" EKS managed node group. Ignored when create_system_node_group = false. The root EBS volume defaults to an encrypted 50 GiB gp3 volume; see README for why the volume size is exposed only through block_device_mappings."
  type = object({
    instance_types = optional(list(string), ["t3.large", "t3a.large"])
    capacity_type  = optional(string, "ON_DEMAND")
    ami_type       = optional(string, "AL2023_x86_64_STANDARD")
    min_size       = optional(number, 2)
    max_size       = optional(number, 4)
    desired_size   = optional(number, 2)
    block_device_mappings = optional(map(object({
      device_name = optional(string)
      ebs = optional(object({
        volume_size           = optional(number)
        volume_type           = optional(string)
        iops                  = optional(number)
        throughput            = optional(number)
        encrypted             = optional(bool)
        kms_key_id            = optional(string)
        delete_on_termination = optional(bool)
      }))
      })), {
      xvda = {
        device_name = "/dev/xvda"
        ebs = {
          volume_size           = 50
          volume_type           = "gp3"
          encrypted             = true
          delete_on_termination = true
        }
      }
    })
    subnet_ids = optional(list(string))
    labels     = optional(map(string), { "node-role" = "system" })
    taints = optional(map(object({
      key    = string
      value  = optional(string)
      effect = string
    })), {})
    iam_role_additional_policies = optional(map(string), {})

    # Pin the AMI release instead of looking up the latest one in SSM. Set both when the
    # operator role cannot call ssm:GetParameter on the EKS optimized-AMI paths.
    use_latest_ami_release_version = optional(bool, true)
    ami_release_version            = optional(string)
  })
  default = {}

  validation {
    condition     = var.system_node_group.desired_size >= var.system_node_group.min_size
    error_message = "system_node_group.desired_size must be >= min_size."
  }

  validation {
    condition     = var.system_node_group.max_size >= var.system_node_group.desired_size
    error_message = "system_node_group.max_size must be >= desired_size."
  }

  validation {
    condition = alltrue([
      for m in var.system_node_group.block_device_mappings : m.ebs == null || m.ebs.encrypted == true
    ])
    error_message = "every system_node_group.block_device_mappings[*].ebs.encrypted must be true; the root volume must stay encrypted."
  }
}

# ---------------------------------------------------------------------------
# IAM permissions boundaries (N11 — effectively mandatory in this estate; see README)
# ---------------------------------------------------------------------------

variable "permissions_boundary_arn" {
  description = "Permissions-boundary ARN applied to every IAM role this module creates, unless overridden per role below. Typed as optional (default null) so the module stays usable by a caller with no boundary at all, but in this estate leaving it unset fails the apply — see README."
  type        = string
  default     = null
}

variable "cluster_iam_role_permissions_boundary" {
  description = "Per-role override for the EKS cluster IAM role's permissions boundary. Falls back to permissions_boundary_arn."
  type        = string
  default     = null
}

variable "system_node_iam_role_permissions_boundary" {
  description = "Per-role override for the system node group IAM role's permissions boundary. Falls back to permissions_boundary_arn. Deliberately not named the same as the upstream root module's node_iam_role_permissions_boundary input, which bounds the EKS Auto Mode node role — a role this module never creates. See README."
  type        = string
  default     = null
}

# ---------------------------------------------------------------------------
# Security groups
# ---------------------------------------------------------------------------

variable "create_security_group" {
  description = "Create the cluster (control-plane) security group."
  type        = bool
  default     = true
}

variable "create_node_security_group" {
  description = "Create the node security group. Required (true) whenever tag_node_security_group_for_discovery is true."
  type        = bool
  default     = true
}

variable "node_security_group_tags" {
  description = "Additional tags for the node security group, merged with the karpenter.sh/discovery tag in locals.tf and passed to upstream's node_security_group_tags input."
  type        = map(string)
  default     = {}
}

variable "security_group_additional_rules" {
  description = "Additional security group rules for the cluster security group, passed straight through to upstream's security_group_additional_rules input."
  type        = any
  default     = {}
}

variable "node_security_group_additional_rules" {
  description = "Additional security group rules for EKS node group (e.g., privileged ports)"
  type        = any
  default     = {}
}

variable "discovery_tag_value" {
  description = "Value written for karpenter.sh/discovery. Falls back to the cluster name."
  type        = string
  default     = null
}

variable "karpenter_discovery_subnet_ids" {
  description = "Subnet ids to tag with karpenter.sh/discovery via aws_ec2_tag (cross-state — these subnets belong to projects/network)."
  type        = list(string)
  default     = []
}

variable "internal_elb_subnet_ids" {
  description = "Subnet ids to tag with kubernetes.io/role/internal-elb via aws_ec2_tag."
  type        = list(string)
  default     = []
}

variable "public_elb_subnet_ids" {
  description = "Subnet ids to tag with kubernetes.io/role/elb via aws_ec2_tag."
  type        = list(string)
  default     = []
}

variable "tag_node_security_group_for_discovery" {
  description = "Merge karpenter.sh/discovery into node_security_group_tags via upstream's own input, never onto the cluster security group. Requires create_node_security_group = true."
  type        = bool
  default     = true

  validation {
    condition     = !var.tag_node_security_group_for_discovery || var.create_node_security_group
    error_message = "tag_node_security_group_for_discovery requires create_node_security_group = true; with no node security group there is nothing to tag."
  }
}

variable "vpc_endpoint_security_group_ids" {
  description = "IDs of VPC interface-endpoint security groups that should accept TCP 443 from this module's node security group. One aws_vpc_security_group_ingress_rule is created per id, referencing the node security group id (never a CIDR). Default [] creates no resources — zero behavioural change for callers who never set it."
  type        = list(string)
  default     = []
}
