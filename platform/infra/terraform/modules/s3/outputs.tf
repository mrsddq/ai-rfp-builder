output "s3_bucket_id" {
  description = "The name of the S3 bucket"
  value       = var.create ? module.s3_bucket.s3_bucket_id : data.aws_s3_bucket.existing[0].id
}

output "s3_bucket_arn" {
  description = "The ARN of the S3 bucket"
  value       = var.create ? module.s3_bucket.s3_bucket_arn : data.aws_s3_bucket.existing[0].arn
}

output "s3_bucket_region" {
  description = "The AWS region this bucket resides in"
  value       = var.create ? module.s3_bucket.s3_bucket_region : data.aws_s3_bucket.existing[0].region
}
