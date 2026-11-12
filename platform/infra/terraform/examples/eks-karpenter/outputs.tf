# ---------------------------------------------------------------------------
# eks-cluster (module.eks_cluster)
# ---------------------------------------------------------------------------

output "cluster_name" {
  description = "Name of the EKS cluster."
  value       = module.eks_cluster.cluster_name
}

output "cluster_endpoint" {
  description = "API server endpoint."
  value       = module.eks_cluster.cluster_endpoint
}

output "cluster_certificate_authority_data" {
  description = "Base64-encoded certificate authority data for the cluster."
  value       = module.eks_cluster.cluster_certificate_authority_data
}

output "cluster_security_group_id" {
  description = "ID of the cluster (control-plane) security group. Never tag this for Karpenter discovery."
  value       = module.eks_cluster.cluster_security_group_id
}

output "node_security_group_id" {
  description = "ID of the node security group — the discovery-tagged group Karpenter's EC2NodeClass selects on."
  value       = module.eks_cluster.node_security_group_id
}

output "discovery_tag_value" {
  description = "Value written for karpenter.sh/discovery. Fed to modules/eks-nodepools as a plain string (N1)."
  value       = module.eks_cluster.discovery_tag_value
}

output "oidc_provider_arn" {
  description = "ARN of the cluster's IAM OIDC provider (IRSA only — Karpenter/EBS-CSI/VPC-CNI use Pod Identity)."
  value       = module.eks_cluster.oidc_provider_arn
}

output "kms_key_arn" {
  description = "ARN of the KMS key used for envelope encryption, or null when create_kms_key = false."
  value       = module.eks_cluster.kms_key_arn
}

# ---------------------------------------------------------------------------
# eks-karpenter (module.eks_karpenter)
# ---------------------------------------------------------------------------

output "karpenter_node_iam_role_name" {
  description = "Name of the Karpenter node IAM role. This is what modules/eks-nodepools consumes as node_iam_role_name (N1)."
  value       = module.eks_karpenter.node_iam_role_name
}

output "karpenter_node_iam_role_arn" {
  description = "ARN of the Karpenter node IAM role."
  value       = module.eks_karpenter.node_iam_role_arn
}

output "karpenter_controller_iam_role_arn" {
  description = "ARN of the Karpenter controller IAM role."
  value       = module.eks_karpenter.controller_iam_role_arn
}

output "karpenter_queue_name" {
  description = "Name of the SQS spot-interruption queue."
  value       = module.eks_karpenter.queue_name
}

output "karpenter_namespace" {
  description = "Namespace the Karpenter controller is installed into."
  value       = module.eks_karpenter.namespace
}

output "karpenter_chart_version" {
  description = "Karpenter Helm chart version installed."
  value       = module.eks_karpenter.chart_version
}

# ---------------------------------------------------------------------------
# eks-nodepools (module.eks_nodepools)
# ---------------------------------------------------------------------------

output "nodepool_names" {
  description = "Sorted names of the rendered NodePools."
  value       = module.eks_nodepools.nodepool_names
}

output "node_class_names" {
  description = "Sorted names of the rendered EC2NodeClasses."
  value       = module.eks_nodepools.node_class_names
}

output "archetypes_available" {
  description = "Sorted archetype names defined in the module, so a caller can discover them without reading the source."
  value       = module.eks_nodepools.archetypes_available
}

output "rendered_values" {
  description = "Exactly the values map handed to the karpenter-nodepools helm_release. Exists so verification can assert on the module's own archetype logic rather than on a hand-written chart fixture."
  value       = module.eks_nodepools.rendered_values
}
