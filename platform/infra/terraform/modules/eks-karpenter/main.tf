# Input names verified against
# https://raw.githubusercontent.com/terraform-aws-modules/terraform-aws-eks/v21.25.0/modules/karpenter/variables.tf
# enable_v1_permissions, enable_irsa and irsa_oidc_provider_arn do not exist at this version and
# must not be passed.
module "karpenter" {
  source  = "terraform-aws-modules/eks/aws//modules/karpenter"
  version = "21.25.0"

  create       = var.create
  cluster_name = var.cluster_name

  # Controller identity: EKS Pod Identity, not IRSA (spec 4.7). The upstream module has no
  # enable_irsa / irsa_oidc_provider_arn inputs at 21.x — Pod Identity is the only path.
  create_pod_identity_association = var.create_pod_identity_association
  namespace                       = var.namespace
  service_account                 = var.service_account

  create_iam_role          = var.create_iam_role
  iam_role_name            = local.controller_iam_role_name
  iam_role_use_name_prefix = false
  # Controller role boundary. Note the _arn suffix: upstream names the two boundary inputs
  # asymmetrically and only this one carries it.
  iam_role_permissions_boundary_arn = local.controller_iam_role_permissions_boundary
  iam_policy_name                   = coalesce(var.iam_policy_name, local.controller_iam_role_name)
  iam_policy_use_name_prefix        = false

  # The generated controller policy is larger than the 6,144-character managed-policy limit,
  # so it is attached inline on the role (limit 10,240).
  enable_inline_policy = var.enable_inline_policy

  create_node_iam_role          = var.create_node_iam_role
  node_iam_role_name            = local.node_iam_role_name
  node_iam_role_use_name_prefix = false # AWS caps an IAM name_prefix at 38 characters.
  # Node role boundary. No _arn suffix on this one, unlike the controller's above.
  node_iam_role_permissions_boundary = local.node_iam_role_permissions_boundary
  node_iam_role_additional_policies  = var.node_iam_role_additional_policies
  node_iam_role_attach_cni_policy    = var.node_iam_role_attach_cni_policy

  create_instance_profile = var.create_instance_profile
  create_access_entry     = var.create_access_entry

  enable_spot_termination = var.enable_spot_termination
  queue_name              = var.queue_name

  tags = local.tags
}
