# alb Module

Wrapper around Terraform AWS modules with Cactus naming factory and standard tags.

## Purpose

Provisions an Application Load Balancer, its HTTP/HTTPS listeners, its target group(s) and its
security group with standardized naming and tagging conventions, wrapping
`terraform-aws-modules/alb/aws` `v10.5.1`.

Three separate `../naming` calls are made (`locals.tf`) because a single call produces one `name`
output, and this module needs three distinct generated names: the ALB itself (`loadbalancer-app`),
its target group (`target-group`) and its security group (`security-group`).

## Outputs and the WAF integration seam

`arn`, `dns_name`, `zone_id`, `target_groups` (the upstream map, so callers can index it, e.g.
`module.alb.target_groups["nginx"].arn`) and `security_group_id` are exposed as straight
pass-throughs of the upstream module.

`arn` in particular is a deliberate integration seam: a separate WAF-attachment effort (RFPB-91)
attaches a WAFv2 regional web ACL to whatever ARN this output carries. That effort does not need to
change this module, or care whether the ALB is created here or supplied externally (`create = false`
plus the caller's own ARN) — it only needs an ALB ARN to associate a web ACL with.

## Swapping to an externally-provided ALB

`create` is the upstream module's own top-level boolean, surfaced unchanged. Setting it to `false`
removes every resource this module would otherwise create; a caller that already has an ALB (e.g.
handed over by another team) supplies that ALB's ARN, DNS name, zone ID and target group ARN through
its own variables/locals instead of this module's outputs. No code change is required to switch
branches, only the value of `create`.
