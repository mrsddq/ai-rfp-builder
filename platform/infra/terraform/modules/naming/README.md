# `naming` — naming, account and tagging factory

Generates deterministic AWS resource names and the repo's standard default tags from a small
project-config map. Every other module in `terraform/modules/` wraps this one (see `modules/s3`,
`modules/eks-cluster`, `modules/eks-karpenter`, `modules/ecr`, `modules/kms`, `modules/iam`,
`modules/waf`, `modules/cloudfront`) so that names and tags stay consistent across the estate.

**No live external dependency.** This module contacts nothing — no AWS API, no remote service, no
remote module registry. It is pure local configuration and validation: four JSON files in this
directory are `jsondecode`d and composed into strings. The only resources it declares are a
`null_resource` and an optional `random_string` used for the `randomise` suffix.

## Inputs

| Variable | Type | Default | Description |
|---|---|---|---|
| `config` | `map(string)` | *(required)* | Project config — fields below |
| `cloud` | `string` | `"aws"` | Which short-code table to use: `aws`, `gcp`, `azure` (validated) |
| `randomise` | `bool` | `false` | Append 4 random lowercase-alphanumeric characters to the name |
| `extra_tags` | `map(string)` | `{}` | Extra tags merged on top of the defaults |

### `config` map fields

| Key | Required | Default | Description |
|---|---|---|---|
| `entity` | yes | — | Owning entity. Must be in `entities.json` (see below) — an invalid value fails the plan |
| `project` | yes | `"prj"` | Project name, e.g. `rfp-builder` |
| `env` | yes | — | Environment. Must be in `environment.json` (see below) — an invalid value fails the plan |
| `region` | no | `"us-east-1"` | AWS region; must exist in `regions.json`, which supplies the region short code used as the name prefix |
| `service` | yes* | — | Service key from `svc_prefix.json`, e.g. `aws-s3`, `eks-cluster`, `vpc`, `vpc-endpoint` |
| `svc_suffix` | no | `null` | Literal service segment used instead of the `service` short code |
| `name_prefix` | no | `null` | Extra segment inserted before the project name — used to distinguish multiple instances of the same service |
| `global` | no | `false` | `true` for global resources: uses the cloud prefix instead of a region short code |

\* Provide either `service` or `svc_suffix`.

### Valid `entity` values (`entities.json`)

`ai-solutions`, `negd`, `meity`

### Valid `env` values (`environment.json`)

`dev`, `dev1`, `uat`, `dr`, `qa`, `stage`, `prod`

## Outputs

| Output | Description |
|---|---|
| `name` | The generated resource name (lowercased) |
| `tags` | Default tags: `entity`, `project`, `env`, `managedBy = terraform`, merged with `extra_tags` |
| `region_data` | The full region record from `regions.json` for the resolved region (includes its short code) |
| `service_short_code` | Short code resolved for the requested `service` |
| `svc_name` | The `service` value that was requested |
| `svc_key` | The `svc_suffix` value that was requested |
| `svc` | The service segment as it appears in `name` |
| `final_config` | `config` after defaults are merged in — useful for debugging |
| `services` | The full service → short-code table for the selected `cloud` |

## Name format

```
<region-short-code-or-cloud-prefix>-<svc>-[<name_prefix>-]<project>-[<random>-]<env>
```

## Usage

The pattern used by every wrapper module in this repo (from `terraform/modules/s3/locals.tf`):

```hcl
module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "aws-s3"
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
```

Then consume `module.resource_naming.name` for the resource name and `local.tags` for tags.

## Adding a new service short code

Add the key to the appropriate cloud block in `svc_prefix.json`. The file uses **tab** indentation —
preserve it. Follow the existing convention of a descriptive key plus a short alias, e.g.
`"vpc-endpoint": "vpce"` alongside `"vpce": "vpce"`.
