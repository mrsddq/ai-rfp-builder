# eks-karpenter Module

Wraps `terraform-aws-modules/eks/aws//modules/karpenter` (`21.25.0`) plus one version-pinned
`helm_release` for `negd-rfpb-mlops-infra`. Spec section 4.4.

Naming and tags come from `terraform/modules/naming`; nothing is hardcoded — no account id,
region, cluster name or ARN appears in this module's code.

## Purpose

Installs Karpenter's controller IAM role, node IAM role, instance profile / access entry, SQS
spot-interruption queue, EKS Pod Identity association and the Karpenter Helm chart itself, by
passing a single `.tfvars` file. `terraform/modules/eks-nodepools` (NodePool / EC2NodeClass CRs) is
a separate, standalone module that consumes this module's `node_iam_role_name` output but is never
referenced from it.

## Resources created

| Resource | Created when |
|---|---|
| `module.karpenter` (`terraform-aws-modules/eks/aws//modules/karpenter`) — controller IAM role, node IAM role, instance profile, access entry, Pod Identity association, SQS interruption queue | `create = true` |
| `helm_release.karpenter` — the Karpenter controller chart | `create = true` and `install_chart = true` |

## Flags

| Flag | Default | Effect |
|---|---|---|
| `create` | `true` | Master switch. When `false`, nothing in this module is created. |
| `install_chart` | `true` | Install the Helm release. `false` takes the IAM chain (roles, Pod Identity, queue) without the release. |
| `create_pod_identity_association` | `true` | Create the controller's EKS Pod Identity association. |
| `create_iam_role` / `create_node_iam_role` | `true` / `true` | Create the controller / node IAM role. |
| `enable_inline_policy` | `true` | Attach the controller policy inline instead of as a managed policy. |
| `create_instance_profile` | `false` | See "Instance profile" below. |
| `create_access_entry` | `true` | Create an `EC2_LINUX` access entry for the node role. |
| `enable_spot_termination` | `true` | Create the SQS interruption queue. |

## Inputs

### Standard (identity and tagging)

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `entity` | `string` | `"ai-solutions"` | no | Fed to the naming factory. |
| `project` | `string` | `"rfp-builder"` | no | Fed to the naming factory. |
| `env` | `string` | — | **yes** | One of `dev`, `dev1`, `uat`, `prod`, `dr`. |
| `region` | `string` | — | **yes** | AWS region. Used for the naming short code. |
| `name_prefix` | `string` | `null` | no | Optional extra name segment. |
| `additional_tags` | `map(string)` | `{}` | no | Extra tags merged over the factory tags. |
| `owner` | `string` | — | **yes** | Value for the `owner` tag. |

