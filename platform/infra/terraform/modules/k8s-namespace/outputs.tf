output "namespace_names" {
  description = "List of created namespace names"
  value       = keys(kubernetes_namespace.this)
}
