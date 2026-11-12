output "release_names" {
  description = "List of deployed Helm release names"
  value       = keys(helm_release.this)
}

output "release_statuses" {
  description = "Map of release name to deployment status"
  value       = { for k, v in helm_release.this : k => v.status }
}
