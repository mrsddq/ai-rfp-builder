module "kms" {
  source  = "terraform-aws-modules/kms/aws"
  version = "4.2.1"

  description         = var.description
  key_administrators  = var.key_administrators
  key_users           = var.key_users
  enable_key_rotation = true

  tags = local.tags
}
