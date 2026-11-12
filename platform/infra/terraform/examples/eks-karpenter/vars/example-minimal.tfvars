# ALL-OFF variant of vars/example.tfvars — every create_* flag false, nodepools = {}.
#
# Purpose: prove the all-disabled path is valid, so adding this example to a new context (or
# copying it as a starting point for a real project) is inert until flags are switched on
# deliberately — mirrors terraform/projects/network/vars/example-minimal.tfvars.
#
# kubernetes_version, vpc_id and subnet_ids are still required: modules/eks-cluster declares them
# without defaults and validates them unconditionally (terraform console reaches child-module
# validation blocks regardless of create_cluster — see plan section 1.2.1). With create_cluster =
# false they describe intent only and create nothing.
#
# cluster_access.cluster_name is required here for a different reason: with create_cluster = false,
# locals.tf falls back to var.cluster_access.cluster_name, and modules/eks-karpenter and
# modules/eks-nodepools both validate cluster_name as non-empty even when their own create switch is
# false. Leaving cluster_access unset would fail that validation on a call chain, not on this file.

env    = "dev"
region = "ap-south-1"
owner  = "platform-team"

create_cluster   = false
create_karpenter = false
create_nodepools = false

cluster_access = {
  cluster_name = "example-minimal-placeholder"
}

kubernetes_version = "1.36"
vpc_id             = "vpc-00000000000000000"
subnet_ids         = ["subnet-00000000000000001", "subnet-00000000000000002"]

nodepools = {}
