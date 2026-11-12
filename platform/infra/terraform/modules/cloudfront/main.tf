module "cloudfront" {
  source  = "terraform-aws-modules/cloudfront/aws"
  version = "6.7.0"

  comment = coalesce(var.comment, module.resource_naming.name)
  enabled = var.enabled

  origin = {
    (var.origin_id) = {
      domain_name = var.origin_domain_name
    }
  }

  default_cache_behavior = {
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    target_origin_id       = var.origin_id
    compress               = true
    viewer_protocol_policy = "redirect-to-https"
    forwarded_values = {
      query_string = false
      cookies = {
        forward = "none"
      }
    }
  }

  restrictions = {
    geo_restriction = {
      restriction_type = "none"
    }
  }

  viewer_certificate = {
    cloudfront_default_certificate = true
  }

  tags = local.tags
}
