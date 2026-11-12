output "nodepool_names" {
  description = "Sorted names of the rendered NodePools."
  value       = sort(keys(local.node_pools))
}

output "node_class_names" {
  description = "Sorted names of the rendered EC2NodeClasses."
  value       = sort(keys(local.node_classes))
}

output "release_name" {
  description = "Helm release name."
  value       = var.release_name
}

output "namespace" {
  description = "Namespace the release's Kubernetes objects are recorded against."
  value       = var.namespace
}

output "chart_path" {
  description = "Resolved local path to the karpenter-nodepools chart."
  value       = local.chart_path
}

output "archetypes_available" {
  description = "Sorted archetype names defined in local.archetype_defaults, so a caller can discover them without reading the source."
  value       = sort(keys(local.archetype_defaults))
}

output "rendered_values" {
  description = "Exactly the values map handed to the helm_release. Exists so verification can assert on the module's own archetype logic rather than on a hand-written chart fixture."
  value       = { nodeClasses = local.node_classes, nodePools = local.node_pools }
}
