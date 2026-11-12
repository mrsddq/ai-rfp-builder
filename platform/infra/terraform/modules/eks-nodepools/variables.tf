# No naming factory here: this module creates no AWS resource, so there is nothing to name or tag
# in AWS. It follows modules/k8s-helm (pure-Kubernetes, no ../naming) rather than modules/vpc.

variable "create" {
  description = "Master switch. When false, nothing in this module is created."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# The standalone contract (N1) — four plain values, no module reference
# ---------------------------------------------------------------------------

variable "cluster_name" {
  description = "Name of the target EKS cluster. Used only for labels and the release name — this module never references module.eks_cluster or module.eks_karpenter directly, so the same module targets any cluster whose name and node role already exist."
  type        = string
  validation {
    condition     = length(var.cluster_name) > 0
    error_message = "cluster_name must not be empty."
  }
}

variable "node_iam_role_name" {
  description = "EC2NodeClass.spec.role — the Karpenter NODE role name (not ARN, and not a managed node group's role). This is terraform/modules/eks-karpenter's node_iam_role_name output, passed as a plain string to keep the two modules decoupled."
  type        = string
  validation {
    condition     = length(var.node_iam_role_name) > 0
    error_message = "node_iam_role_name must not be empty."
  }
  validation {
    condition     = !startswith(var.node_iam_role_name, "arn:")
    error_message = "node_iam_role_name must be a role NAME, not an ARN — EC2NodeClass.spec.role takes a name."
  }
}

variable "discovery_tag_value" {
  description = "Value of karpenter.sh/discovery expected on the target subnets and node security group. EC2NodeClass stays Ready=False without a matching subnet tag, and finds no ENIs without a matching security-group tag."
  type        = string
  validation {
    condition     = length(var.discovery_tag_value) > 0
    error_message = "discovery_tag_value must not be empty."
  }
}

# ---------------------------------------------------------------------------
# Node pools
# ---------------------------------------------------------------------------

variable "nodepools" {
  description = "One entry per NodePool/EC2NodeClass pair, key = pool name. All five archetypes are defined internally in locals.tf; only the archetypes named here are rendered."
  type = map(object({
    enabled                  = optional(bool) # no type-level default — see locals.tf nodepools_enabled
    archetype                = string
    node_class               = optional(string) # defaults to the archetype name
    weight                   = optional(number)
    limits                   = optional(map(string))
    instance_families        = optional(list(string))
    instance_categories      = optional(list(string))
    instance_generation_gt   = optional(string)
    instance_sizes           = optional(list(string))
    instance_gpu_count_gt    = optional(string) # D5 guard on gpu-primary
    capacity_types           = optional(list(string))
    architectures            = optional(list(string), ["amd64"])
    zones                    = optional(list(string), []) # EMPTY BY DEFAULT — see N5
    labels                   = optional(map(string), {})
    annotations              = optional(map(string), {})
    taints                   = optional(list(object({ key = string, value = optional(string), effect = string })))
    startup_taints           = optional(list(object({ key = string, value = optional(string), effect = string })), [])
    expire_after             = optional(string)
    termination_grace_period = optional(string)
    consolidation_policy     = optional(string)
    consolidate_after        = optional(string)
    budgets                  = optional(list(map(string)))
    ami_alias                = optional(string)
    root_volume = optional(object({
      device_name           = optional(string)
      volume_size           = optional(string)
      volume_type           = optional(string)
      iops                  = optional(number)
      throughput            = optional(number)
      encrypted             = optional(bool)
      delete_on_termination = optional(bool)
    }))
    extra_requirements = optional(list(object({
      key        = string
      operator   = string
      values     = optional(list(string))
      min_values = optional(number)
    })), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for k, v in var.nodepools : contains(["general", "memory", "gpu-primary", "gpu-fallback", "gpu-embed"], v.archetype)])
    error_message = "nodepools[*].archetype must be one of: general, memory, gpu-primary, gpu-fallback, gpu-embed."
  }

  validation {
    # The || operator does not short-circuit its right-hand function-call operand in Terraform, so
    # contains() would still be evaluated — and error — on a null consolidation_policy. The ternary
    # form below does short-circuit.
    condition     = alltrue([for k, v in var.nodepools : v.consolidation_policy == null ? true : contains(["WhenEmpty", "WhenEmptyOrUnderutilized", "Balanced"], v.consolidation_policy)])
    error_message = "nodepools[*].consolidation_policy, when set, must be one of: WhenEmpty, WhenEmptyOrUnderutilized, Balanced."
  }

  validation {
    # Same short-circuit requirement as consolidation_policy above.
    condition     = alltrue([for k, v in var.nodepools : v.capacity_types == null ? true : length(setsubtract(v.capacity_types, ["on-demand", "spot", "reserved"])) == 0])
    error_message = "nodepools[*].capacity_types, when set, must be a subset of: on-demand, spot, reserved."
  }

  validation {
    # banned_instance_families (N5 / C2): neither family may ever be selected. condition and
    # error_message below name both explicitly, per spec amendment C2's requirement to say why each
    # is excluded.
    condition     = alltrue([for k, v in var.nodepools : !contains(coalesce(v.instance_families, []), "g4dn") && !contains(coalesce(v.instance_families, []), "p4de")])
    error_message = "nodepools[*].instance_families must not include g4dn or p4de: p4de is not offered in ap-south-1, and g4dn is offered but its 16 GB T4 GPU memory is too small for the models served here (Qwen3-32B INT4, Mistral Small 3)."
  }

  validation {
    condition = alltrue(flatten([
      for k, v in var.nodepools : concat(
        [for t in coalesce(v.taints, []) : contains(["NoSchedule", "PreferNoSchedule", "NoExecute"], t.effect)],
        [for t in coalesce(v.startup_taints, []) : contains(["NoSchedule", "PreferNoSchedule", "NoExecute"], t.effect)]
      )
    ]))
    error_message = "nodepools[*].taints[*].effect and nodepools[*].startup_taints[*].effect must be one of: NoSchedule, PreferNoSchedule, NoExecute."
  }

  validation {
    # N5: zones is empty unless a caller sets it deliberately — pinning a pool to a zone is how you
    # get unschedulable GPU pods. g6e (L40S) is absent from ap-south-1c specifically (not from every
    # zone), so the one concrete rule enforced here is: a pool whose instance selection can produce a
    # g6e node must not be zoned to ap-south-1c. gpu-primary's own archetype default family list
    # includes g6e even when instance_families is left unset, so that default is considered here too.
    condition = alltrue([
      for k, v in var.nodepools :
      !(
        contains(v.zones, "ap-south-1c") &&
        contains(coalesce(v.instance_families, v.archetype == "gpu-primary" ? ["g6e", "p4d"] : []), "g6e")
      )
    ])
    error_message = "nodepools[*].zones must not pin a g6e-eligible pool to ap-south-1c — g6e (L40S) is not offered in that zone, and the result is an EC2NodeClass that never finds capacity."
  }
}

# ---------------------------------------------------------------------------
# Release configuration
# ---------------------------------------------------------------------------

variable "release_name" {
  description = "Helm release name."
  type        = string
  default     = "karpenter-nodepools"
}

variable "namespace" {
  description = "Namespace the release's Kubernetes objects are recorded against. NodePool/EC2NodeClass are cluster-scoped, so this only affects where Helm stores its release metadata."
  type        = string
  default     = "kube-system"
}

variable "chart_path" {
  description = "Local path to the karpenter-nodepools chart. Defaults to helm/charts/karpenter-nodepools relative to the repo root when null — a variable default cannot reference path.module, so the real default is resolved in locals.tf."
  type        = string
  default     = null
}

variable "common_labels" {
  description = "Merged into every rendered object's metadata.labels, alongside the chart's own managed-by/name/version labels."
  type        = map(string)
  default     = {}
}

variable "instance_tags" {
  description = "Merged into every EC2NodeClass spec.tags and stamped on Karpenter-launched instances."
  type        = map(string)
  default     = {}

  validation {
    condition     = alltrue([for k, v in var.instance_tags : length(k) > 0])
    error_message = "instance_tags keys must not be empty."
  }

  validation {
    # The EC2NodeClass CRD carries CEL rules that refuse exactly these keys/prefixes. A caller who
    # adds kubernetes.io/cluster/<name> = owned — a very common EKS habit — would otherwise get an
    # apply-time CEL rejection with no visible cause.
    condition = alltrue([
      for k, v in var.instance_tags :
      k != "eks:eks-cluster-name" &&
      !startswith(k, "kubernetes.io/cluster/") &&
      k != "karpenter.sh/nodepool" &&
      k != "karpenter.sh/nodeclaim" &&
      k != "karpenter.k8s.aws/ec2nodeclass"
    ])
    error_message = "instance_tags must not set eks:eks-cluster-name, any kubernetes.io/cluster/* key, karpenter.sh/nodepool, karpenter.sh/nodeclaim, or karpenter.k8s.aws/ec2nodeclass — the EC2NodeClass CRD's CEL rules reject all five at apply time."
  }
}

variable "default_ami_alias" {
  description = "amiSelectorTerms alias for any nodeClass not overriding ami_alias per pool."
  type        = string
  default     = "al2023@latest"
}

variable "default_root_volume" {
  description = "Root volume fields for any nodeClass not overriding root_volume per pool."
  type = object({
    device_name           = optional(string, "/dev/xvda")
    volume_size           = optional(string, "100Gi")
    volume_type           = optional(string, "gp3")
    iops                  = optional(number, 3000)
    throughput            = optional(number, 125)
    encrypted             = optional(bool, true)
    delete_on_termination = optional(bool, true)
  })
  default = {}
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
