# Gated on var.create, same reason as terraform/modules/alb/locals.tf: ../naming
# is not a pure function — each call materialises a null_resource and a
# random_string — so an ungated call adds 2 resources to the plan of an env that
# issues no certificate at all (D4 branch b, where NeGD supplies the load
# balancer and its certificate). Gating keeps create = false a genuine no-op.
module "resource_naming" {
  count  = var.create ? 1 : 0
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "certificate-manager"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  # one(module.resource_naming[*].x) unwraps the count-gated module above; the
  # var.create guard supplies an empty value in the create = false branch, where
  # module.acm creates nothing and therefore consumes no tags.
  tags = merge(
    var.create ? one(module.resource_naming[*].tags) : {},
    var.additional_tags,
    { owner = var.owner },
    var.create ? { Name = one(module.resource_naming[*].name) } : {}
  )
}
