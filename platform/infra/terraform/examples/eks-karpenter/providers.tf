provider "aws" {
  region = var.region

  default_tags {
    tags = local.tags
  }
}

# exec-based auth, same shape as terraform/adhoc/nodepools/providers.tf: no static kubeconfig, no
# long-lived token in state. local.cluster_name/local.cluster_endpoint/local.cluster_ca resolve to
# either the cluster this root creates or var.cluster_access, depending on create_cluster.
provider "helm" {
  kubernetes {
    host                   = local.cluster_endpoint
    cluster_ca_certificate = base64decode(local.cluster_ca)

    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = concat(
        ["eks", "get-token", "--cluster-name", local.cluster_name],
        var.cluster_access.role_arn != null ? ["--role-arn", var.cluster_access.role_arn] : [],
        var.cluster_access.profile != null ? ["--profile", var.cluster_access.profile] : [],
      )
    }
  }
}
