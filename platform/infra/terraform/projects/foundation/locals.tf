locals {
  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
    },
    var.additional_tags,
    {
      owner = var.owner
    }
  )
}
