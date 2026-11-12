# NEGATIVE FIXTURE — this file MUST NOT pass a validation-evaluating check (terraform console; see
# README.md and plan section 1.2.1 for why terraform validate does not evaluate -var-file at all,
# and why terraform console exits 0 on a validation failure regardless).
#
# A copy of vars/example.tfvars with one nodepools entry's archetype changed from "general" to the
# nonexistent "gpu-huge". It exists solely so the archetype enum has a negative test — a gate that
# only ever runs the passing case proves nothing about the validation it claims to exercise. A run
# where this file's module.eks_nodepools.nodepool_names evaluates with no Error: means the archetype
# enum (modules/eks-nodepools/variables.tf's nodepools validation block) has been lost.

env    = "dev"
region = "ap-south-1"
owner  = "mlops-team"

# entity = "negd" (spec amendment D4) matches terraform/projects/network/vars/dev.tfvars:7 in the
# same account. The module default stays "ai-solutions" for consistency with every other module;
# this example demonstrates what is actually deployed (plan section 9.17 tracks the documentation
# mismatch with the repo CLAUDE.md's "ai-solutions" as its own follow-up).
entity = "negd"

create_cluster   = true
create_karpenter = true
create_nodepools = true

# ---------------------------------------------------------------------------
# eks-cluster (terraform/modules/eks-cluster)
# ---------------------------------------------------------------------------

kubernetes_version = "1.36"

vpc_id     = "vpc-<replace-me>"
subnet_ids = ["subnet-<replace-me-a>", "subnet-<replace-me-b>", "subnet-<replace-me-c>"]

# Public+private is the only endpoint topology reachable in this account today (plan section 9.3):
# this same root installs two helm_release resources, and with no public endpoint there is nothing
# in the account that can reach the API server to install them — no bastion, no VPN, and the
# ssm/ssmmessages/ec2messages/eks-auth interface endpoints are all absent (spec section 6.3).
#
# 203.0.113.10/32 is RFC 5737 TEST-NET-3 — a syntactically valid but non-routable placeholder
# (the module's CIDR validation rejects a literal "<operator-ip>/32"). Replace with the real
# operator IP before any apply.
endpoint_public_access       = true
endpoint_private_access      = true
endpoint_public_access_cidrs = ["203.0.113.10/32"]

# Private-only topology (supported by the module, unreachable in this account today). Needs the
# three prerequisites in the RFPB-205 plan section 1.4 before it works: a dedicated interface-
# endpoint security group from projects/network, the ssm/ssmmessages/ec2messages/eks-auth endpoints,
# and a bastion or equivalent SSM path to the API server.
# endpoint_public_access       = false
# endpoint_private_access      = true
# endpoint_public_access_cidrs = []
# isolated_vpc                 = true

# The three subnet-id lists consumed by aws_ec2_tag (cross-state — these subnets belong to
# projects/network). Usually the same subnets as subnet_ids above.
karpenter_discovery_subnet_ids = ["subnet-<replace-me-a>", "subnet-<replace-me-b>", "subnet-<replace-me-c>"]
internal_elb_subnet_ids        = ["subnet-<replace-me-a>", "subnet-<replace-me-b>", "subnet-<replace-me-c>"]
public_elb_subnet_ids          = []

access_entries = {
  admin = {
    principal_arn     = "arn:aws:iam::<account-id>:role/<replace-me>"
    kubernetes_groups = ["cluster-admins"]
  }
}

# Addon versions pinned per spec section 2 (re-verified 2026-09-08). No module default: kube-proxy
# is bound to the Kubernetes minor version, so baking a version into the module would break it on
# any other minor. most_recent stays false on every entry (validated) so a terraform apply a year
# from now installs exactly what is pinned here, not whatever AWS currently publishes as latest.
#
# The two Pod Identity association role ARNs below belong to RFPB-206 (plan section 9.19), built
# from RFPB-204's modules/iam-role — this ticket creates neither role. Service accounts are fixed:
# aws-node (namespace kube-system) for vpc-cni, ebs-csi-controller-sa (namespace kube-system) for
# aws-ebs-csi-driver.
addons = {
  "vpc-cni" = {
    addon_version  = "v1.23.0-eksbuild.1"
    before_compute = true
    pod_identity_association = [{
      role_arn        = "arn:aws:iam::<account-id>:role/<replace-me-vpc-cni>"
      service_account = "aws-node"
    }]
  }
  "coredns" = {
    addon_version = "v1.14.3-eksbuild.16"
  }
  "kube-proxy" = {
    addon_version = "v1.36.0-eksbuild.17"
  }
  "eks-pod-identity-agent" = {
    addon_version = "v1.4.0-eksbuild.2"
  }
  "aws-ebs-csi-driver" = {
    addon_version = "v1.65.0-eksbuild.1"
    pod_identity_association = [{
      role_arn        = "arn:aws:iam::<account-id>:role/<replace-me-ebs-csi>"
      service_account = "ebs-csi-controller-sa"
    }]
  }
}

# desired_size = 2 (not 1) even though karpenter_replicas = 1 below: CoreDNS runs two replicas with
# host anti-affinity, and Karpenter cannot replace the only node it is running on. Promotion to
# uat/prod needs two tfvars changes: drop this override (back to the module default) and set
# karpenter_replicas = 2 (or drop that override too — 2 is the chart default).
system_node_group = {
  min_size     = 2
  desired_size = 2
  max_size     = 4
}

# RFPB-204 owns this ARN. Leaving it null is not merely less safe: RFPB-204's execution role denies
# iam:CreateRole without a boundary, so the apply fails after the cluster already exists.
permissions_boundary_arn = "arn:aws:iam::<account-id>:policy/<boundary-name>"

# uat/prod raise this; the compliance floor is undecided (plan section 9.18).
cloudwatch_log_group_retention_in_days = 30

# ---------------------------------------------------------------------------
# eks-karpenter (terraform/modules/eks-karpenter)
# ---------------------------------------------------------------------------

# D6: dev runs a single controller replica — the system node group above only budgets for one
# replica's worth of headroom in dev. uat/prod/dr drop this override (chart default is 2).
karpenter_replicas = 1

# ---------------------------------------------------------------------------
# eks-nodepools (terraform/modules/eks-nodepools)
# ---------------------------------------------------------------------------

# All five archetypes present. general/memory set enabled = true (redundant with the module's own
# default for non-GPU archetypes, written here for clarity). gpu-primary/gpu-fallback/gpu-embed omit
# enabled entirely: every gpu-* archetype now defaults to enabled = false at the module level
# (decided 2026-09-09, modules/eks-nodepools/locals.tf) — an explicit enabled = false here would be
# redundant. GPU quota is 0 vCPU in the target account (spec section 6.1), so a GPU pool that could
# not launch anything stays off by default.
nodepools = {
  general = {
    enabled   = true
    archetype = "gpu-huge" # INVALID on purpose — not one of the five archetypes. Must fail validation.
  }
  memory = {
    enabled   = true
    archetype = "memory"
  }
  "gpu-primary" = {
    archetype = "gpu-primary"
  }
  "gpu-fallback" = {
    archetype = "gpu-fallback"
  }
  "gpu-embed" = {
    archetype = "gpu-embed"
  }
}
