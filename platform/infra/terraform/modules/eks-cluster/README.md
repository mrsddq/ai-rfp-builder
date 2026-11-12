# eks-cluster Module

Wraps `terraform-aws-modules/eks/aws` (`21.25.0`) for `negd-rfpb-mlops-infra`. Creates one EKS
cluster with `authentication_mode = "API"` and access entries, KMS envelope encryption, all five
control-plane log types, a caller-pinned `addons` map, and one small system-managed node group that
acts as Karpenter's bootstrap floor.

Naming and tags come from `terraform/modules/naming`; nothing is hardcoded — no account id,
region, VPC id, cluster name or CIDR appears in this module's code.

## Purpose

Deploys the EKS control plane and its bootstrap node group by passing a single `.tfvars` file.
`terraform/modules/eks-karpenter` (Karpenter itself) and `terraform/modules/eks-nodepools`
(NodePool / EC2NodeClass CRs) are separate, standalone modules that consume this module's outputs
but are never referenced from it.

## Resources created

| Resource | Created when |
|---|---|
| `module.eks` (`terraform-aws-modules/eks/aws`) — cluster, KMS key, cluster/node security groups, cluster + system-node IAM roles, addons, system node group | `create_cluster = true` |
| `aws_ec2_tag.karpenter_subnet_discovery` | `create_cluster = true` and `karpenter_discovery_subnet_ids` non-empty |
| `aws_ec2_tag.internal_elb` | `create_cluster = true` and `internal_elb_subnet_ids` non-empty |
| `aws_ec2_tag.public_elb` | `create_cluster = true` and `public_elb_subnet_ids` non-empty |
| `aws_vpc_security_group_ingress_rule.vpc_endpoint_from_nodes` | one per id in `vpc_endpoint_security_group_ids` (default `[]` creates none) |

## Flags

| Flag | Default | Effect |
|---|---|---|
| `create_cluster` | `true` | Master switch. When `false`, nothing in this module is created. |
| `create_system_node_group` | `true` | Create the single `system` EKS managed node group. |
| `create_kms_key` | `true` | Create the KMS key used for secrets envelope encryption. |
| `create_security_group` | `true` | Create the cluster (control-plane) security group. |
| `create_node_security_group` | `true` | Create the node security group. Required whenever `tag_node_security_group_for_discovery = true`. |
| `tag_node_security_group_for_discovery` | `true` | Merge `karpenter.sh/discovery` into the node SG's tags via upstream's `node_security_group_tags`. |
| `endpoint_public_access` | `false` | Enable the public API endpoint. |
| `endpoint_private_access` | `true` | Enable the private (VPC-internal) API endpoint. |

## Inputs

### Standard (identity and tagging)

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `entity` | `string` | `"ai-solutions"` | no | Fed to the naming factory. This estate deploys with `entity = "negd"` in every caller's tfvars (spec amendment D4) — the module default stays `"ai-solutions"` for consistency with every other module under `terraform/modules/`. |
| `project` | `string` | `"rfp-builder"` | no | Fed to the naming factory. |
| `env` | `string` | — | **yes** | One of `dev`, `dev1`, `uat`, `prod`, `dr`. |
| `region` | `string` | — | **yes** | AWS region. Used for the naming short code. |
| `name_prefix` | `string` | `null` | no | Optional extra name segment. |
| `additional_tags` | `map(string)` | `{}` | no | Extra tags merged over the factory tags. |
| `owner` | `string` | — | **yes** | Value for the `owner` tag. |

