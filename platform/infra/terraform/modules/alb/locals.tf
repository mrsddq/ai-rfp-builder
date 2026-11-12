# All three naming calls are gated on var.create. ../naming is not a pure
# function — each call materialises a null_resource and a random_string — so
# ungated calls would add 6 resources to the plan of an env that creates no ALB
# at all (D4 branch b, where NeGD supplies the load balancer). Gating keeps
# create = false a genuine no-op.
module "resource_naming_alb" {
  count  = var.create ? 1 : 0
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "loadbalancer-app"
    name_prefix = var.name_prefix
  }
  randomise = false
}

module "resource_naming_target_group" {
  count  = var.create ? 1 : 0
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "target-group"
    name_prefix = var.name_prefix
  }
  randomise = false
}

module "resource_naming_security_group" {
  count  = var.create ? 1 : 0
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "security-group"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  # One ../naming call cannot yield three prefixes (it exposes a single `name`
  # output per call), so the ALB name, target-group name and security-group
  # name each get their own call. Tags are identical across all three calls,
  # so any one of them can be used as the source of `local.tags`.
  #
  # one(module.x[*].attr) unwraps the count-gated modules above; the var.create
  # guard supplies an empty value in the create = false branch, where nothing in
  # this module consumes these locals anyway.
  tags = merge(
    var.create ? one(module.resource_naming_alb[*].tags) : {},
    var.additional_tags,
    {
      owner = var.owner
    }
  )

  alb_name            = var.create ? one(module.resource_naming_alb[*].name) : ""
  target_group_name   = var.create ? one(module.resource_naming_target_group[*].name) : ""
  security_group_name = var.create ? one(module.resource_naming_security_group[*].name) : ""
}
