# eks-nodepools Module

Renders `helm/charts/karpenter-nodepools` via one version-pinned `helm_release`. Spec section 4.5.
Supersedes `terraform/adhoc/nodepools` (not deleted by this ticket — tracked separately).

## Standalone contract (N1)

Four plain value inputs. No `aws` provider, no `module.eks_cluster` or `module.eks_karpenter`
reference, no data source, no provider block of any kind:

```hcl
module "nodepools" {
  source = "../../modules/eks-nodepools"

  cluster_name        = "<cluster>"                # the new dev cluster, mum-eks-negd-k8s-prod, or any other
  node_iam_role_name  = "<cluster>-karpenter-node"  # the KARPENTER NODE role, not a managed node group's role
  discovery_tag_value = "<cluster>"
  nodepools           = var.nodepools
}
```

Because those are strings, the same module targets the new dev cluster, the existing
owner-managed `mum-eks-negd-k8s-prod`, or any future cluster with no code change. The caller
configures the `helm` provider.

`node_iam_role_name` must name the Karpenter node role that `terraform/modules/eks-karpenter`
creates (its `node_iam_role_name` output) — **not** a managed node group's role. `spec.role` on the
rendered `EC2NodeClass` requires a role that carries the EKS worker policies **and** has an
`EC2_LINUX` access entry on the target cluster; passing the wrong role produces instances that
launch and never join, with nothing in the NodePool to explain why.

### What must already be true for standalone use

The module is portable, but it is not self-sufficient. Four of these five fail silently:

1. A node IAM role exists carrying `AmazonEKSWorkerNodePolicy`, `AmazonEC2ContainerRegistryReadOnly`
   and — unless a custom CNI is in use — `AmazonEKS_CNI_Policy`.
2. That role has an EKS access entry of type `EC2_LINUX` on the target cluster. Without it the
   kubelet's bootstrap token is refused and the instance never registers.
3. `karpenter.sh/discovery = <discovery_tag_value>` is present **on the target subnets and on a
   node security group**. A missing subnet tag leaves `EC2NodeClass` at `Ready=False`; a missing SG
   tag does the same.
4. Karpenter is installed on the cluster with `settings.clusterName = <cluster_name>`, and its CRDs
   serve `karpenter.sh/v1` and `karpenter.k8s.aws/v1`. A 0.x cluster rejects every object this chart
   renders.
5. The caller has configured the `helm` provider against that cluster. This module declares no
   provider block — that is what makes it portable, and it means provider misconfiguration surfaces
   as a Helm auth error rather than as a module error.

## Why a Helm chart, not `kubernetes_manifest`

See `helm/charts/karpenter-nodepools/README.md`. In short: `kubernetes_manifest` dry-runs against
the cluster at Terraform plan time, which cannot work on the first apply of a new cluster whose
Karpenter CRDs do not exist yet. `helm_release` performs no such dry-run.

## The five archetypes (N6)

`local.archetype_defaults` defines all five archetypes whether or not the caller uses them. Which
pools get created is decided entirely by which keys appear in `var.nodepools`, filtered further by
the `enabled` resolution below.

