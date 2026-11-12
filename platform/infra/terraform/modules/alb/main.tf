module "alb" {
  source  = "terraform-aws-modules/alb/aws"
  version = "10.5.1"

  create = var.create
  name   = local.alb_name

  internal = var.internal
  vpc_id   = var.vpc_id
  subnets  = var.subnets

  security_group_name            = local.security_group_name
  security_group_use_name_prefix = false
  security_group_ingress_rules   = var.security_group_ingress_rules
  security_group_egress_rules    = var.security_group_egress_rules

  listeners = var.listeners

  # Inject the generated target-group name into every entry that does not
  # already carry its own `name` (later keys in merge() win, so a caller-set
  # name is never overridden).
  target_groups = {
    for k, v in var.target_groups : k => merge({ name = local.target_group_name }, v)
  }

  enable_deletion_protection = var.enable_deletion_protection

  access_logs     = var.access_logs
  connection_logs = var.connection_logs

  tags = local.tags
}
