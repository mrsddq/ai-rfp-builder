output "priority_class_names" {
  description = "List of created priority class names"
  value       = keys(kubernetes_priority_class_v1.this)
}
