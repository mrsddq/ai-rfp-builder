module "ecr" {
  source  = "terraform-aws-modules/ecr/aws"
  version = "3.2.0"

  repository_name                 = module.resource_naming.name
  repository_image_tag_mutability = var.repository_image_tag_mutability
  # Fall back to the ported cactus default policy (see locals.tf) when the caller
  # doesn't supply one, so upstream's create_lifecycle_policy=true has a valid policy.
  repository_lifecycle_policy = coalesce(var.repository_lifecycle_policy, local.default_lifecycle_policy)

  tags = local.tags
}
