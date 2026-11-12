module "route53_zone" {
  source  = "terraform-aws-modules/route53/aws//modules/zones"
  version = "6.5.1"

  zones = {
    (var.zone_name) = {
      private_zone = var.private_zone
      vpc_id       = var.vpc_id
      tags         = local.tags
    }
  }

  tags = local.tags
}
