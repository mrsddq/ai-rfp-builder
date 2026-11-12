module "s3_bucket" {
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "5.15.4"

  create_bucket = var.create

  bucket = module.resource_naming.name

  # Object Lock can only be enabled at creation and forces versioning on.
  object_lock_enabled = var.object_lock_enabled

  versioning = {
    enabled = var.versioning_enabled || var.object_lock_enabled
  }

  server_side_encryption_configuration = var.server_side_encryption_configuration

  tags = local.tags
}

# When create=false, consume an externally-managed bucket of the same resolved name
# so downstream consumers still get a valid id/arn from this module's outputs.
data "aws_s3_bucket" "existing" {
  count  = var.create ? 0 : 1
  bucket = module.resource_naming.name
}
