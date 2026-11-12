locals {
  regions        = jsondecode(file("${path.module}/regions.json"))
  valid_envs     = jsondecode(file("${path.module}/environment.json"))
  valid_entities = jsondecode(file("${path.module}/entities.json"))
  services       = jsondecode(file("${path.module}/svc_prefix.json"))

  default_config = {
    region      = "us-east-1",
    svc_suffix  = null,
    global      = false,
    name_prefix = null
  }

  config             = merge(local.default_config, var.config)
  cloud_prefix       = { "aws" : "", "gcp" : "gcp", "azure" : "az" }
  service_shortcodes = lookup(local.services["services"], var.cloud)
  service_name       = lookup(local.config, "service")
  service_key        = lookup(local.config, "svc_suffix")
  svc_shortcode      = lookup(local.service_shortcodes, local.service_name)
  svc                = local.service_key == null ? "-${local.svc_shortcode}" : (local.service_key == null ? "" : "-${local.service_key}")
  random             = var.randomise == true ? random_string.rand.result : ""
  project            = lookup(local.config, "project", "prj")
  region             = lookup(local.config, "region", "us-east-1")
  cloud_data         = lookup(local.regions, var.cloud)
  region_data        = lookup(local.cloud_data["regions"], local.region)
  env                = lookup(local.config, "env", "")
  entity             = lookup(local.config, "entity", null)
  is_global          = lookup(local.config, "global", false)
  prefix             = local.is_global ? local.cloud_prefix[var.cloud] : local.region_data["short_code"]
  random_chars       = var.randomise == true ? "${local.random}-" : ""
  name_prefix        = lookup(local.config, "name_prefix") # == "" ? "" : "${lookup(local.config, "name_prefix")}-"
  name_part          = local.name_prefix == null ? "" : "${local.name_prefix}-"
  name = lower(
    format(
      "%s%s-%s%s-%s%s",
      local.prefix,
      local.svc,
      local.name_part,
      local.project,
      local.random_chars,
      local.env
    )
  )
  tags = merge({
    entity    = lower(local.entity),
    project   = lower(local.project),
    env       = lower(local.env),
    managedBy = "terraform"
  }, var.extra_tags)
}
