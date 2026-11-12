output "general_nodepool_name" {
  description = "General Karpenter NodePool name"
  value       = kubernetes_manifest.general_nodepool.manifest.metadata.name
}

output "gpu_nodepool_name" {
  description = "GPU Karpenter NodePool name"
  value       = kubernetes_manifest.gpu_nodepool.manifest.metadata.name
}
