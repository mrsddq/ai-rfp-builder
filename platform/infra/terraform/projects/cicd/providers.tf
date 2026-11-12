provider "aws" {
  region = var.aws_region

  # assume_role is dynamic so one file serves both bootstrap phases: null means
  # "use the caller's own credentials" (phase 1, where the role does not exist
  # yet), and an ARN means "run as the scoped execution role" (phase 2).
  dynamic "assume_role" {
    for_each = var.assume_role_arn == null ? [] : [var.assume_role_arn]
    content {
      role_arn     = assume_role.value
      session_name = var.assume_role_session_name
    }
  }

  # default_tags is what satisfies the DenyCreateWithoutEntityTag /
  # DenyCreateWithoutProjectTag SCP statements recorded in
  # scripts/security/iam-access/scp-region-deny.json: the tags reach AWS as
  # aws:RequestTag/* on create calls, not as a later TagResource.
  # default_tags {
  #   tags = local.common_tags
  # }
}

provider "kubernetes" {
  host                   = local.cluster_endpoint
  cluster_ca_certificate = base64decode(local.cluster_ca)
  exec {
    api_version = "client.authentication.k8s.io/v1beta1"
    command     = "aws"
    args = concat(
      ["eks", "get-token", "--cluster-name", local.cluster_name, "--region", var.aws_region],
      var.kubectl_role_arn != null ? ["--role-arn", var.kubectl_role_arn] : [],
      var.kubectl_profile != null ? ["--profile", var.kubectl_profile] : [],
    )
  }
}

provider "helm" {
  kubernetes {
    host                   = local.cluster_endpoint
    cluster_ca_certificate = base64decode(local.cluster_ca)
    exec {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args = concat(
        ["eks", "get-token", "--cluster-name", local.cluster_name, "--region", var.aws_region],
        var.kubectl_role_arn != null ? ["--role-arn", var.kubectl_role_arn] : [],
        var.kubectl_profile != null ? ["--profile", var.kubectl_profile] : [],
      )
    }
  }
}

provider "random" {}
