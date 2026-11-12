resource "kubernetes_storage_class_v1" "this" {
  for_each = var.storage_classes

  metadata {
    name   = each.key
    labels = each.value.labels
    annotations = merge(
      each.value.annotations,
      {
        "storageclass.kubernetes.io/is-default-class" = each.value.is_default ? "true" : "false"
      }
    )
  }

  storage_provisioner    = each.value.provisioner
  reclaim_policy         = each.value.reclaim_policy
  allow_volume_expansion = each.value.allow_volume_expansion
  volume_binding_mode    = each.value.volume_binding_mode
  parameters             = each.value.parameters
  mount_options          = each.value.mount_options
}
