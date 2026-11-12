module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.7"

  create_vpc = var.create_vpc
  name       = module.resource_naming.name
  cidr       = var.cidr
  azs        = var.azs

  public_subnets   = var.create_public_subnets ? var.public_subnets : []
  private_subnets  = var.private_subnets
  database_subnets = var.create_data_plane ? var.database_subnets : []

  # Give the data-plane tier its own route table (spec: data-plane tier + associated route table).
  create_database_subnet_route_table = var.create_data_plane

  enable_nat_gateway = var.create_nat
  single_nat_gateway = var.single_nat_gateway

  # Upstream defaults the log group and IAM role to false and the destination ARN to "",
  # which would produce a flow log with an empty destination. Wire all three together.
  enable_flow_log                      = var.create_flow_logs
  create_flow_log_cloudwatch_log_group = var.create_flow_logs
  create_flow_log_cloudwatch_iam_role  = var.create_flow_logs

  tags = local.tags
}
