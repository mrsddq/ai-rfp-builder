module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "customer-managed-key"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  tags = merge(
    module.resource_naming.tags,
    var.additional_tags,
    {
      owner = var.owner
    }
  )
}
