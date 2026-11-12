module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "eks-cluster"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  name = coalesce(var.name_override, module.resource_naming.name)

  tags = merge(
    module.resource_naming.tags,
    var.additional_tags,
    { owner = var.owner }
  )

  # Karpenter, the load-balancer controller and the node pools all key off this one value.
  # It is applied to the private subnets (tags.tf, aws_ec2_tag — cross-state) and to the NODE
  # security group (main.tf, upstream node_security_group_tags — same state). Never the cluster SG.
  discovery_tag_value = coalesce(var.discovery_tag_value, local.name)

  # The node SG is created by module.eks in THIS state, so it must be tagged through upstream's
  # own node_security_group_tags input. An aws_ec2_tag on it would fight module.eks's own tags
  # argument and produce a perpetual diff inside base-infra. Subnets are the opposite case: they
  # belong to projects/network's state, so aws_ec2_tag is correct there. See README.
  node_security_group_tags = merge(
    var.node_security_group_tags,
    var.tag_node_security_group_for_discovery ? { "karpenter.sh/discovery" = local.discovery_tag_value } : {},
  )

  # One boundary variable, threaded to every role-creating input. Both role-specific variables
  # fall back to it, so a caller sets one value and cannot leave a role unbounded by accident.
  # try(coalesce(...), null) not coalesce(...): coalesce with every argument null is a HARD ERROR,
  # not null, so a caller who deliberately wants no boundary would get an unexplained failure.
  cluster_iam_role_permissions_boundary     = try(coalesce(var.cluster_iam_role_permissions_boundary, var.permissions_boundary_arn), null)
  system_node_iam_role_permissions_boundary = try(coalesce(var.system_node_iam_role_permissions_boundary, var.permissions_boundary_arn), null)

  # IAM role names are built explicitly and name prefixes are disabled below. AWS caps an IAM
  # role name_prefix at 38 characters because Terraform appends a 26-character suffix to stay
  # under the 64-character role-name limit. "mum-k8s-rfp-builder-dev-system-node-role" is 40
  # characters, so name_prefix would fail at apply. Same workaround as the reference
  # implementation's node_iam_role_use_name_prefix = false.
  cluster_iam_role_name     = "${local.name}-cluster-role"
  system_node_iam_role_name = "${local.name}-system-node-role"
}
