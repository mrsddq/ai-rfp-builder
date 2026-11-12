module "irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts"
  version = "6.8.0"

  name = coalesce(var.role_name, module.resource_naming.name)

  oidc_providers = var.oidc_providers

  policies = { for idx, arn in var.policy_arns : "policy-${idx}" => arn }

  permissions_boundary = var.role_permissions_boundary_arn

  tags = local.tags
}
