locals {
  name = "rfpb-nodepools-${var.env}"

  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
      owner     = var.owner
    },
    var.additional_tags,
    { Name = local.name }
  )

  cluster_endpoint = coalesce(var.cluster_access.endpoint, try(data.aws_eks_cluster.cluster[0].endpoint, ""))
  cluster_ca       = coalesce(var.cluster_access.ca_cert, try(data.aws_eks_cluster.cluster[0].certificate_authority[0].data, ""))

  # Tags stamped onto Karpenter-launched instances.
  karpenter_instance_tags = {
    entity    = var.entity
    project   = var.project
    env       = var.env
    managedBy = "karpenter"
  }
}
