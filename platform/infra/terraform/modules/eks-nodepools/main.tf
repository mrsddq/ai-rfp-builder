# No version or repository: a local chart directory takes neither. The chart's own
# Chart.yaml: version is the pin. No aws provider, no provider block of any kind — that absence is
# the point (N1).
resource "helm_release" "nodepools" {
  count = var.create && length(local.effective) > 0 ? 1 : 0

  name      = var.release_name
  chart     = local.chart_path
  namespace = var.namespace

  create_namespace = false
  wait             = var.helm_wait
  timeout          = var.helm_timeout
  atomic           = var.helm_atomic

  values = [yamlencode({
    nodeClasses  = local.node_classes
    nodePools    = local.node_pools
    commonLabels = merge({ "rfpb.meity.gov.in/cluster" = var.cluster_name }, var.common_labels)
    commonTags   = var.instance_tags
  })]
}
