module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.25.0"

  create = var.create_cluster

  name               = local.name
  kubernetes_version = var.kubernetes_version

  vpc_id                   = var.vpc_id
  subnet_ids               = var.subnet_ids
  control_plane_subnet_ids = length(var.control_plane_subnet_ids) > 0 ? var.control_plane_subnet_ids : null

  endpoint_public_access       = var.endpoint_public_access
  endpoint_private_access      = var.endpoint_private_access
  endpoint_public_access_cidrs = var.endpoint_public_access_cidrs

  authentication_mode                      = var.authentication_mode
  enable_cluster_creator_admin_permissions = var.enable_cluster_creator_admin_permissions
  access_entries                           = var.access_entries

  enabled_log_types                      = var.enabled_log_types
  cloudwatch_log_group_retention_in_days = var.cloudwatch_log_group_retention_in_days

  create_kms_key                  = var.create_kms_key
  kms_key_deletion_window_in_days = var.kms_key_deletion_window_in_days
  kms_key_administrators          = var.kms_key_administrators
  encryption_config = {
    resources = var.encryption_config_resources
  }

  addons = var.addons

  iam_role_name                 = local.cluster_iam_role_name
  iam_role_use_name_prefix      = false
  iam_role_permissions_boundary = local.cluster_iam_role_permissions_boundary

  create_security_group           = var.create_security_group
  security_group_additional_rules = var.security_group_additional_rules

  create_node_security_group           = var.create_node_security_group
  node_security_group_additional_rules = var.node_security_group_additional_rules

  # Upstream's own mechanism for tagging a same-state security group (see locals.tf and README —
  # an aws_ec2_tag here would fight this argument and produce a perpetual diff).
  node_security_group_tags = local.node_security_group_tags

  # A single "system" managed node group — Karpenter's bootstrap floor. Sized from
  # var.system_node_group, gated on var.create_system_node_group.
  eks_managed_node_groups = var.create_system_node_group ? {
    system = {
      # Explicit, not left to the submodule's default: an unset optional(bool) resolves to null,
      # which makes the submodule's count unknown at plan time.
      create         = true
      instance_types = var.system_node_group.instance_types
      capacity_type  = var.system_node_group.capacity_type
      ami_type       = var.system_node_group.ami_type

      min_size     = var.system_node_group.min_size
      max_size     = var.system_node_group.max_size
      desired_size = var.system_node_group.desired_size

      subnet_ids            = coalesce(var.system_node_group.subnet_ids, var.subnet_ids)
      labels                = var.system_node_group.labels
      taints                = var.system_node_group.taints
      block_device_mappings = var.system_node_group.block_device_mappings

      iam_role_name                 = local.system_node_iam_role_name
      iam_role_use_name_prefix      = false
      iam_role_permissions_boundary = local.system_node_iam_role_permissions_boundary
      iam_role_additional_policies  = var.system_node_group.iam_role_additional_policies

      use_latest_ami_release_version = var.system_node_group.use_latest_ami_release_version
      ami_release_version            = var.system_node_group.ami_release_version
    }
  } : {}

  tags = local.tags
}

# Closes the mechanism half of the interface-endpoint security-group prerequisite (spec §6.2):
# for every VPC interface-endpoint SG id the caller hands in, allow TCP 443 from the node security
# group this module creates, never a CIDR. Default [] is zero behavioural change — toset([])
# produces an empty for_each, so no caller sees a new resource unless they set this input.
resource "aws_vpc_security_group_ingress_rule" "vpc_endpoint_from_nodes" {
  for_each = toset(var.vpc_endpoint_security_group_ids)

  security_group_id            = each.value
  referenced_security_group_id = module.eks.node_security_group_id
  ip_protocol                  = "tcp"
  from_port                    = 443
  to_port                      = 443
  description                  = "Node SG to VPC interface endpoint 443 (vpc_endpoint_security_group_ids)"

  tags = local.tags
}
