output "db_instance_endpoint" {
  description = "The connection endpoint"
  value       = module.rds.db_instance_endpoint
}

output "db_instance_arn" {
  description = "The ARN of the RDS instance"
  value       = module.rds.db_instance_arn
}

output "db_instance_address" {
  description = "The address of the RDS instance"
  value       = module.rds.db_instance_address
}

output "master_user_secret_arn" {
  description = "ARN of the RDS-managed master user secret"
  value       = try(module.rds.db_instance_master_user_secret_arn, null)
}

output "db_instance_id" {
  description = "The RDS instance identifier"
  value       = module.rds.db_instance_identifier
}
