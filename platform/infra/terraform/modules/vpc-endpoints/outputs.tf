# The upstream submodule exposes a single `endpoints` output holding the whole aws_vpc_endpoint
# resource map. The per-attribute maps below are projections of it, keyed by the same short
# identifiers used in var.endpoints. When create_endpoints = false the upstream resource map is
# empty, so every output below is an empty map rather than null.
output "endpoint_ids" {
  description = "Map of endpoint short identifier => VPC endpoint ID"
  value       = { for k, v in module.vpc_endpoints.endpoints : k => v.id }
}

output "endpoint_arns" {
  description = "Map of endpoint short identifier => VPC endpoint ARN"
  value       = { for k, v in module.vpc_endpoints.endpoints : k => v.arn }
}

output "endpoint_dns_entries" {
  description = "Map of endpoint short identifier => list of DNS entries (each with dns_name and hosted_zone_id). Empty for Gateway-type endpoints, which have no DNS names"
  value       = { for k, v in module.vpc_endpoints.endpoints : k => v.dns_entry }
}

output "endpoint_network_interface_ids" {
  description = "Map of endpoint short identifier => set of ENI IDs created for the endpoint. Empty for Gateway-type endpoints, which create no ENIs"
  value       = { for k, v in module.vpc_endpoints.endpoints : k => v.network_interface_ids }
}
