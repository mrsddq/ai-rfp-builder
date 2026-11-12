# RFPB-89: plain Kubernetes Secret standing in for the ExternalSecret in
# externalsecrets.tf. Gated by !var.use_external_secrets -- external-secrets
# is not deployed for this account yet (env=dev), so there is no SecretStore
# to sync through. Same secret name/keys the jenkins-values.yaml.tpl chart
# values expect (admin.existingSecret = "jenkins-admin"), so swapping this out
# for the ExternalSecret later is a value flip, not a chart-values change.
resource "kubernetes_secret" "jenkins_admin" {
  count = var.use_external_secrets ? 0 : 1

  metadata {
    name      = "jenkins-admin"
    namespace = local.namespace
    labels = merge(local.common_labels, {
      "app.kubernetes.io/name"      = "jenkins"
      "app.kubernetes.io/component" = "admin-credentials"
    })
  }

  data = {
    jenkins-admin-user     = "admin"
    jenkins-admin-password = random_password.jenkins_admin.result
  }
}
