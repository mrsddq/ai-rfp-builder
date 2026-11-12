output "iam_role_arn" {
  description = "ARN of the IRSA role"
  value       = module.irsa.arn
}

output "iam_role_name" {
  description = "Name of the IRSA role"
  value       = module.irsa.name
}