### Karpenter

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `create` | `bool` | `true` | no | Master switch. |
| `cluster_name` | `string` | — | **yes** | Name of the EKS cluster to install onto. Non-empty. |
| `cluster_endpoint` | `string` | `""` | no | `settings.clusterEndpoint`. Empty means Karpenter discovers it. |
| `isolated_vpc` | `bool` | `false` | no | `settings.isolatedVPC`. See "Isolated VPC" below. |
| `namespace` | `string` | `"kube-system"` | no | — |
| `service_account` | `string` | `"karpenter"` | no | — |
| `create_pod_identity_association` | `bool` | `true` | no | See "Pod Identity vs IRSA" below. |
| `enable_inline_policy` | `bool` | `true` | no | See "Why the controller policy is inline" below. |
| `create_iam_role` | `bool` | `true` | no | Controller role. |
| `iam_role_name` | `string` | `null` | no | Derived from `cluster_name` when null. |
| `permissions_boundary_arn` | `string` | `null` | no | The single boundary input, same pattern as `eks-cluster`. Effectively mandatory here — the controller role is the highest-privilege identity on the cluster. |
| `iam_role_permissions_boundary_arn` | `string` | `null` | no | Controller role boundary override. Falls back to `permissions_boundary_arn`. |
| `iam_policy_name` | `string` | `null` | no | Derived from the controller role name when null. |
| `create_node_iam_role` | `bool` | `true` | no | — |
| `node_iam_role_name` | `string` | `null` | no | Derived from `cluster_name` when null. |
| `node_iam_role_permissions_boundary` | `string` | `null` | no | Node role boundary override (no `_arn` suffix — upstream's asymmetry). Falls back to `permissions_boundary_arn`. |
| `node_iam_role_additional_policies` | `map(string)` | `{}` | no | — |
| `node_iam_role_attach_cni_policy` | `bool` | `true` | no | — |
| `create_instance_profile` | `bool` | `false` | no | See "Instance profile" below. |
| `create_access_entry` | `bool` | `true` | no | — |
| `enable_spot_termination` | `bool` | `true` | no | Creates the SQS interruption queue. |
| `queue_name` | `string` | `null` | no | Derived by the upstream submodule when null. |
| `install_chart` | `bool` | `true` | no | — |
| `chart_repository` | `string` | `"oci://public.ecr.aws/karpenter"` | no | — |
| `chart_name` | `string` | `"karpenter"` | no | — |
| `chart_version` | `string` | `"1.14.1"` | no | No leading `v`. Validated `^[0-9]+\.[0-9]+\.[0-9]+$`. |
| `replicas` | `number` | `2` | no | `dev` tfvars sets `1` (D6). |
| `log_level` | `string` | `"info"` | no | One of `debug`, `info`, `error`. |
| `node_selector` | `map(string)` | `{ "kubernetes.io/os" = "linux", "node-role" = "system" }` | no | See "Why the controller is pinned to the system node group" below. |
| `tolerations` | `list(object({...}))` | `[{ operator = "Exists" }]` | no | Tolerate all taints. |
| `controller_resources` | `object({...})` | `{}` | no | Chart default is `{}`. |
| `extra_values` | `list(string)` | `[]` | no | Appended after the generated values. |
| `helm_wait` / `helm_timeout` / `helm_atomic` | `bool` / `number` / `bool` | `true` / `600` / `true` | no | — |

## Outputs

| Name | Description |
|---|---|
| `node_iam_role_name`, `node_iam_role_arn` | The node role. `node_iam_role_name` is the value `eks-nodepools` needs (N1). |
| `instance_profile_name`, `instance_profile_arn` | `null` under this module's defaults — see "Instance profile" below. |
| `controller_iam_role_name`, `controller_iam_role_arn` | The controller role. |
| `queue_name`, `queue_arn` | The SQS spot-interruption queue. |
| `namespace`, `service_account` | Where the controller and its ServiceAccount are installed. |
| `chart_version` | The Karpenter chart version installed. |

## Name format

IAM role names are derived directly from `cluster_name`, not from the naming factory's own
`name` output:

```
<cluster_name>-karpenter-controller
<cluster_name>-karpenter-node
```

Only `module.resource_naming.tags` is consumed here — see "Standalone contract" below for why.

## Standalone contract (N2)

Every input is a plain value. This module never references `module.eks_cluster`, declares no
provider block, and works against any cluster whose name and node-subnet discovery tags already
exist — including a cluster it did not create. To point it at a pre-existing cluster, pass that
cluster's name as `cluster_name` and, if the endpoint is already known, `cluster_endpoint`;
nothing else in this module depends on how that cluster came to exist.

## Pod Identity vs IRSA

The controller uses EKS Pod Identity (`create_pod_identity_association`, spec 4.7), not IRSA — the
upstream `modules/karpenter` submodule has no `enable_irsa` / `irsa_oidc_provider_arn` inputs at
`21.x`. IRSA has not gone away from this estate: it still lives in `terraform/modules/iam`, which
`terraform/modules/eks-cluster` exports `oidc_provider_arn` / `cluster_oidc_issuer_url` for (e.g.
the External Secrets Operator role). This module simply has no use for either output.

## Why the controller policy is inline

`enable_inline_policy` defaults to `true`, inverting the upstream default. The generated
controller policy exceeds the 6,144-character managed-policy limit, so it must be attached as an
inline role policy instead (limit 10,240).

## Both IAM roles take one permissions boundary

Two roles, two upstream inputs, one estate-level variable. `permissions_boundary_arn` is the
single boundary input; `iam_role_permissions_boundary_arn` (controller, note the `_arn` suffix)
and `node_iam_role_permissions_boundary` (node, no `_arn` suffix) both fall back to it through
`locals.tf`, so a caller sets one value and cannot leave either role unbounded by accident.
Effectively mandatory: the controller role carries `ec2:RunInstances` and `iam:PassRole`, making it
the highest-privilege identity on the cluster.

## Instance profile

`create_instance_profile` defaults to `false`, matching upstream. With `EC2NodeClass.spec.role`
set — which is what `eks-nodepools` emits — **Karpenter creates and manages the instance profile
itself**; the module does not need to create one. Set `create_instance_profile = true` only for a
caller using `EC2NodeClass.spec.instanceProfile` instead. With the default, `instance_profile_name`
and `instance_profile_arn` are `null`, and nothing in this ticket consumes them.

## Isolated VPC

`isolated_vpc` (`settings.isolatedVPC`) must be `true` for the private-only endpoint topology (see
`eks-cluster`'s README). Left `false` on a private-only cluster, the controller keeps reaching for
the public pricing endpoint and logs pricing-refresh failures indefinitely.

## Why the controller is pinned to the system node group and tolerates everything

`node_selector` defaults to `{ "kubernetes.io/os" = "linux", "node-role" = "system" }` (spec 4.4),
keeping the controller off the very Karpenter-managed nodes it might need to consolidate.
`tolerations` defaults to tolerating every taint (`operator = "Exists"` with no key), so
consolidation on other node pools can never evict the controller. Any caller overriding
`node_selector` must carry `kubernetes.io/os = linux` forward — Helm replaces maps wholesale
rather than merging them, and the chart sets that key by default — and the overriding key must
match whatever the system node group's own labels set, or the controller sits `Pending` forever.

## CRDs are installed but never upgraded

Helm installs the chart's `crds/` on first install but **never upgrades them on subsequent
releases** — a Helm CRD-handling limitation, not specific to this chart. A `chart_version` bump
that changes the `NodePool` / `EC2NodeClass` / `NodeClaim` CRDs needs a deliberate
`kubectl apply -f <chart>/crds/` (or equivalent) alongside the version bump; this module does not
do that for you.

## Usage

```hcl
module "eks_karpenter" {
  source = "../../modules/eks-karpenter"

  entity  = "negd"
  project = "rfp-builder"
  env     = "dev"
  region  = "ap-south-1"
  owner   = "mlops-team"

  cluster_name     = module.eks_cluster.cluster_name
  cluster_endpoint = module.eks_cluster.cluster_endpoint

  permissions_boundary_arn = "arn:aws:iam::000000000000:policy/negd-boundary"

  replicas = 1 # dev (D6)
}
```

Then consume the output `eks-nodepools` needs:

```hcl
module "eks_nodepools" {
  source = "../../modules/eks-nodepools"

  node_iam_role_name = module.eks_karpenter.node_iam_role_name
  # ...
}
```
