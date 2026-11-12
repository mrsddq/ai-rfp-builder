output "tags" {
  value       = local.tags
  description = "Default tags based on config"
}

output "name" {
  value       = local.name
  sensitive   = false
  description = "module generated name"
  depends_on  = [random_string.rand]
}

output "region_data" {
  value       = local.region_data
  sensitive   = false
  description = "region map"
}

output "service_short_code" {
  value       = local.svc_shortcode
  description = "service short code of specified service"
}

output "svc_name" {
  value       = local.service_name
  description = "name of the service"
}

output "svc_key" {
  value       = local.service_key
  description = "name of the service key"
}

output "svc" {
  value       = local.svc
  description = "service prefix to be used in name"
}

output "final_config" {
  value       = local.config
  description = "final config used to generate name"
}

output "services" {
  value       = local.service_shortcodes
  description = "all services and there short code for specified cloud."
}
