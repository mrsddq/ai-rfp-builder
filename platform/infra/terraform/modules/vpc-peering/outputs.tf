output "peering_connection_id" {
  description = "ID of the VPC peering connection (the requester side). Null when create_peering is false."
  value       = try(aws_vpc_peering_connection.this[0].id, null)
}

output "peering_connection_status" {
  description = "Accept status of the VPC peering connection, e.g. pending-acceptance or active. Null when create_peering is false."
  value       = try(aws_vpc_peering_connection.this[0].accept_status, null)
}

output "accepter_id" {
  description = "ID of the accepter-side resource. Only populated for cross-account or cross-region peering; null otherwise."
  value       = try(aws_vpc_peering_connection_accepter.this[0].id, null)
}

output "local_route_ids" {
  description = "IDs of the routes added to local_route_table_ids that point at peer_cidr_block. Empty list when no local routes are managed."
  value       = aws_route.local_to_peer[*].id
}

output "peer_route_ids" {
  description = "IDs of the return routes added to peer_route_table_ids that point at local_cidr_block. Empty list when no peer routes are managed."
  value       = aws_route.peer_to_local[*].id
}
