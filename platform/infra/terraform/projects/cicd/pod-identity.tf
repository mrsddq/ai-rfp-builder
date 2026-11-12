# RFPB-89: grants base-infra's JenkinsExecutionRole to the Jenkins controller
# and agent service accounts via EKS Pod Identity -- env=dev only
# (var.use_foundation_irsa = false there). env=dev1 keeps OIDC IRSA via the
# eks.amazonaws.com/role-arn annotation in jenkins-values.yaml.tpl, which needs
# no association resource.
#
# JenkinsExecutionRole's trust condition (base-infra/locals.tf
# jenkins_pod_identity_source_arns) is scoped to the cluster, not to a
# particular namespace/service-account pair, so one role backing both
# associations is intentional, not a shortcut.
resource "aws_eks_pod_identity_association" "jenkins_controller" {
  count = var.use_foundation_irsa ? 0 : 1

  cluster_name    = var.cluster_name
  namespace       = local.namespace
  service_account = "jenkins"
  role_arn        = data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]

  tags = local.common_tags
}

resource "aws_eks_pod_identity_association" "jenkins_agent" {
  count = var.use_foundation_irsa ? 0 : 1

  cluster_name    = var.cluster_name
  namespace       = local.namespace
  service_account = "jenkins-agent"
  role_arn        = data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]

  tags = local.common_tags
}
