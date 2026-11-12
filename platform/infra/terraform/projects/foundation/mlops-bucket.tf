# RFPB-196 Phase 0: MLOps artifacts S3 bucket [PENDING OPUS REVIEW]
#
# Storage for all DevOps/MLOps artifacts: models, datasets, configs, checkpoints.
# Reuses ../../modules/s3 (wraps terraform-aws-modules/s3-bucket) for the same naming
# factory, encryption, tagging and public-access-block behavior already applied to the
# other foundation buckets (module.s3 in main.tf) -- see that module's README for the
# resolved bucket-name format (region short_code + service prefix + name_prefix + project
# + env), which produces "mum-s3-mlops-rfp-builder-dev" for this env.
#
# Kept out of the shared var.s3_buckets map (base.tfvars, applied to every environment)
# and gated on its own var.create_mlops_bucket instead, so this bucket is created only in
# environments that explicitly enable it (currently dev only -- vars/dev.tfvars) rather
# than in every environment that applies this shared foundation state.
#
# Security controls (ISO 27001 / OWASP):
#   - Encryption: SSE-S3 (AES256), same as every other bucket in this project.
#   - Public access: blocked via terraform-aws-modules/s3-bucket's defaults --
#     block_public_acls, block_public_policy, ignore_public_acls and
#     restrict_public_buckets are all true unless explicitly overridden, and this module
#     does not override them.
#   - Versioning: disabled (not required for this bucket, unlike the state bucket).
#   - Lifecycle: none for now; archive/delete rules can be added later.
module "s3_mlops" {
  count  = var.create_mlops_bucket ? 1 : 0
  source = "../../modules/s3"

  entity      = var.entity
  project     = var.project
  env         = var.env
  region      = var.region
  owner       = var.owner
  name_prefix = "mlops"

  additional_tags = var.additional_tags

  create              = true
  object_lock_enabled = false
  versioning_enabled  = false
  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm = "AES256"
      }
    }
  }
}
