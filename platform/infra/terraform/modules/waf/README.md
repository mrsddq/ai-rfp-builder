# waf Module

Wrapper around Terraform AWS modules with Cactus naming factory and standard tags.

## Purpose

Provisions AWS WAF resources with standardized naming and tagging conventions.

## Deferred Wiring

Module retained to satisfy NFR-2 (security controls). Instantiation planned for **prod-only** deployment, attached to external ingress ALB or CloudFront distribution. The `scope` variable supports both `REGIONAL` (ALB/API Gateway) and `CLOUDFRONT` targets.

Non-prod environments (dev/uat) run without WAF by design — lower-env cost optimization and faster iteration. Capability is NOT removed; wiring is deferred to production where the security posture requirement is strongest.
