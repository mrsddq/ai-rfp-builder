# service = "eks-cluster" (not "iam_role") so the tag set matches the cluster this module serves —
# both keys exist in svc_prefix.json, but "iam_role" would produce a discarded mum-rl-… name that
# reads as copy-paste. Only the tags output is used; module.resource_naming.name is deliberately
# unused because every IAM name below is derived from var.cluster_name, which keeps this module
# standalone (N2) rather than tied to the naming factory's own name.
module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "eks-cluster"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  tags = merge(module.resource_naming.tags, var.additional_tags, { owner = var.owner })

  # Derived from the cluster name, never from a module reference — this is what keeps the module
  # standalone. 38-character name_prefix cap applies here too, so prefixes are disabled below.
  controller_iam_role_name = coalesce(var.iam_role_name, "${var.cluster_name}-karpenter-controller")
  node_iam_role_name       = coalesce(var.node_iam_role_name, "${var.cluster_name}-karpenter-node")

  # One boundary variable, two roles, two differently-named upstream inputs. try(coalesce(...), null)
  # because coalesce with every argument null is a hard error rather than null.
  controller_iam_role_permissions_boundary = try(coalesce(var.iam_role_permissions_boundary_arn, var.permissions_boundary_arn), null)
  node_iam_role_permissions_boundary       = try(coalesce(var.node_iam_role_permissions_boundary, var.permissions_boundary_arn), null)

  karpenter_values = {
    replicas     = var.replicas
    logLevel     = var.log_level
    nodeSelector = var.node_selector
    tolerations  = var.tolerations
    serviceAccount = {
      create = true
      name   = var.service_account
    }
    controller = { resources = var.controller_resources }
    settings = {
      clusterName       = var.cluster_name
      clusterEndpoint   = var.cluster_endpoint
      isolatedVPC       = var.isolated_vpc
      interruptionQueue = var.enable_spot_termination ? module.karpenter.queue_name : ""
    }
  }
}
