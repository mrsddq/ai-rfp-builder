# Wraps the official vpc-endpoints submodule. Note two upstream behaviours that shape this wrapper:
#
#  1. There is no top-level route_table_ids variable upstream — Gateway endpoints read route tables
#     per-entry only. So var.route_table_ids is injected into each entry as its default.
#  2. The submodule's own `region` input is intentionally NOT set. Setting it would disable upstream's
#     aws_vpc_endpoint_service lookup and force every entry to hand-write a full service_endpoint name.
#     var.region is for naming/tags only.
module "vpc_endpoints" {
  source  = "terraform-aws-modules/vpc/aws//modules/vpc-endpoints"
  version = "~> 6.7"

  create = var.create_endpoints
  vpc_id = var.vpc_id

  endpoints = { for k, v in var.endpoints : k => merge(v, {
    route_table_ids = try(v.route_table_ids, var.route_table_ids)
  }) }

  subnet_ids         = var.subnet_ids
  security_group_ids = var.security_group_ids

  tags = local.tags
}