### Cluster

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `create_cluster` | `bool` | `true` | no | Master switch. |
| `name_override` | `string` | `null` | no | Explicit cluster name, bypassing the naming factory. |
| `kubernetes_version` | `string` | — | **yes** | e.g. `"1.36"`. |
| `vpc_id` | `string` | — | **yes** | Must start with `vpc-`. |
| `subnet_ids` | `list(string)` | — | **yes** | At least 2. |
| `control_plane_subnet_ids` | `list(string)` | `[]` | no | Passed upstream only when non-empty. |
| `endpoint_public_access` / `endpoint_private_access` | `bool` | `false` / `true` | no | See "Endpoint topology" below. |
| `endpoint_public_access_cidrs` | `list(string)` | `[]` | conditionally | Required non-empty when `endpoint_public_access = true`. Never `0.0.0.0/0` or `::/0`. |
| `authentication_mode` | `string` | `"API"` | no | `API` or `API_AND_CONFIG_MAP`. |
| `enable_cluster_creator_admin_permissions` | `bool` | `true` | no | — |
| `access_entries` | `map(object({...}))` | `{}` | no | EKS access entries, passed straight through. |
| `enabled_log_types` | `list(string)` | all five | no | Subset of `api`, `audit`, `authenticator`, `controllerManager`, `scheduler`. |
| `cloudwatch_log_group_retention_in_days` | `number` | `30` | no | See "Control-plane logging" below. |
| `create_kms_key` / `kms_key_deletion_window_in_days` / `kms_key_administrators` | — | `true` / `30` / `[]` | no | KMS key for envelope encryption. |
| `encryption_config_resources` | `list(string)` | `["secrets"]` | no | — |
| `addons` | `map(object({...}))` | `{}` | no | See "Addon versions" below. |
| `create_system_node_group` / `system_node_group` | — | `true` / see below | no | See "System node group" below. |
| `permissions_boundary_arn`, `cluster_iam_role_permissions_boundary`, `system_node_iam_role_permissions_boundary` | `string` | `null` | see below | See "Permissions boundaries" below. |
| `create_security_group` / `security_group_additional_rules` | — | `true` / `{}` | no | Cluster (control-plane) security group. |
| `create_node_security_group` / `node_security_group_tags` | — | `true` / `{}` | no | Node security group. |
| `discovery_tag_value` | `string` | `null` | no | Falls back to the cluster name. |
| `karpenter_discovery_subnet_ids`, `internal_elb_subnet_ids`, `public_elb_subnet_ids` | `list(string)` | `[]` | no | See "Existing-subnet tagging" below. |
| `tag_node_security_group_for_discovery` | `bool` | `true` | no | See "Discovery tag placement" below. |
| `vpc_endpoint_security_group_ids` | `list(string)` | `[]` | no | See "VPC interface-endpoint access" below. |

## Outputs

| Name | Description |
|---|---|
| `name` | Cluster name generated by the naming factory (or `name_override`). |
| `tags` | Tags applied to every resource this module creates. |
| `discovery_tag_value` | Value written for `karpenter.sh/discovery`. |
| `cluster_name`, `cluster_arn`, `cluster_endpoint`, `cluster_certificate_authority_data`, `cluster_version` | Standard cluster identifiers. |
| `cluster_security_group_id`, `cluster_primary_security_group_id` | Control-plane security groups. |
| `node_security_group_id` | The discovery-tagged group Karpenter's `EC2NodeClass` selects on. |
| `oidc_provider_arn`, `cluster_oidc_issuer_url` | Consumed by `modules/iam` for IRSA. |
| `cluster_iam_role_arn` | ARN of the EKS cluster IAM role. |
| `kms_key_arn` | ARN of the envelope-encryption KMS key, or `null` when `create_kms_key = false`. |
| `system_node_group` | Full `eks_managed_node_groups` output map, keyed by `"system"`. |

## Name format

```
<region-short-code>-k8s-<project>-<env>
```

Example: `mum-k8s-rfp-builder-dev` for this module in ap-south-1 (mum).

## Endpoint topology

`endpoint_public_access` and `endpoint_private_access` are independent booleans, not a single
"private cluster" switch — both topologies are supported from one module (N4). The module
defaults to `endpoint_public_access = false`, `endpoint_private_access = true`: a fail-safe,
because a cluster module whose default exposes a public API server is the worse mistake. A caller
who wants the public endpoint asks for it explicitly, together with the CIDR allow-list a
validation then requires.

