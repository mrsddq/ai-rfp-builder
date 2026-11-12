# SecretStore for platform-system namespace
# Uses the external-secrets IRSA service account deployed by the platform project.
# Gated by var.use_external_secrets -- false where external-secrets is not deployed
# yet (RFPB-89, env=dev); k8s-secret-fallback.tf provides the admin secret instead.
resource "kubernetes_manifest" "jenkins_secret_store" {
  count = var.use_external_secrets ? 1 : 0

  manifest = {
    apiVersion = "external-secrets.io/v1"
    kind       = "SecretStore"
    metadata = {
      name      = "jenkins-secretstore"
      namespace = local.namespace
      labels    = local.common_labels
    }
    spec = {
      provider = {
        aws = {
          service = "SecretsManager"
          region  = var.aws_region
          auth = {
            jwt = {
              serviceAccountRef = {
                name = "external-secrets"
              }
            }
          }
        }
      }
    }
  }
}

# ExternalSecret for Jenkins admin credentials
resource "kubernetes_manifest" "jenkins_admin_secret" {
  count = var.use_external_secrets ? 1 : 0

  manifest = {
    apiVersion = "external-secrets.io/v1"
    kind       = "ExternalSecret"
    metadata = {
      name      = "jenkins-admin"
      namespace = local.namespace
      labels = merge(local.common_labels, {
        "app.kubernetes.io/name"      = "jenkins"
        "app.kubernetes.io/component" = "admin-credentials"
      })
    }
    spec = {
      secretStoreRef = {
        name = kubernetes_manifest.jenkins_secret_store[0].manifest.metadata.name
        kind = "SecretStore"
      }
      target = {
        name           = "jenkins-admin"
        creationPolicy = "Owner"
      }
      refreshInterval = "1h"
      dataFrom = [{
        extract = {
          key = aws_secretsmanager_secret.jenkins_admin.name
        }
      }]
    }
  }

  depends_on = [
    kubernetes_manifest.jenkins_secret_store,
    aws_secretsmanager_secret_version.jenkins_admin
  ]
}
