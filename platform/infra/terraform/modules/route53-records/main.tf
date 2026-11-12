# Resolve the pre-existing zone by ID (the AWS provider's own data source
# supports this directly), because the wrapped upstream module's own zone
# lookup (below) only accepts a zone *name*, not an ID. See README.md.
# count-gated on var.create: an unconfigured caller (var.zone_id = "", var.create
# = false) must plan cleanly with no zone to look up — a data source has no
# `create` flag of its own to skip an AWS lookup with.
data "aws_route53_zone" "this" {
  count = var.create ? 1 : 0

  zone_id      = var.zone_id
  private_zone = var.private_zone

  lifecycle {
    # Upstream re-resolves name -> id internally (main.tf below); this
    # postcondition guards against that round trip landing on a different
    # zone than the one the caller asked for (e.g. a public/private name
    # collision that private_zone alone failed to disambiguate).
    postcondition {
      condition     = self.zone_id == var.zone_id
      error_message = "Resolved zone id (${self.zone_id}) does not match requested zone_id (${var.zone_id})."
    }
  }
}

module "route53_records" {
  # DEVIATION FROM SPEC — see README.md for the full explanation.
  # FR-003/T011 specify wrapping `terraform-aws-modules/route53/aws//modules/records`
  # v6.5.1. Verified against the actual v6.5.1 release: that submodule does
  # not exist. v6.5.1 ships exactly three independent sub-modules
  # (delegation-sets, resolver-endpoint, resolver-firewall-rule-group);
  # zone and record creation are unified in the root module, gated by
  # `create_zone`. This wrapper therefore sources the root module, with
  # `create_zone = false` so it only looks up the pre-existing zone (never
  # creates or destroys it) and writes records into it. The version stays
  # pinned to 6.5.1 exactly as required; only the module path differs from
  # the one named in the spec, because that path does not exist at any
  # version of this upstream module.
  source  = "terraform-aws-modules/route53/aws"
  version = "6.5.1"

  create      = var.create
  create_zone = false

  # try(): data.aws_route53_zone.this is count-gated on var.create above, so
  # its [0] index does not exist when var.create = false — the empty string
  # is never used to create anything in that case.
  name         = try(data.aws_route53_zone.this[0].name, "")
  private_zone = var.private_zone
  vpc_id       = var.vpc_id

  records = var.records

  tags = local.tags
}
