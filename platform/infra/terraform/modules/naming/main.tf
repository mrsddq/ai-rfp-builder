/*
* Naming, account, and tagging factory for negd-rfpb-mlops-infra.
* This module generates resource names and default tags from project data (entity, project, env,
* region, service) using the local allow-lists in entities.json, environment.json, regions.json and
* svc_prefix.json. It is pure local configuration and validation — no external service is contacted.
*/

resource "null_resource" "main" {}

resource "random_string" "rand" {
  length  = 4
  lower   = true
  upper   = false
  special = false
  numeric = true
}
