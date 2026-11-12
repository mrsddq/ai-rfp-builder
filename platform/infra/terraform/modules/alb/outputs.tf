output "arn" {
  description = "ARN of the ALB. This is the deliberate WAF/RFPB-91 integration seam (FR-035): RFPB-91 attaches a WAFv2 regional web ACL to whatever ARN this output carries, without this module or its caller needing to change."
  value       = module.alb.arn
}

output "dns_name" {
  description = "DNS name of the ALB, for a Route53 ALIAS target"
  value       = module.alb.dns_name
}

output "zone_id" {
  description = "Route53 hosted zone ID of the ALB, for a Route53 ALIAS target"
  value       = module.alb.zone_id
}

output "target_groups" {
  description = "Map of target groups created by the ALB module, keyed as passed to var.target_groups (e.g. module.alb.target_groups[\"nginx\"].arn)"
  value       = module.alb.target_groups
}

output "security_group_id" {
  description = "ID of the security group created for the ALB"
  value       = module.alb.security_group_id
}