| Archetype | Instance selection | Capacity | Taints | Labels | Limits | Consolidation | Weight | Root vol |
|---|---|---|---|---|---|---|---|---|
| `general` | categories `c`,`m`,`r`; generation `Gt 4` | `on-demand`, `spot` | none | `node-role=general` | `cpu=500`, `memory=2000Gi` | `WhenEmptyOrUnderutilized` / `300s` | 10 | `100Gi` |
| `memory` | category `r`; generation `Gt 5` | `on-demand` | none (D9) | `node-role=memory` | `cpu=256`, `memory=4000Gi` | `WhenEmpty` / `600s` | 10 | `200Gi` |
| `gpu-primary` | families `g6e` (L40S), `p4d` (A100 40GB) — plus the D5 guard below | `on-demand` | `nvidia.com/gpu=present:NoSchedule` | `node-role=gpu`, `gpu-class=primary`, `nvidia.com/gpu=present` | `nvidia.com/gpu=8` | `WhenEmpty` / `900s` | **10** | `500Gi` |
| `gpu-fallback` | families `g5` (A10G), `g6` (L4) | `on-demand` | `nvidia.com/gpu=present:NoSchedule` | `node-role=gpu`, `gpu-class=fallback`, `nvidia.com/gpu=present` | `nvidia.com/gpu=8` | `WhenEmpty` / `900s` | **15** | `300Gi` |
| `gpu-embed` | family `g5` (A10G) | `on-demand` | `nvidia.com/gpu=present:NoSchedule` | `node-role=gpu`, `gpu-class=embed`, `nvidia.com/gpu=present` | `nvidia.com/gpu=4` | `WhenEmpty` / `600s` | **20** | `200Gi` |

All five default `expire_after = "720h"` (the CRD default; 30 days, so AMIs still roll) and
`termination_grace_period = "24h"` for the CPU pools, `"1h"` for GPU pools. All five set
`consolidate_after` explicitly — `consolidateAfter` is CRD-required with no usable default, and the
module guarantees a value is always emitted.

The GPU taint value (`nvidia.com/gpu=present:NoSchedule`) matches the repo convention in the root
`CLAUDE.md` and the parked GPU pool in `terraform/adhoc/nodepools`, so existing workload
tolerations keep working.

### The `gpu-primary` cost guard (spec amendment D5), and why the weights are inverted

`p4d` has exactly one size — `p4d.24xlarge`, 8x A100 40GB, roughly 30x the hourly cost of a small
`g6e`. All three GPU archetypes carry the same taint and the same `nvidia.com/gpu=present` label,
so an unqualified single-GPU pod satisfies every GPU pool's requirements — **NodePool requirements
constrain the node, not the pod** — and Karpenter schedules to the highest-weight pool the pod can
use.

**Resolution: cheapest pool highest.** `gpu-embed` weight 20, `gpu-fallback` 15, `gpu-primary` 10.
Karpenter tries the highest-weight pool first and falls through to the next only when the pod's
requests cannot be satisfied there. A one-GPU pod lands on `gpu-embed` (`g5`, A10G); an 8-GPU pod
cannot fit `gpu-embed`'s `nvidia.com/gpu = 4` limit and falls through to `gpu-fallback`; only a pod
that fits neither reaches `gpu-primary`.

**The trade-off.** Karpenter's only signals are the pod's resource requests. GPU *count* and memory
are expressible; **GPU model is not**. A workload that needs 48 GB of L40S rather than 24 GB of
A10G (Qwen3-32B INT4 is the case in point) cannot express that through requests, and under
cheapest-first weighting lands on `gpu-fallback` and fails at load time rather than at schedule
time. The only fix is for that one workload to pin `karpenter.k8s.aws/instance-family` (or
`instance-gpu-manufacturer`) in its own `nodeSelector` — an exception on the workload that needs it,
not a label every GPU workload must carry. `projects/services` owns that pinning when it lands.

**The D5 guard rows**, emitted on top of `gpu-primary`'s `instance-family` requirement:

```yaml
- key: karpenter.k8s.aws/instance-gpu-count   # row 1 — real multi-GPU capacity
  operator: Gt
  values: ["1"]
- key: karpenter.k8s.aws/instance-size        # row 2 — bound the size; 16xlarge deliberately absent
  operator: In
  values: ["12xlarge", "24xlarge", "48xlarge"]
```

