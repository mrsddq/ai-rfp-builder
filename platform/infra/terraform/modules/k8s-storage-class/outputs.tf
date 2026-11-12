output "storage_class_names" {
  description = "List of created storage class names"
  value       = keys(kubernetes_storage_class_v1.this)
}
