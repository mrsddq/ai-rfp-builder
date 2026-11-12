# Gated on var.create, same reason as terraform/modules/alb/locals.tf: ../naming
# is not a pure function — each call materialises a null_resource and a
# random_string — so an ungated call adds 2 resources to the plan of an env that
# writes no records at all. Gating keeps create = false a genuine no-op, which
# matters here because main.tf already count-gates its zone lookup the same way.
module "resource_naming" {
  count  = var.create ? 1 : 0
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "route53"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  # Route53 records have no `tags` attribute in the AWS provider, so `tags`
  # only takes effect if the wrapped upstream module were ever pointed at
  # create_zone = true. It is still computed here for shape-consistency with
  # every other module in terraform/modules/.
  #
  # one(module.resource_naming[*].tags) unwraps the count-gated module above; the
  # var.create guard supplies an empty map in the create = false branch.
  tags = merge(
    var.create ? one(module.resource_naming[*].tags) : {},
    var.additional_tags,
    {
      owner = var.owner
    }
  )
}