`g6e.16xlarge` is a **single-GPU** instance (1 GPU / 64 vCPU, versus `g6e.12xlarge` 4/48,
`g6e.24xlarge` 4/96, `g6e.48xlarge` 8/192, `p4d.24xlarge` 8/96), so row 1 already excludes it and
listing it in row 2 would admit nothing. **The admissible instance set for `gpu-primary` is
therefore exactly four types: `g6e.12xlarge`, `g6e.24xlarge`, `g6e.48xlarge`, `p4d.24xlarge`.** Row
2 still admits `24xlarge` because excluding it would eliminate `p4d` from the pool entirely; the
pool's `nvidia.com/gpu = 8` limit caps exposure at one such node.

Both rows are plain entries in the requirement list — a caller can override `instance_sizes` or add
to `extra_requirements` per pool. Neither row is hard-coded in the chart; the chart receives a
finished `requirements` list and renders it verbatim.

## `enabled` resolution — GPU pools default off (decision, 2026-09-09)

`enabled` on each `nodepools` entry has **no type-level default** (`optional(bool)`, resolves to
`null` when omitted). `local.nodepools_enabled` resolves it per pool: the caller's explicit choice
(`true` or `false`) always wins; an **omitted** `enabled` defaults to `false` for a `gpu-*`
archetype and `true` for everything else:

```hcl
nodepools_enabled = {
  for k, v in var.nodepools :
  k => v.enabled != null ? v.enabled : !startswith(v.archetype, "gpu-")
}
```

Spec section 6.1's GPU quota is 0 vCPU in this account, so the module itself keeps GPU pools off
rather than relying on every caller's tfvars to remember to disable them. `local.effective` filters
on `local.nodepools_enabled[k]`, not on `v.enabled` directly, so a caller who never mentions
`enabled` for a GPU pool gets a pool that is defined but not rendered, and a caller who never
mentions it for any other archetype gets one that is.

## `nodepools` schema

| Field | Type | Notes |
|---|---|---|
| `enabled` | `optional(bool)` | See resolution above. |
| `archetype` | `string` | One of `general`, `memory`, `gpu-primary`, `gpu-fallback`, `gpu-embed`. |
| `node_class` | `optional(string)` | Defaults to the archetype name. |
| `weight` | `optional(number)` | Defaults to the archetype's weight. |
| `limits` | `optional(map(string))` | Wholesale replaces the archetype default when set. |
| `instance_families` | `optional(list(string))` | Must not contain `g4dn` or `p4de` (enforced). |
| `instance_categories` | `optional(list(string))` | |
| `instance_generation_gt` | `optional(string)` | |
| `instance_sizes` | `optional(list(string))` | |
| `instance_gpu_count_gt` | `optional(string)` | D5 guard on `gpu-primary`; overridable per pool. |
| `capacity_types` | `optional(list(string))` | Subset of `on-demand`, `spot`, `reserved`. |
| `architectures` | `optional(list(string), ["amd64"])` | |
| `zones` | `optional(list(string), [])` | Empty by default — see AZ note below. |
| `labels` | `optional(map(string), {})` | Merged additively over the archetype's default labels. |
| `annotations` | `optional(map(string), {})` | |
| `taints` | `optional(list(object({key, value, effect})))` | `effect` one of `NoSchedule`, `PreferNoSchedule`, `NoExecute`. |
| `startup_taints` | `optional(list(object({key, value, effect})), [])` | Same effect validation. |
| `expire_after` | `optional(string)` | |
| `termination_grace_period` | `optional(string)` | |
| `consolidation_policy` | `optional(string)` | One of `WhenEmpty`, `WhenEmptyOrUnderutilized`, `Balanced`. |
| `consolidate_after` | `optional(string)` | |
| `budgets` | `optional(list(map(string)))` | |
| `ami_alias` | `optional(string)` | Falls back to `var.default_ami_alias`. |
| `root_volume` | `optional(object({...}))` | Falls back to `var.default_root_volume`, then the archetype default. |
| `extra_requirements` | `optional(list(object({key, operator, values, min_values})), [])` | Passed through verbatim. |

## Restricted `instance_tags` keys

