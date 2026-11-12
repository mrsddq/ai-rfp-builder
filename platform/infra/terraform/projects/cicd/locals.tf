locals {
  cluster_name     = var.cluster_name
  cluster_endpoint = data.aws_eks_cluster.this.endpoint
  cluster_ca       = data.aws_eks_cluster.this.certificate_authority[0].data

  namespace = "platform-system"

  common_tags = merge(
    {
      entity      = var.entity
      project     = var.project
      environment = var.env
      owner       = var.owner
      managedBy   = "terraform"
    },
    var.tags
  )

  common_labels = merge(
    {
      "app.kubernetes.io/managed-by" = "terraform"
      "app.kubernetes.io/part-of"    = "jenkins-infra"
    },
    {
      entity      = var.entity
      project     = var.project
      environment = var.env
      owner       = var.owner
    }
  )
}
