# PVC for Jenkins infra pipeline workspace (Jenkinsfile.infra line 111).
# Created for dev env only; follow-up tickets will provision for uat/prod/dev1 when those pipeline targets are activated.
resource "kubernetes_persistent_volume_claim" "jenkins_infra_workspace_dev" {
  count = var.env == "dev" ? 1 : 0

  metadata {
    name      = "jenkins-infra-workspace-${var.env}"
    namespace = local.namespace
    labels = {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
    }
  }

  # PVC uses gp3 StorageClass with VolumeBindingMode=WaitForFirstConsumer; do not wait for Bound status or Terraform will hang on context-deadline timeout.
  wait_until_bound = false

  spec {
    access_modes       = ["ReadWriteOnce"]
    storage_class_name = "gp3"
    resources {
      requests = {
        # No TF_PLUGIN_CACHE_DIR is configured (Makefile tf-init), so each
        # terraform/projects/* target re-downloads its own provider copies
        # into that project's own .terraform dir. Measured locally: the aws
        # provider alone is ~900Mi per project, ~1Gi with kubernetes/helm/
        # random included. A single Jenkinsfile.infra build can plan/apply up
        # to all 8 APPLY_ORDER projects in one workspace before cleanWs(), so
        # 10Gi leaves too little headroom. 20Gi covers the ~8Gi worst case
        # with margin for the git checkout and per-project tfplan/tfstate.json
        # artifacts.
        storage = "20Gi"
      }
    }
  }
}
