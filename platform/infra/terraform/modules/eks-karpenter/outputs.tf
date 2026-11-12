# Upstream output names verified against modules/karpenter/outputs.tf at v21.25.0: node_iam_role_name,
# node_iam_role_arn, instance_profile_name, instance_profile_arn, iam_role_name, iam_role_arn,
# queue_name, queue_arn, queue_url, namespace, service_account.

output "node_iam_role_name" {
  description = "Name of the node IAM role. This is the value terraform/modules/eks-nodepools needs — passing it as a string keeps the two modules decoupled (N1)."
  value       = module.karpenter.node_iam_role_name
}

output "node_iam_role_arn" {
  description = "ARN of the node IAM role."
  value       = module.karpenter.node_iam_role_arn
}

output "instance_profile_name" {
  description = "Name of the node instance profile. Null under this module's defaults (create_instance_profile = false) — Karpenter manages its own profile when EC2NodeClass.spec.role is set. Nothing in this ticket consumes it."
  value       = module.karpenter.instance_profile_name
}

output "instance_profile_arn" {
  description = "ARN of the node instance profile. Null under this module's defaults, for the same reason as instance_profile_name."
  value       = module.karpenter.instance_profile_arn
}

output "controller_iam_role_name" {
  description = "Name of the controller IAM role."
  value       = module.karpenter.iam_role_name
}

output "controller_iam_role_arn" {
  description = "ARN of the controller IAM role."
  value       = module.karpenter.iam_role_arn
}

output "queue_name" {
  description = "Name of the SQS spot-interruption queue. Exported under this name deliberately — a consumer wanting a friendlier project-level name renames it on its own side rather than this module carrying two names for one value."
  value       = module.karpenter.queue_name
}

output "queue_arn" {
  description = "ARN of the SQS spot-interruption queue."
  value       = module.karpenter.queue_arn
}

output "namespace" {
  description = "Namespace the controller is installed into."
  value       = module.karpenter.namespace
}

output "service_account" {
  description = "Name of the controller's Kubernetes ServiceAccount."
  value       = module.karpenter.service_account
}

output "chart_version" {
  description = "Karpenter Helm chart version installed."
  value       = var.chart_version
}
