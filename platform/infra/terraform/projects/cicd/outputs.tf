output "jenkins_namespace" {
  description = "Namespace where Jenkins is deployed"
  value       = helm_release.jenkins.namespace
}

output "jenkins_release_name" {
  description = "Helm release name for Jenkins"
  value       = helm_release.jenkins.name
}

output "jenkins_url" {
  description = "In-cluster Jenkins service URL"
  value       = "http://${helm_release.jenkins.name}.${local.namespace}.svc.cluster.local:8080"
}

output "jenkins_controller_role_arn" {
  description = "Jenkins controller AWS role ARN (foundation OIDC IRSA on env=dev1, base-infra JenkinsExecutionRole via Pod Identity on env=dev)"
  value       = var.use_foundation_irsa ? data.terraform_remote_state.foundation[0].outputs.jenkins_controller_role_arn : data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]
}

output "jenkins_agent_role_arn" {
  description = "Jenkins agent AWS role ARN (foundation OIDC IRSA on env=dev1, base-infra JenkinsExecutionRole via Pod Identity on env=dev)"
  value       = var.use_foundation_irsa ? data.terraform_remote_state.foundation[0].outputs.jenkins_agent_role_arn : data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]
}

output "jenkins_admin_secret_arn" {
  description = "ARN of the Secrets Manager secret containing Jenkins admin credentials"
  value       = aws_secretsmanager_secret.jenkins_admin.arn
  sensitive   = true
}

output "jenkins_admin_password" {
  description = "Generated Jenkins admin password"
  value       = random_password.jenkins_admin.result
  sensitive   = true
}
