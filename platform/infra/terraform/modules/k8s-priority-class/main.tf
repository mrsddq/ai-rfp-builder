resource "kubernetes_priority_class_v1" "this" {
  for_each = var.priority_classes

  metadata {
    name        = each.key
    labels      = each.value.labels
    annotations = each.value.annotations
  }

  value             = each.value.value
  global_default    = each.value.global_default
  preemption_policy = each.value.preemption_policy
  description       = each.value.description
}
