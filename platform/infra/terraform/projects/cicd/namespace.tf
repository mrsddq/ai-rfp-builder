# RFPB-89: platform-system is normally created by the platform project, but
# platform has not been bootstrapped for this account (env=dev) yet. Own it
# here provisionally -- gated by var.create_platform_system_namespace so the
# already-live env=dev1 workspace (where platform already owns this namespace)
# is untouched. Once platform is deployed to dev, terraform state rm this
# resource, import it into platform's state, and flip the variable to false.
resource "kubernetes_namespace" "platform_system" {
  count = var.create_platform_system_namespace ? 1 : 0

  metadata {
    name   = local.namespace
    labels = local.common_labels
  }
}
