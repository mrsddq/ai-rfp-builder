locals {
  name = var.name_prefix != null && var.name_prefix != "" ? "${var.name_prefix}-${var.env}" : "${var.entity}-${var.project}-${var.env}-secret"

  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
      owner     = var.owner
    },
    var.additional_tags
  )
}
