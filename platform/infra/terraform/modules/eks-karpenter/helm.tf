resource "helm_release" "karpenter" {
  count = var.create && var.install_chart ? 1 : 0

  name       = "karpenter"
  repository = var.chart_repository
  chart      = var.chart_name
  version    = var.chart_version
  namespace  = var.namespace

  create_namespace = false # kube-system always exists
  wait             = var.helm_wait
  timeout          = var.helm_timeout
  atomic           = var.helm_atomic

  values = concat([yamlencode(local.karpenter_values)], var.extra_values)

  depends_on = [module.karpenter]
}
