locals {
  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
    },
    var.additional_tags,
    {
      owner = var.owner
    }
  )

  # Lets this root run against either a cluster it creates itself or one it does not — swap
  # create_cluster to false and fill cluster_access to point eks_karpenter/eks_nodepools at an
  # existing cluster with no other file changing. See README's "point this at an existing cluster".
  cluster_name     = var.create_cluster ? module.eks_cluster.cluster_name : var.cluster_access.cluster_name
  cluster_endpoint = coalesce(var.cluster_access.endpoint, try(module.eks_cluster.cluster_endpoint, ""))
  cluster_ca       = coalesce(var.cluster_access.ca_cert, try(module.eks_cluster.cluster_certificate_authority_data, ""))
}
