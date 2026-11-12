resource "kubernetes_cluster_role" "this" {
  for_each = var.cluster_roles

  metadata {
    name        = each.key
    labels      = each.value.labels
    annotations = each.value.annotations
  }

  dynamic "rule" {
    for_each = each.value.rules
    content {
      api_groups = rule.value.api_groups
      resources  = rule.value.resources
      verbs      = rule.value.verbs
    }
  }
}

resource "kubernetes_cluster_role_binding" "this" {
  for_each = var.cluster_role_bindings

  metadata {
    name        = each.key
    labels      = each.value.labels
    annotations = each.value.annotations
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "ClusterRole"
    name      = each.value.role_ref
  }

  dynamic "subject" {
    for_each = each.value.subjects
    content {
      kind      = subject.value.kind
      name      = subject.value.name
      api_group = subject.value.api_group
    }
  }
}

resource "kubernetes_role" "this" {
  for_each = var.roles

  metadata {
    name        = var.role_name != "" ? var.role_name : each.key
    namespace   = each.value.namespace
    labels      = each.value.labels
    annotations = each.value.annotations
  }

  dynamic "rule" {
    for_each = each.value.rules
    content {
      api_groups = rule.value.api_groups
      resources  = rule.value.resources
      verbs      = rule.value.verbs
    }
  }
}

resource "kubernetes_role_binding" "this" {
  for_each = var.role_bindings

  metadata {
    name        = var.role_binding_name != "" ? var.role_binding_name : each.key
    namespace   = each.value.namespace
    labels      = each.value.labels
    annotations = each.value.annotations
  }

  role_ref {
    api_group = "rbac.authorization.k8s.io"
    kind      = "Role"
    name      = each.value.role_ref
  }

  dynamic "subject" {
    for_each = each.value.subjects
    content {
      kind      = subject.value.kind
      name      = subject.value.name
      api_group = subject.value.api_group
    }
  }
}
