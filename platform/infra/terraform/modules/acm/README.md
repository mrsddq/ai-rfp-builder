# acm Module

Wrapper around Terraform AWS modules with Cactus naming factory and standard tags.

## Purpose

Requests a DNS-validated ACM certificate with standardized naming and tagging conventions, wrapping
`terraform-aws-modules/acm/aws` `v6.3.1`.

Validation records are created by the upstream module itself when `validation_method = "DNS"` (the
default here), so no separate `route53-records` work is required for validation — only for the
apex/edge ALIAS record that points at the resource the certificate is attached to.

`create` maps to the upstream module's `create_certificate` boolean, renamed here for a shorter,
D4-style swap: setting it to `false` skips requesting a certificate entirely, for the branch where
the certificate already exists on someone else's listener.
