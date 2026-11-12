resource "helm_release" "this" {
  for_each = var.releases

  name             = each.key
  chart            = each.value.chart
  repository       = each.value.repository
  version          = each.value.version
  namespace        = each.value.namespace
  create_namespace = each.value.create_namespace
  wait             = each.value.wait
  timeout          = each.value.timeout
  values           = each.value.values

  dynamic "set" {
    for_each = each.value.set
    content {
      name  = set.key
      value = set.value
    }
  }
}
