# VPC Outputs (consumed, not managed)
output "vpc_id" {
  description = "ID of the existing VPC"
  value       = data.aws_vpc.this.id
}

output "private_subnet_ids" {
  description = "IDs of private subnets"
  value       = data.aws_subnets.private.ids
}

# KMS Outputs
output "kms_key_arns" {
  description = "Map of KMS key ARNs by alias"
  value       = { for k, v in module.kms : k => v.key_arn }
}

output "kms_key_ids" {
  description = "Map of KMS key IDs by alias"
  value       = { for k, v in module.kms : k => v.key_id }
}

# ECR Outputs
output "ecr_repository_urls" {
  description = "Map of ECR repository URLs by repository name"
  value       = { for k, v in module.ecr : k => v.repository_url }
}

output "ecr_repository_arns" {
  description = "Map of ECR repository ARNs by repository name"
  value       = { for k, v in module.ecr : k => v.repository_arn }
}

# S3 Outputs
output "s3_bucket_ids" {
  description = "Map of S3 bucket names by key"
  value       = { for k, v in module.s3 : k => v.s3_bucket_id }
}

output "s3_bucket_arns" {
  description = "Map of S3 bucket ARNs by key"
  value       = { for k, v in module.s3 : k => v.s3_bucket_arn }
}

# MLOps S3 Bucket Outputs (RFPB-196 Phase 0) [PENDING OPUS REVIEW]
output "mlops_bucket_name" {
  description = "Name of the MLOps artifacts S3 bucket (models, datasets, configs, checkpoints); null where var.create_mlops_bucket is false"
  value       = try(module.s3_mlops[0].s3_bucket_id, null)
}

output "mlops_bucket_arn" {
  description = "ARN of the MLOps artifacts S3 bucket; null where var.create_mlops_bucket is false"
  value       = try(module.s3_mlops[0].s3_bucket_arn, null)
}

# Secrets Manager Outputs
output "secret_arns" {
  description = "Map of secret ARNs by secret name"
  value       = { for k, v in module.secrets : k => v.secret_arn }
}

output "secret_ids" {
  description = "Map of secret IDs by secret name"
  value       = { for k, v in module.secrets : k => v.secret_id }
}

# RDS Networking Outputs (consumed by data project)
output "db_subnet_group_name" {
  description = "Name of the DB subnet group for RDS"
  value       = one(aws_db_subnet_group.rds[*].name)
}

output "rds_security_group_id" {
  description = "ID of the security group for RDS PostgreSQL"
  value       = aws_security_group.rds.id
}

# IAM IRSA Outputs
output "iam_role_arns" {
  description = "Map of IAM IRSA role ARNs by role key"
  value       = { for k, v in module.iam_irsa : k => v.iam_role_arn }
}

output "iam_role_names" {
  description = "Map of IAM IRSA role names by role key"
  value       = { for k, v in module.iam_irsa : k => v.iam_role_name }
}

# Jenkins IRSA Outputs (for cicd project consumption)
output "jenkins_controller_role_arn" {
  description = "ARN of Jenkins controller IRSA role"
  value       = try(module.iam_irsa["jenkins-controller"].iam_role_arn, null)
}

output "jenkins_agent_role_arn" {
  description = "ARN of Jenkins agent IRSA role"
  value       = try(module.iam_irsa["jenkins-agent"].iam_role_arn, null)
}

# AWS Load Balancer Controller IRSA Output (for platform project hand-off, RFPB-172)
output "alb_controller_role_arn" {
  description = "ARN of AWS Load Balancer Controller IRSA role"
  value       = try(module.iam_irsa["alb-controller"].iam_role_arn, null)
}

# Account Information
output "aws_account_id" {
  description = "AWS Account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "AWS Region"
  value       = data.aws_region.current.name
}
