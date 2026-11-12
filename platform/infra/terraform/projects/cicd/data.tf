data "aws_caller_identity" "current" {}
data "aws_region" "current" {}

# EKS cluster authentication
data "aws_eks_cluster" "this" {
  name = var.cluster_name
}

data "aws_eks_cluster_auth" "this" {
  name = var.cluster_name
}

# Foundation remote state (for IRSA role ARNs). Only read where
# var.use_foundation_irsa is true (env=dev1 today): foundation's state lives in
# a different account (000000000000), unreachable from env=dev's credentials,
# and env=dev does not need it -- base-infra's JenkinsExecutionRole covers the
# same need there via EKS Pod Identity instead of OIDC IRSA. Bucket/region/
# prefix stay parameterized for phase 3 cross-account access.
data "terraform_remote_state" "foundation" {
  count = var.use_foundation_irsa ? 1 : 0

  backend = "s3"
  config = merge(
    {
      bucket               = var.foundation_state_bucket
      key                  = "terraform.tfstate"
      region               = var.foundation_state_region
      workspace_key_prefix = var.foundation_state_key_prefix
      use_lockfile         = true
    },
    var.foundation_assume_role_arn == null ? {} : {
      assume_role = {
        role_arn     = var.foundation_assume_role_arn
        session_name = "terraform-cicd-foundation"
      }
    }
  )
  workspace = var.env
}

# base-infra remote state (for JenkinsExecutionRole's ARN). Only read where
# var.use_foundation_irsa is false (env=dev today). Same account and bucket as
# this project's own state -- unlike foundation, no cross-account assume_role
# is needed.
data "terraform_remote_state" "base_infra" {
  count = var.use_foundation_irsa ? 0 : 1

  backend = "s3"
  config = {
    bucket               = var.base_infra_state_bucket
    key                  = "terraform.tfstate"
    region               = var.base_infra_state_region
    workspace_key_prefix = var.base_infra_state_key_prefix
    use_lockfile         = true
    encrypt              = true
  }
  workspace = var.env
}
