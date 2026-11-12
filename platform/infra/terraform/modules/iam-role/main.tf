# Wraps the official iam-role submodule. terraform/modules/iam is not reusable
# here: it wraps iam-role-for-service-accounts, which can only build OIDC trust.
#
# use_name_prefix = false is load-bearing. Upstream defaults it to TRUE, which
# makes AWS generate "<name>-<random>" instead of the name asked for; the S3
# backend's assume_role block names TerraformExecutionRole literally, and so will
# Jenkins' Pod Identity association. (scp-region-deny.json is NOT a reason: it
# references the boundary POLICY by name and names no role at all.)
module "role" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role"
  version = "6.8.0"

  create          = var.create
  name            = coalesce(var.role_name, module.resource_naming.name)
  use_name_prefix = false
  path            = var.path
  description     = var.description

  max_session_duration = var.max_session_duration
  permissions_boundary = var.permissions_boundary_arn

  trust_policy_permissions = local.trust_policy_permissions

  policies = { for idx, arn in var.managed_policy_arns : "policy-${idx}" => arn }

  create_inline_policy      = length(var.policy_statements) > 0
  inline_policy_permissions = length(var.policy_statements) > 0 ? var.policy_statements : null

  tags = local.tags
}
