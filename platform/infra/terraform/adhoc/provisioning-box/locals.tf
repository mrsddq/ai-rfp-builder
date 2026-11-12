locals {
  name = "rfpb-provisioning-box-${var.env}"

  # Sanitize owner email for IAM tags (remove @ and dots for valid tag value)
  # IAM tags only allow: [\p{L}\p{Z}\p{N}_.:/=+\-@]*
  # Email format usually has @ which needs to be preserved or converted
  owner_tag = replace(replace(var.owner, "@", "-"), ".", "-")

  tags = merge(
    {
      entity    = var.entity
      project   = var.project
      env       = var.env
      managedBy = "terraform"
      owner     = local.owner_tag
    },
    var.additional_tags,
    {
      Name = local.name
    }
  )

  # Select subnet: explicit override wins, else 3rd private subnet (sorted by ID)
  subnet_id = var.subnet_id != null ? var.subnet_id : sort(data.aws_subnets.private.ids)[2]
}
