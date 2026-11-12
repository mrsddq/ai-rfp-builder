# A variable default cannot reference path.module, so var.chart_path defaults to null and the real
# default is resolved here. terraform/modules/eks-nodepools -> ../../.. is the repo root; the
# working precedent at this depth is helm/charts/vllm, not helm/charts/evidently (a .gitkeep only).
locals {
  chart_path = coalesce(var.chart_path, "${path.module}/../../../helm/charts/karpenter-nodepools")

  gpu_taint = [{ key = "nvidia.com/gpu", value = "present", effect = "NoSchedule" }]

  # local.archetype_defaults defines all five archetypes whether or not the caller uses them. Which
  # pools get created is decided entirely by which keys appear in var.nodepools (filtered below by
  # local.nodepools_enabled). Fields left null here have no archetype-level default and fall through
  # to var.default_ami_alias / var.default_root_volume, or stay null/empty in the rendered pool.
  archetype_defaults = {
    general = {
      instance_categories      = ["c", "m", "r"]
      instance_generation_gt   = "4"
      instance_families        = null
      instance_sizes           = null
      instance_gpu_count_gt    = null
      capacity_types           = ["on-demand", "spot"]
      taints                   = null
      labels                   = { "node-role" = "general" }
      limits                   = { cpu = "500", memory = "2000Gi" }
      consolidation_policy     = "WhenEmptyOrUnderutilized"
      consolidate_after        = "300s"
      weight                   = 10
      expire_after             = "720h"
      termination_grace_period = "24h"
      root_volume              = { volume_size = "100Gi" }
    }
    memory = {
      instance_categories    = ["r"]
      instance_generation_gt = "5"
      instance_families      = null
      instance_sizes         = null
      instance_gpu_count_gt  = null
      capacity_types         = ["on-demand"]
      # Untainted by decision D9 (spec 9.15) — memory pool is not GPU, no shared-taint convention.
      taints                   = null
      labels                   = { "node-role" = "memory" }
      limits                   = { cpu = "256", memory = "4000Gi" }
      consolidation_policy     = "WhenEmpty"
      consolidate_after        = "600s"
      weight                   = 10
      expire_after             = "720h"
      termination_grace_period = "24h"
      root_volume              = { volume_size = "200Gi" }
    }
    "gpu-primary" = {
      instance_categories = null
      # instance_generation_gt intentionally null: the family list below already narrows enough.
      instance_generation_gt = null
      instance_families      = ["g6e", "p4d"]
      # D5 guard: a node in this pool must carry real multi-GPU capacity (row 1) and stay within a
      # bounded instance size (row 2). g6e.16xlarge is deliberately absent from instance_sizes: it is
      # a SINGLE-GPU variant, so instance_gpu_count_gt already excludes it and listing it here would
      # admit nothing. The admissible set is exactly: g6e.12xlarge, g6e.24xlarge, g6e.48xlarge,
      # p4d.24xlarge.
      instance_sizes        = ["12xlarge", "24xlarge", "48xlarge"]
      instance_gpu_count_gt = "1"
      capacity_types        = ["on-demand"]
      taints                = local.gpu_taint
      labels                = { "node-role" = "gpu", "gpu-class" = "primary", "nvidia.com/gpu" = "present" }
      limits                = { "nvidia.com/gpu" = "8" }
      consolidation_policy  = "WhenEmpty"
      consolidate_after     = "900s"
      # Weight 10 — lowest of the three GPU archetypes, deliberately (spec amendment D5). Karpenter
      # tries the highest-weight pool a pod can use first, and NodePool requirements constrain the
      # node, not the pod: an unqualified single-GPU pod satisfies every GPU pool's requirements, so
      # putting the most expensive pool at the top weight would route every GPU pod onto it. Cheapest
      # pool highest (gpu-embed 20, gpu-fallback 15, gpu-primary 10) makes Karpenter fall through to
      # gpu-primary only when a pod's requests fit nowhere cheaper.
      weight                   = 10
      expire_after             = "720h"
      termination_grace_period = "1h"
      root_volume              = { volume_size = "500Gi" }
    }
    "gpu-fallback" = {
      instance_categories      = null
      instance_generation_gt   = null
      instance_families        = ["g5", "g6"]
      instance_sizes           = null
      instance_gpu_count_gt    = null
      capacity_types           = ["on-demand"]
      taints                   = local.gpu_taint
      labels                   = { "node-role" = "gpu", "gpu-class" = "fallback", "nvidia.com/gpu" = "present" }
      limits                   = { "nvidia.com/gpu" = "8" }
      consolidation_policy     = "WhenEmpty"
      consolidate_after        = "900s"
      weight                   = 15
      expire_after             = "720h"
      termination_grace_period = "1h"
      root_volume              = { volume_size = "300Gi" }
    }
    "gpu-embed" = {
      instance_categories      = null
      instance_generation_gt   = null
      instance_families        = ["g5"]
      instance_sizes           = null
      instance_gpu_count_gt    = null
      capacity_types           = ["on-demand"]
      taints                   = local.gpu_taint
      labels                   = { "node-role" = "gpu", "gpu-class" = "embed", "nvidia.com/gpu" = "present" }
      limits                   = { "nvidia.com/gpu" = "4" }
      consolidation_policy     = "WhenEmpty"
      consolidate_after        = "600s"
      weight                   = 20
      expire_after             = "720h"
      termination_grace_period = "1h"
      root_volume              = { volume_size = "200Gi" }
    }
  }

  # enabled resolves per pool before the filter runs (decision, 2026-09-09): the caller's explicit
  # choice always wins, and only an OMITTED enabled falls back to a default — false for a gpu-*
  # archetype, true for everything else. Spec section 6.1's GPU quota is 0 vCPU in this account, so
  # the module itself keeps GPU pools off rather than relying on every caller's tfvars to remember to
  # disable them.
  nodepools_enabled = {
    for k, v in var.nodepools :
    k => v.enabled != null ? v.enabled : !startswith(v.archetype, "gpu-")
  }

  # Merges each pool's archetype default with its own overrides, then filters on
  # local.nodepools_enabled (not on v.enabled directly) so a caller who never mentions enabled for a
  # GPU pool gets a pool that is defined but not rendered, and one who never mentions it for any
  # other archetype gets one that is.
  effective = {
    for k, v in var.nodepools : k => {
      node_class               = coalesce(v.node_class, v.archetype)
      weight                   = coalesce(v.weight, local.archetype_defaults[v.archetype].weight)
      limits                   = try(coalesce(v.limits, local.archetype_defaults[v.archetype].limits), null)
      instance_families        = try(coalesce(v.instance_families, local.archetype_defaults[v.archetype].instance_families), null)
      instance_categories      = try(coalesce(v.instance_categories, local.archetype_defaults[v.archetype].instance_categories), null)
      instance_generation_gt   = try(coalesce(v.instance_generation_gt, local.archetype_defaults[v.archetype].instance_generation_gt), null)
      instance_sizes           = try(coalesce(v.instance_sizes, local.archetype_defaults[v.archetype].instance_sizes), null)
      instance_gpu_count_gt    = try(coalesce(v.instance_gpu_count_gt, local.archetype_defaults[v.archetype].instance_gpu_count_gt), null)
      capacity_types           = try(coalesce(v.capacity_types, local.archetype_defaults[v.archetype].capacity_types), null)
      architectures            = v.architectures
      zones                    = v.zones
      labels                   = merge(local.archetype_defaults[v.archetype].labels, v.labels)
      annotations              = v.annotations
      taints                   = v.taints != null ? v.taints : local.archetype_defaults[v.archetype].taints
      startup_taints           = v.startup_taints
      expire_after             = coalesce(v.expire_after, local.archetype_defaults[v.archetype].expire_after)
      termination_grace_period = coalesce(v.termination_grace_period, local.archetype_defaults[v.archetype].termination_grace_period)
      consolidation_policy     = coalesce(v.consolidation_policy, local.archetype_defaults[v.archetype].consolidation_policy)
      consolidate_after        = coalesce(v.consolidate_after, local.archetype_defaults[v.archetype].consolidate_after)
      budgets                  = v.budgets
      ami_alias                = coalesce(v.ami_alias, var.default_ami_alias)
      # Only genuinely-set fields from the per-pool override participate: a partial root_volume
      # object converts unset optional attributes to null, and merging those nulls in directly would
      # clobber the archetype/module defaults for every field the caller did not mention.
      root_volume = merge(
        var.default_root_volume,
        local.archetype_defaults[v.archetype].root_volume,
        v.root_volume == null ? {} : { for rk, rv in v.root_volume : rk => rv if rv != null }
      )
      extra_requirements = v.extra_requirements
    }
    if local.nodepools_enabled[k]
  }

  # nodePools values map — one entry per enabled pool. requirements is assembled from the merged
  # per-pool fields, in the order documented in the module README.
  node_pools = {
    for k, e in local.effective : k => {
      nodeClass = e.node_class
      requirements = concat(
        [{ key = "kubernetes.io/arch", operator = "In", values = e.architectures }],
        e.capacity_types == null ? [] : [{ key = "karpenter.sh/capacity-type", operator = "In", values = e.capacity_types }],
        e.instance_categories == null ? [] : [{ key = "karpenter.k8s.aws/instance-category", operator = "In", values = e.instance_categories }],
        e.instance_families == null ? [] : [{ key = "karpenter.k8s.aws/instance-family", operator = "In", values = e.instance_families }],
        e.instance_generation_gt == null ? [] : [{ key = "karpenter.k8s.aws/instance-generation", operator = "Gt", values = [e.instance_generation_gt] }],
        e.instance_sizes == null ? [] : [{ key = "karpenter.k8s.aws/instance-size", operator = "In", values = e.instance_sizes }],
        e.instance_gpu_count_gt == null ? [] : [{ key = "karpenter.k8s.aws/instance-gpu-count", operator = "Gt", values = [e.instance_gpu_count_gt] }],
        length(e.zones) == 0 ? [] : [{ key = "topology.kubernetes.io/zone", operator = "In", values = e.zones }],
        e.extra_requirements
      )
      weight                 = e.weight
      labels                 = e.labels
      annotations            = e.annotations
      taints                 = e.taints
      startupTaints          = e.startup_taints
      expireAfter            = e.expire_after
      terminationGracePeriod = e.termination_grace_period
      limits                 = e.limits
      consolidationPolicy    = e.consolidation_policy
      consolidateAfter       = e.consolidate_after
      budgets                = e.budgets
    }
  }

  # nodeClasses keyed by node_class name, de-duplicated: two pools may share one class. When more
  # than one enabled pool shares a node_class, the first pool by sorted key order supplies amiAlias
  # and rootVolume for that class.
  node_class_names = distinct([for k, e in local.effective : e.node_class])

  node_classes = {
    for nc in local.node_class_names : nc => {
      role              = var.node_iam_role_name
      discoveryTagValue = var.discovery_tag_value
      amiAlias          = [for k, e in local.effective : e.ami_alias if e.node_class == nc][0]
      rootVolume        = [for k, e in local.effective : e.root_volume if e.node_class == nc][0]
      tags              = var.instance_tags
    }
  }
}