**Private-only is supported by this module and unreachable in this account today.** Creating the
cluster in that topology is a public AWS API call and works. Everything after it does not: the
`eks-karpenter` and `eks-nodepools` modules' `helm_release` resources authenticate against the
cluster endpoint, and with no public endpoint Terraform must run from inside the VPC — and there is
currently no bastion, VPN, private-subnet CI runner, or Session Manager path (the `ssm`,
`ssmmessages`, `ec2messages` and `eks-auth` interface endpoints are absent from this account).
`dev` is expected to run with the public endpoint **on** and a `/32` allow-list until that
infrastructure exists. Karpenter also needs `settings.isolatedVPC = true` in a genuinely private
VPC, or it reaches for the public pricing endpoint and logs pricing-refresh failures forever
(exposed by `eks-karpenter`'s `isolated_vpc` input).

## Existing-subnet tagging

This module tags **existing** subnets it does not own, via `aws_ec2_tag` (cross-state — the
subnets belong to `projects/network`'s state):

| Tag key | Value | Driven by |
|---|---|---|
| `karpenter.sh/discovery` | `discovery_tag_value` | `karpenter_discovery_subnet_ids` |
| `kubernetes.io/role/internal-elb` | `"1"` | `internal_elb_subnet_ids` |
| `kubernetes.io/role/elb` | `"1"` | `public_elb_subnet_ids` |

None of these tags exist on the VPC's subnets today. `projects/network` **must** carry
`ignore_tags` for these three keys (or explicit `public_subnet_tags` / `private_subnet_tags`
covering them) before this module's tags are applied against real subnets — otherwise the next
`network` apply reclaims and strips all three.

## Discovery tag placement — node security group, never the cluster security group

`karpenter.sh/discovery` goes on the **node** security group, applied through upstream's
`node_security_group_tags` input (merged in `locals.tf`), never through `aws_ec2_tag`. Two
separate reasons:

- **Which security group.** The tag drives `securityGroupSelectorTerms` on every `EC2NodeClass`,
  and whatever it matches is attached to Karpenter-launched instances. The node security group
  carries node-to-node and node-to-control-plane rules — what a worker instance needs. The cluster
  security group is the control-plane ENI group; attaching it to worker instances gives them the
  wrong rule set, and the failure surfaces as `EC2NodeClass` stuck at `Ready=False`, with the cause
  not obvious from the `NodePool`. Tagging both is worse than either, since two matches means every
  launched instance gets both groups. There is deliberately no variable that tags the cluster
  security group — the mistake cannot be re-introduced through tfvars.
- **Which mechanism.** The node security group is created by `module.eks` in *this* state.
  Tagging a same-state resource through a second resource type (`aws_ec2_tag`) is the documented
  footgun: the provider reads all remote tags on refresh, sees a key that is in state but absent
  from `module.eks`'s own `tags` argument, and proposes to remove it — a perpetual diff. Subnets are
  the opposite case (owned by `projects/network`'s state), which is why `aws_ec2_tag` is correct
  for them and wrong for the node security group.

Two caveats:

- With `create_node_security_group = false` there is no security group to tag; the validation on
  `tag_node_security_group_for_discovery` catches that combination at plan time.
- A caller who supplies their own node security group to upstream instead of letting the module
  create one must tag it themselves — `node_security_group_tags` only applies to the group the
  module creates.

## Permissions boundaries — effectively mandatory in this estate

`permissions_boundary_arn` defaults to `null` because a module under `terraform/modules/` must stay
usable by a caller with no boundary at all. In this estate, leaving it unset is not a style choice —
it is a failed apply. The Terraform execution role gates `iam:CreateRole` on an
`iam:PermissionsBoundary` condition, and the denial lands mid-apply, after the cluster already
exists.

This module creates two of the four IAM roles across the `eks-cluster` / `eks-karpenter` ticket;
both resolve from `permissions_boundary_arn` unless overridden per role:

| # | Role | Created by | Upstream input | This module's variable |
|---|---|---|---|---|
| 1 | EKS **cluster** role | root `terraform-aws-modules/eks/aws` | `iam_role_permissions_boundary` | `cluster_iam_role_permissions_boundary` |
| 2 | **System managed node group** role | `modules/eks-managed-node-group`, via `eks_managed_node_groups` | `eks_managed_node_groups["system"].iam_role_permissions_boundary` | `system_node_iam_role_permissions_boundary` |
| 3 | Karpenter controller role | `eks-karpenter` module | `iam_role_permissions_boundary_arn` | (that module's own variable) |
| 4 | Karpenter node role | `eks-karpenter` module | `node_iam_role_permissions_boundary` | (that module's own variable) |

Row 2's variable is deliberately **not** named `node_iam_role_permissions_boundary`: the root
module's own input of that name (`main.tf`, `aws_iam_role.eks_auto`) bounds the **EKS Auto Mode**
node role, which this module never creates. Wiring the boundary there would produce a plan that
looks correct while leaving the system node group's role unbounded — hence
`system_node_iam_role_permissions_boundary`, threaded into the `eks_managed_node_groups["system"]`
entry instead.

## System node group

- **The root volume is encrypted by default, and `disk_size` is deliberately absent.** Under
  upstream's default `use_custom_launch_template = true`, `disk_size` is discarded — the node would
  take the AMI's default root volume, unencrypted, while every Karpenter-launched node
  (`eks-nodepools`) sets `encrypted: true` on its `EC2NodeClass`. `block_device_mappings` is the
  exposed input instead, defaulted to an encrypted 50 GiB gp3 root volume, with a validation that
  rejects `encrypted = false`.
- **`system_node_group.desired_size` defaults to `2` in every environment, including `dev`**, even
  though the Karpenter controller itself runs `replicas = 1` in `dev` (the `eks-karpenter` module's
  input). Two independent reasons: the EKS-managed `coredns` addon runs two replicas with a
  `podAntiAffinity` term, so a single system node either strands a CoreDNS replica or defeats the
  anti-affinity's purpose; and Karpenter can only replace a node by running somewhere — on a single
  system node, an AMI roll or spot reclaim takes the controller and CoreDNS down together with
  nothing left to provision a replacement. Moving to `uat`/`prod`, where the Karpenter chart's
  default of `replicas = 2` takes over, needs only a tfvars change (drop the `dev`-only
  `replicas = 1` override, and confirm `subnet_ids` spans at least two AZs) — no module change.
- The 38-character AWS limit on an IAM `name_prefix` (this repo's generated names exceed it) is why
  `iam_role_use_name_prefix = false` on both the cluster and system-node roles, with explicit
  `iam_role_name` values built in `locals.tf` instead.

## Addon versions

Addon versions are caller-supplied on purpose and carry no module default: `kube-proxy` is bound to
the Kubernetes minor version (e.g. `v1.36.0-eksbuild.17` only applies to `1.36`), so baking a
version in here would break the module against any other minor. `addons[*].most_recent` must stay
`false` — enforced by validation — so a `terraform apply` a year from now installs the exact
version pinned in tfvars, not whatever AWS currently publishes as latest.

An `addons` map that omits the Pod Identity role ARNs for `aws-ebs-csi-driver` and `vpc-cni`
produces a cluster that applies clean and then fails to bind volumes or assign pod IPs — this
module does not create those Pod Identity associations itself; the caller's `addons` entries must
carry `pod_identity_association` or `service_account_role_arn`.

## VPC interface-endpoint access

`vpc_endpoint_security_group_ids` closes the *mechanism* half of the interface-endpoint
security-group gap: for every VPC interface-endpoint security-group id passed in, this module
creates one `aws_vpc_security_group_ingress_rule` allowing TCP 443 from the node security group it
creates — never a CIDR. **The default `[]` is a hard invariant**: `toset([])` produces an empty
`for_each`, so no existing caller sees a new resource unless they explicitly set this input. The
*ownership* half — creating the interface-endpoint security group itself — belongs to
`projects/network`, not to this module; once that security group exists, wiring it here is one
tfvars line.

## Control-plane logging

All five control-plane log types are enabled by default. Retention defaults to 30 days, below
upstream's 90: `audit` and `authenticator` are the two verbose streams, and 90 days of both in `dev`
is a real CloudWatch bill for logs nobody reads. `uat` and `prod` are expected to raise this; the
compliance floor for how high has not been decided and is tracked outside this module.

## Usage

```hcl
module "eks_cluster" {
  source = "../../modules/eks-cluster"

  entity  = "negd"
  project = "rfp-builder"
  env     = "dev"
  region  = "ap-south-1"
  owner   = "mlops-team"

  kubernetes_version = "1.36"
  vpc_id             = "vpc-0123456789abcdef0"
  subnet_ids         = ["subnet-aaaaaaaaaaaaaaaaa", "subnet-bbbbbbbbbbbbbbbbb"]

  endpoint_public_access       = true
  endpoint_private_access      = true
  endpoint_public_access_cidrs = ["203.0.113.10/32"]

  permissions_boundary_arn = "arn:aws:iam::000000000000:policy/negd-boundary"

  addons = {
    vpc-cni = {
      addon_version   = "v1.19.0-eksbuild.1"
      before_compute  = true
      service_account_role_arn = module.vpc_cni_pod_identity.role_arn
    }
    coredns = {
      addon_version = "v1.11.4-eksbuild.2"
    }
    kube-proxy = {
      addon_version = "v1.36.0-eksbuild.17"
    }
    eks-pod-identity-agent = {
      addon_version = "v1.3.4-eksbuild.1"
    }
    aws-ebs-csi-driver = {
      addon_version             = "v1.37.0-eksbuild.1"
      pod_identity_association = [{
        role_arn        = module.ebs_csi_pod_identity.role_arn
        service_account = "ebs-csi-controller-sa"
      }]
    }
  }

  karpenter_discovery_subnet_ids = module.network.private_subnets
  vpc_endpoint_security_group_ids = [module.network_endpoints.security_group_id]
}
```

Then consume the outputs:

```hcl
module "eks_karpenter" {
  source = "../../modules/eks-karpenter"

  cluster_name           = module.eks_cluster.cluster_name
  cluster_endpoint        = module.eks_cluster.cluster_endpoint
  cluster_ca_certificate  = module.eks_cluster.cluster_certificate_authority_data
  # ...
}
```
