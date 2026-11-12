resource "aws_cloudwatch_log_group" "log_group" {
  name              = module.resource_naming.name
  retention_in_days = var.retention_in_days
  kms_key_id        = var.kms_key_id

  tags = local.tags
}
