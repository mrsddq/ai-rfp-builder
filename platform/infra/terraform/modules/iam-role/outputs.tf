output "iam_role_arn" {
  description = "ARN of the role. Null when create is false."
  value       = module.role.arn
}

output "iam_role_name" {
  description = "Name of the role. Null when create is false."
  value       = module.role.name
}

output "iam_role_unique_id" {
  description = "Stable unique id of the role, for use in policy conditions that must survive a rename."
  value       = module.role.unique_id
}

# Not part of modules/iam's convention. Added because the trust policy is
# assembled in locals.tf and handed to the upstream submodule, which renders it
# internally -- so without this there is no way to assert on it short of an apply.
# Exposes the locals, not a rendered document: terraform console evaluates it with
# no credentials and no provider call. Phase 5's MFA check reads it.
output "trust_policy_permissions" {
  description = "The assembled trust statements passed to the upstream submodule, for offline assertions in verification steps."
  value       = local.trust_policy_permissions
}

# Same reason as the output above: the inline policy is handed to the upstream
# submodule, which renders it internally, so without this there is no way to
# assert on it short of an apply. Phase 5's break-glass checks read it.
output "policy_statements" {
  description = "The inline policy statements passed to the upstream submodule, for offline assertions in verification steps."
  value       = var.policy_statements
}
