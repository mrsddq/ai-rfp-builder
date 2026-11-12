locals {
  # ECR image retention count per env.
  # Source: cactuscommunications/ct-tf-module-aws-ecr @ v1.0.0 (locals.tf, ecr_image_count_map).
  # Upstream map was { test=2, dev=2, staging=4, prod=4 }; adapted here to our env names.
  ecr_image_count_to_keep = lookup({
    dev  = 2
    dev1 = 2
    uat  = 4
    prod = 4
    dr   = 4
  }, var.env, 2)

  # Default ECR lifecycle policy: keep the latest N tagged images, expire older tagged
  # images and all untagged images beyond N. Ported verbatim (tagged_rule + utagged_rule)
  # from cactuscommunications/ct-tf-module-aws-ecr @ v1.0.0 (locals.tf), since the upstream
  # terraform-aws-modules/ecr module requires an explicit policy when create_lifecycle_policy=true.
  default_lifecycle_policy = jsonencode({
    rules = [
      {
        rulePriority = 11
        description  = "Expire tagged images other than latest ${local.ecr_image_count_to_keep} images"
        selection = {
          tagStatus      = "tagged"
          tagPatternList = ["*"]
          countType      = "imageCountMoreThan"
          countNumber    = local.ecr_image_count_to_keep
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 21
        description  = "Expire untagged images"
        selection = {
          tagStatus   = "untagged"
          countType   = "imageCountMoreThan"
          countNumber = local.ecr_image_count_to_keep
        }
        action = { type = "expire" }
      },
    ]
  })
}

module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "container-registry"
    name_prefix = var.name_prefix
  }
  randomise = false
}

locals {
  tags = merge(
    module.resource_naming.tags,
    var.additional_tags,
    {
      owner = var.owner
    }
  )
}
