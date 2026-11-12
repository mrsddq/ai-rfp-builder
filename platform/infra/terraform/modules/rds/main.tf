module "rds" {
  source  = "terraform-aws-modules/rds/aws"
  version = "7.2.1"

  identifier = module.resource_naming.name

  engine                = var.engine
  engine_version        = var.engine_version
  family                = "${var.engine}${split(".", var.engine_version)[0]}"
  major_engine_version  = split(".", var.engine_version)[0]
  instance_class        = var.instance_class
  allocated_storage     = var.allocated_storage
  max_allocated_storage = var.max_allocated_storage

  storage_encrypted             = var.storage_encrypted
  storage_type                  = var.storage_type
  kms_key_id                    = var.kms_key_id
  multi_az                      = var.multi_az
  manage_master_user_password   = var.manage_master_user_password
  master_user_secret_kms_key_id = var.master_user_secret_kms_key_id
  db_name                       = var.db_name
  username                      = var.username
  backup_retention_period       = var.backup_retention_period

  db_subnet_group_name   = var.db_subnet_group_name
  vpc_security_group_ids = var.vpc_security_group_ids

  tags = local.tags
}
