data "aws_caller_identity" "current" {}

# Resolve endpoint/CA via DescribeCluster only when not supplied directly.
data "aws_eks_cluster" "cluster" {
  count = var.cluster_access.endpoint == null ? 1 : 0
  name  = var.cluster_access.cluster_name
}
