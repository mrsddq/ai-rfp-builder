output "zone_id" {
  description = "ID of the Route53 hosted zone the records were written into"
  value       = try(data.aws_route53_zone.this[0].zone_id, "")
}

output "records" {
  description = "Map of Route53 record resources created"
  value       = module.route53_records.records
}
