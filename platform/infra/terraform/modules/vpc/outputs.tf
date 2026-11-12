output "vpc_id" {
  description = "ID of the VPC"
  value       = module.vpc.vpc_id
}

output "vpc_arn" {
  description = "ARN of the VPC"
  value       = module.vpc.vpc_arn
}

output "vpc_cidr_block" {
  description = "IPv4 CIDR block of the VPC"
  value       = module.vpc.vpc_cidr_block
}

output "public_subnets" {
  description = "IDs of the public subnets"
  value       = module.vpc.public_subnets
}

output "private_subnets" {
  description = "IDs of the private subnets"
  value       = module.vpc.private_subnets
}

output "database_subnets" {
  description = "IDs of the data-plane (database) subnets"
  value       = module.vpc.database_subnets
}

output "database_subnet_group_name" {
  description = "Name of the DB subnet group created for the data-plane tier"
  value       = module.vpc.database_subnet_group_name
}

output "natgw_ids" {
  description = "IDs of the NAT gateways"
  value       = module.vpc.natgw_ids
}

output "nat_public_ips" {
  description = "Public Elastic IPs attached to the NAT gateways"
  value       = module.vpc.nat_public_ips
}

output "igw_id" {
  description = "ID of the internet gateway"
  value       = module.vpc.igw_id
}

output "private_route_table_ids" {
  description = "IDs of the private route tables"
  value       = module.vpc.private_route_table_ids
}

output "public_route_table_ids" {
  description = "IDs of the public route tables"
  value       = module.vpc.public_route_table_ids
}

output "azs" {
  description = "Availability zones the subnets were spread across"
  value       = var.azs
}

output "database_route_table_ids" {
  description = "IDs of the data-plane route tables"
  value       = module.vpc.database_route_table_ids
}

output "public_subnet_arns" {
  description = "ARNs of the public subnets"
  value       = module.vpc.public_subnet_arns
}

output "private_subnet_arns" {
  description = "ARNs of the private subnets"
  value       = module.vpc.private_subnet_arns
}

output "database_subnet_arns" {
  description = "ARNs of the data-plane subnets"
  value       = module.vpc.database_subnet_arns
}

output "public_subnets_cidr_blocks" {
  description = "CIDR blocks of the public subnets"
  value       = module.vpc.public_subnets_cidr_blocks
}

output "private_subnets_cidr_blocks" {
  description = "CIDR blocks of the private subnets"
  value       = module.vpc.private_subnets_cidr_blocks
}

output "database_subnets_cidr_blocks" {
  description = "CIDR blocks of the data-plane subnets"
  value       = module.vpc.database_subnets_cidr_blocks
}

output "nat_ids" {
  description = "Allocation IDs of the Elastic IPs used by the NAT gateways"
  value       = module.vpc.nat_ids
}

output "vpc_flow_log_id" {
  description = "ID of the VPC flow log, or null when create_flow_logs is false"
  value       = module.vpc.vpc_flow_log_id
}
