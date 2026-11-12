output "route53_zone_zone_id" {
  description = "Zone ID of Route53 zone"
  value       = module.route53_zone.route53_zone_zone_id[var.zone_name]
}

output "route53_zone_name_servers" {
  description = "Name servers of Route53 zone"
  value       = module.route53_zone.route53_zone_name_servers[var.zone_name]
}