`var.instance_tags` rejects empty keys and any key matching `eks:eks-cluster-name`, any
`kubernetes.io/cluster/*` key, `karpenter.sh/nodepool`, `karpenter.sh/nodeclaim`, or
`karpenter.k8s.aws/ec2nodeclass`. The `EC2NodeClass` CRD carries CEL rules that refuse exactly
these; a caller who adds `kubernetes.io/cluster/<name> = owned` (a very common EKS habit) would
otherwise get an apply-time CEL rejection with no visible cause.

## AZ-pinning warning

`zones` is empty by default (N5) because pinning a pool to a zone is how you get unschedulable GPU
pods. **`g6e` (L40S) is not offered in `ap-south-1c`** specifically — not in every zone — so a
validation block rejects any pool whose instance selection can produce a `g6e` node (explicit
`instance_families`, or `gpu-primary`'s own default family list) while `zones` includes
`ap-south-1c`.

## Banned instance families

`g4dn` and `p4de` are rejected by variable validation, never selectable regardless of archetype
defaults or per-pool overrides: `p4de` is **not offered in `ap-south-1`**; `g4dn` **is** offered in
every zone in this region but is excluded on **capability** — its 16 GB of T4 memory is too small
for the models served here (Qwen3-32B INT4, Mistral Small 3).

## Requirement key domain

Requirement keys use `karpenter.k8s.aws/*` and `karpenter.sh/*`, not `eks.amazonaws.com/*` — the
latter are EKS Auto Mode labels that self-hosted Karpenter treats as unrecognised custom labels
that constrain nothing.

## Inputs

| Name | Type | Default | Notes |
|---|---|---|---|
| `create` | `bool` | `true` | Master switch. |
| `cluster_name` | `string` | — (**required**) | Non-empty; used for labels and the release name. |
| `node_iam_role_name` | `string` | — (**required**) | Node role **name**, not ARN. |
| `discovery_tag_value` | `string` | — (**required**) | Value of `karpenter.sh/discovery` on subnets and SGs. |
| `nodepools` | `map(object({...}))` | `{}` | See schema above. |
| `release_name` | `string` | `"karpenter-nodepools"` | |
| `namespace` | `string` | `"kube-system"` | Objects are cluster-scoped; only affects Helm's release metadata. |
| `chart_path` | `string` | `null` | Resolved to `helm/charts/karpenter-nodepools` (repo-root-relative) when null. |
| `common_labels` | `map(string)` | `{}` | |
| `instance_tags` | `map(string)` | `{}` | See restricted keys above. |
| `default_ami_alias` | `string` | `"al2023@latest"` | |
| `default_root_volume` | `object({...})` | `{}` | Fields default to `/dev/xvda`, `100Gi`, `gp3`, `3000` IOPS, `125` throughput, encrypted, delete-on-termination. |
| `helm_wait` | `bool` | `true` | |
| `helm_timeout` | `number` | `600` | |
| `helm_atomic` | `bool` | `true` | |

## Outputs

| Name | Description |
|---|---|
| `nodepool_names` | Sorted names of the rendered NodePools. |
| `node_class_names` | Sorted names of the rendered EC2NodeClasses. |
| `release_name`, `namespace`, `chart_path` | Release configuration as resolved. |
| `archetypes_available` | Sorted keys of `local.archetype_defaults`. |
| `rendered_values` | Exactly the values map handed to the `helm_release` — the input for verification against the module's own archetype logic, not a chart fixture. |

## Usage

```hcl
module "eks_nodepools" {
  source = "../../modules/eks-nodepools"

  cluster_name        = module.eks_cluster.cluster_name
  node_iam_role_name  = module.eks_karpenter.node_iam_role_name
  discovery_tag_value = module.eks_cluster.cluster_name

  nodepools = {
    general = { archetype = "general" } # enabled omitted -> resolves to true

    gpu-primary = {
      archetype = "gpu-primary"
      enabled   = true # must be explicit — omitted resolves to false
    }
  }
}
```
