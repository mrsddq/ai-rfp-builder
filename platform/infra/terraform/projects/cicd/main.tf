# Jenkins CI/CD Deployment
resource "helm_release" "jenkins" {
  name             = "jenkins"
  namespace        = local.namespace
  create_namespace = false
  repository       = "https://charts.jenkins.io"
  chart            = "jenkins"
  version          = var.jenkins_chart_version

  values = [
    templatefile("${path.module}/helm_values/jenkins-values.yaml.tpl", {
      # env=dev1: two OIDC-IRSA roles from foundation. env=dev: one Pod-Identity
      # role from base-infra (JenkinsExecutionRole), reused for both -- see
      # pod-identity.tf for the associations that actually grant it to the
      # controller/agent service accounts under Pod Identity.
      controller_role_arn = var.use_foundation_irsa ? data.terraform_remote_state.foundation[0].outputs.jenkins_controller_role_arn : data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]
      agent_role_arn      = var.use_foundation_irsa ? data.terraform_remote_state.foundation[0].outputs.jenkins_agent_role_arn : data.terraform_remote_state.base_infra[0].outputs.iam_role_arns["jenkins-execution"]
      persistence_size    = var.jenkins_persistence_size

      chart_version = var.jenkins_chart_version

      controller_registry   = var.jenkins_images.controller.registry
      controller_repository = var.jenkins_images.controller.repository
      controller_tag        = var.jenkins_images.controller.tag

      sidecar_registry   = var.jenkins_images.sidecar.registry
      sidecar_repository = var.jenkins_images.sidecar.repository
      sidecar_tag        = var.jenkins_images.sidecar.tag

      jenkins_plugins = var.jenkins_plugins

      jcasc_kubernetes_cloud = local.jcasc_kubernetes_cloud
      jcasc_seed_jobs        = local.jcasc_seed_jobs
    })
  ]

  # Ensure the namespace and the admin secret (ExternalSecret-synced or the
  # plain-Secret fallback, whichever var.use_external_secrets selects) exist
  # before deploying Jenkins.
  depends_on = [
    kubernetes_namespace.platform_system,
    kubernetes_manifest.jenkins_admin_secret,
    kubernetes_secret.jenkins_admin,
    aws_eks_pod_identity_association.jenkins_controller,
    aws_eks_pod_identity_association.jenkins_agent,
  ]
}
