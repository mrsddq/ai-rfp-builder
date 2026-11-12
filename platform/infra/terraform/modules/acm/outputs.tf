output "acm_certificate_arn" {
  description = "ARN of the issued (or existing, when create = false and this module is not instantiated) ACM certificate"
  value       = module.acm.acm_certificate_arn
}

output "acm_certificate_domain_validation_options" {
  description = "DNS validation options (record name/type/value) for the ACM certificate, for handing to an externally-managed DNS admin"
  value       = module.acm.acm_certificate_domain_validation_options
}

output "acm_certificate_status" {
  description = "Status of the ACM certificate (e.g. PENDING_VALIDATION, ISSUED)"
  value       = module.acm.acm_certificate_status
}
