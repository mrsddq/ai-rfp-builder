output "cluster_role_names" {
  description = "List of created cluster role names"
  value       = keys(kubernetes_cluster_role.this)
}

output "cluster_role_binding_names" {
  description = "List of created cluster role binding names"
  value       = keys(kubernetes_cluster_role_binding.this)
}

output "role_names" {
  description = "Map keys of created namespace-scoped roles"
  value       = keys(kubernetes_role.this)
}

output "role_binding_names" {
  description = "Map keys of created namespace-scoped role bindings"
  value       = keys(kubernetes_role_binding.this)
}
