provider "aws" {
  region = var.region

  default_tags {
    tags = local.tags
  }
}

provider "kubernetes" {
  host                   = local.cluster_endpoint
  cluster_ca_certificate = base64decode(local.cluster_ca)

  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args = concat(
      ["eks", "get-token", "--cluster-name", var.cluster_access.cluster_name],
      var.cluster_access.role_arn != null ? ["--role-arn", var.cluster_access.role_arn] : [],
      var.cluster_access.profile != null ? ["--profile", var.cluster_access.profile] : [],
    )
  }
}
