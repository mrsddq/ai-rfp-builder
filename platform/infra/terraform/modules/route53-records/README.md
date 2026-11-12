# route53-records Module

Wrapper around Terraform AWS modules with Cactus naming factory and standard tags.

## Purpose

Writes DNS records into a **pre-existing** Route53 hosted zone with standardized tagging
conventions. It never creates or destroys the zone itself — that is `terraform/modules/route53/`'s
job (it wraps a different upstream entry point to create zones). This module exists because that
one is the wrong tool for writing records into a zone someone else already owns.

## Deviation from spec — read before changing the `source`

`specs/001-ingress-alb-nginx-apisix/spec.md` (FR-003) and `tasks.md` (T011) both call for wrapping
`terraform-aws-modules/route53/aws//modules/records` **v6.5.1**. That path was verified against the
actual upstream release (`terraform init` against the pinned version, and against the module's
registry metadata) and **it does not exist**: v6.5.1 ships exactly three independent sub-modules —
`delegation-sets`, `resolver-endpoint`, `resolver-firewall-rule-group` — and zone creation and
record creation are unified into the **root** module (`main.tf`), selected with the root module's
own `create_zone` boolean. This is not a version-selection problem the exact-pin rule could work
around: no version of this upstream repository ships a `modules/records` (or `modules/zones`) path
that the pinned major version's docs describe — `terraform/modules/route53/main.tf`'s existing
`//modules/zones` reference has the identical problem and fails `terraform init` with "Unreadable
module subdirectory" the same way.

This module therefore sources the **root** `terraform-aws-modules/route53/aws` module, pinned to the
same `6.5.1` the spec requires, with `create_zone = false` so it only looks up the caller's
`zone_id` and writes `var.records` into it — it never plans to create or destroy the zone. Because
the root module's own zone lookup only accepts a zone **name** (not an ID), this module first
resolves `var.zone_id` to a name with a plain `data "aws_route53_zone"` lookup (`main.tf`), then
hands that name to the wrapped module together with `create_zone = false`.

Report this deviation to whoever owns `specs/001-ingress-alb-nginx-apisix/` — FR-003/T011 need a
correction, and `terraform/modules/route53/main.tf`'s `//modules/zones` reference needs the same fix
independently of this feature.

## Route53 records are not taggable

The AWS provider's `aws_route53_record` resource has no `tags` argument — Route53 records cannot be
tagged. `local.tags` is still computed (for shape-consistency with every other module in
`terraform/modules/`) and passed to the wrapped module's `tags` variable, but it is a no-op unless a
future caller flips `create_zone` to `true`, in which case it would tag the zone.
