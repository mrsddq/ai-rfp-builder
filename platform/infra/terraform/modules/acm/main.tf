module "acm" {
  source  = "terraform-aws-modules/acm/aws"
  version = "6.3.1"

  create_certificate = var.create

  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
  validation_method         = var.validation_method
  zone_id                   = var.zone_id
  create_route53_records    = var.create_route53_records
  validate_certificate      = var.validate_certificate
  wait_for_validation       = var.wait_for_validation

  # The upstream module creates its own DNS validation record(s) when
  # validation_method = "DNS" (the default here) — no separate Route53 work
  # is required for validation.

  tags = local.tags
}
