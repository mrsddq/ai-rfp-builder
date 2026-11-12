/*
 * vpc-peering — generic, reusable VPC peering capability (RFPB-186, spec section 3.3).
 *
 * Creates the REQUESTER side of a VPC peering connection and, for cross-account or
 * cross-region peerings, a companion accepter resource. No peer target is baked in;
 * everything is driven by input variables and gated on var.create_peering.
 *
 * PROVIDER CONSTRAINT: this module declares a single (default) aws provider. A genuine
 * cross-account or cross-region acceptance must be performed by credentials belonging to
 * the peer account/region, which this module cannot hold. The accepter resource below is
 * therefore a tracking/tagging resource only (auto_accept = false) — the peer side must
 * accept out of band. See README.md, "Cross-account and cross-region".
 */

resource "aws_vpc_peering_connection" "this" {
  count = var.create_peering ? 1 : 0

  vpc_id      = var.vpc_id
  peer_vpc_id = var.peer_vpc_id

  # null for same-account / same-region peering; the AWS provider then omits the argument.
  peer_owner_id = var.peer_account_id
  peer_region   = var.peer_region

  # Only a same-account AND same-region peering may self-accept. Anything else must be
  # accepted by the peer, so var.auto_accept is deliberately ignored in those cases.
  auto_accept = var.peer_account_id == null && var.peer_region == null ? var.auto_accept : false

  tags = local.tags
}

resource "aws_vpc_peering_connection_accepter" "this" {
  count = var.create_peering && (var.peer_account_id != null || var.peer_region != null) ? 1 : 0

  vpc_peering_connection_id = aws_vpc_peering_connection.this[0].id

  # Acceptance is performed by the peer side (its console, CLI, or its own Terraform).
  # This resource records and tags the accepter side; it does not grant acceptance.
  auto_accept = false

  tags = local.tags
}

# Routes on OUR side: reach the peer VPC's CIDR through the peering connection.
resource "aws_route" "local_to_peer" {
  count = var.create_peering ? length(var.local_route_table_ids) : 0

  route_table_id            = var.local_route_table_ids[count.index]
  destination_cidr_block    = var.peer_cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.this[0].id
}

# Return routes on the PEER side: reach OUR VPC's CIDR through the peering connection.
# Only usable for same-account peering, where our credentials own the peer route tables.
resource "aws_route" "peer_to_local" {
  count = var.create_peering ? length(var.peer_route_table_ids) : 0

  route_table_id            = var.peer_route_table_ids[count.index]
  destination_cidr_block    = var.local_cidr_block
  vpc_peering_connection_id = aws_vpc_peering_connection.this[0].id
}
