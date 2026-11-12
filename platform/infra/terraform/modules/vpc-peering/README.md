# vpc-peering Module

Generic, reusable AWS VPC peering capability for `negd-rfpb-mlops-infra`. Naming and tags come
from `terraform/modules/naming`; nothing is hardcoded.

## Purpose

Creates the **requester** side of a VPC peering connection between a local VPC we own and any
peer VPC — same account, another account, or another region — and optionally wires the route
tables on either side. No peer target is baked into the module: it is built for future reuse
(for example dev↔uat, or a future NeGD-network peer), so `create_peering` defaults to `false`
and the module is a complete no-op until a caller opts in.

Unlike most modules in this repo, this one authors raw resources instead of wrapping an
upstream module — no official Terraform module exists for VPC peering.

## Resources created

| Resource | Created when |
|---|---|
| `aws_vpc_peering_connection.this` | `create_peering = true` |
| `aws_vpc_peering_connection_accepter.this` | `create_peering = true` **and** (`peer_account_id` or `peer_region` is set) |
| `aws_route.local_to_peer` | one per entry in `local_route_table_ids` |
| `aws_route.peer_to_local` | one per entry in `peer_route_table_ids` |

## Flags

| Flag | Default | Effect |
|---|---|---|
| `create_peering` | `false` | Master switch. When `false`, zero resources are planned and every output is `null` or `[]`. |
| `auto_accept` | `true` | Self-accept the request. Honoured **only** for same-account + same-region peering; coerced to `false` otherwise (see below). |

Route wiring is toggled by populating or emptying `local_route_table_ids` and
`peer_route_table_ids` — there is no separate boolean for it.

## Requester / accepter flow

A VPC peering connection always has two sides. The requester creates the connection; the peer
must accept it before traffic flows. This module always owns the requester side, and how
acceptance happens depends on where the peer lives:

| Scenario | Set | `auto_accept` used | Accepter resource | Resulting state |
|---|---|---|---|---|
| Same account, same region | neither `peer_account_id` nor `peer_region` | your value | not created | `active` immediately if `auto_accept = true` |
| Same account, cross-region | `peer_region` | forced `false` | created | `pending-acceptance` until the peer region accepts |
| Cross-account (any region) | `peer_account_id` | forced `false` | created | `pending-acceptance` until the peer account accepts |

Watch `peering_connection_status` to tell these apart: `active` means traffic can flow,
`pending-acceptance` means the peer side has not accepted yet.

## Cross-account and cross-region constraints

Read these before enabling either mode.

1. **`auto_accept` cannot work across an account or region boundary.** AWS requires the peer to
   accept explicitly. The module coerces `auto_accept` to `false` whenever `peer_account_id` or
   `peer_region` is set, so you can leave the default alone — it will not silently produce a
   broken plan.

2. **This module holds only one provider, so it cannot perform the acceptance itself.** A real
   cross-account or cross-region acceptance needs credentials for the *peer* account/region. This
   module declares a single default `aws` provider, so `aws_vpc_peering_connection_accepter.this`
   is a tracking and tagging resource (`auto_accept = false`) rather than the thing that accepts.
   The peer must accept out of band — its own console, `aws ec2 accept-vpc-peering-connection`, or
   its own Terraform. If you later need Terraform itself to accept, that requires an aliased
   provider passed in by the caller; it is deliberately not built here, because
   `configuration_aliases` would force every caller to supply a peer provider even with
   `create_peering = false`.

3. **`peer_route_table_ids` only works for same-account peering.** We can only manage route
   tables our own credentials own. Setting `peer_route_table_ids` together with
   `peer_account_id` is rejected by a variable validation — the peer account must create its own
   return routes. Cross-*region* same-account use is also impractical here for the same
   single-provider reason as (2), since the peer region's route tables need a provider aliased to
   that region.

4. **`peer_region` must differ from `region`.** AWS rejects a `peer_region` equal to the
   requester's own region; leave it `null` for same-region peering. A validation enforces this.

5. **Routing is not optional for connectivity.** An `active` peering connection alone carries no
   traffic — both sides need routes, and security groups / NACLs must permit the peer CIDR.
   Security group rules are out of this module's scope.

## Inputs

### Standard (identity and tagging)

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `entity` | `string` | `"ai-solutions"` | no | Entity name, fed to the naming factory. |
| `project` | `string` | `"rfp-builder"` | no | Project name, fed to the naming factory. |
| `env` | `string` | — | **yes** | Environment. One of `dev`, `dev1`, `uat`, `prod`, `dr`. |
| `region` | `string` | — | **yes** | AWS region of the local (requester) VPC. |
| `name_prefix` | `string` | `null` | no | Optional name prefix. Leave `null` (not `""`) when unused. |
| `additional_tags` | `map(string)` | `{}` | no | Extra tags merged over the factory tags. |
| `owner` | `string` | — | **yes** | Value for the `owner` tag. |

### Peering

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `create_peering` | `bool` | `false` | no | Master switch for the whole module. |
| `vpc_id` | `string` | — | **yes** | Local (requester) VPC ID. |
| `peer_vpc_id` | `string` | `null` | when `create_peering` | Peer (accepter) VPC ID. |
| `peer_account_id` | `string` | `null` | no | 12-digit account ID owning the peer VPC. Set only for cross-account peering. |
| `peer_region` | `string` | `null` | no | Region of the peer VPC. Set only for cross-region peering; must differ from `region`. |
| `auto_accept` | `bool` | `true` | no | Self-accept. Same-account + same-region only; coerced to `false` otherwise. |
| `local_route_table_ids` | `list(string)` | `[]` | no | Our route tables that get a route to `peer_cidr_block`. |
| `peer_cidr_block` | `string` | `null` | when `local_route_table_ids` is non-empty | Peer VPC CIDR — destination of our routes. |
| `peer_route_table_ids` | `list(string)` | `[]` | no | Peer route tables that get a return route. Same-account only. |
| `local_cidr_block` | `string` | `null` | when `peer_route_table_ids` is non-empty | Local VPC CIDR — destination of the return routes. |

## Outputs

| Name | Type | Value when `create_peering = false` | Description |
|---|---|---|---|
| `peering_connection_id` | `string` | `null` | ID of the peering connection (requester side). |
| `peering_connection_status` | `string` | `null` | `pending-acceptance` or `active`. |
| `accepter_id` | `string` | `null` | Accepter-side resource ID; also `null` for same-account same-region peering. |
| `local_route_ids` | `list(string)` | `[]` | IDs of the routes added to `local_route_table_ids`. |
| `peer_route_ids` | `list(string)` | `[]` | IDs of the return routes added to `peer_route_table_ids`. |

## Usage

### Disabled (the default — plans nothing)

```hcl
module "vpc_peering" {
  source = "../../modules/vpc-peering"

  env    = "dev1"
  region = "ap-south-1"
  owner  = "ai-solutions"

  vpc_id         = module.vpc.vpc_id
  create_peering = false
}
```

### Same account, same region, routed both ways

```hcl
module "vpc_peering" {
  source = "../../modules/vpc-peering"

  env    = "dev1"
  region = "ap-south-1"
  owner  = "ai-solutions"

  create_peering = true
  auto_accept    = true

  vpc_id           = module.vpc.vpc_id
  local_cidr_block = module.vpc.vpc_cidr_block

  peer_vpc_id     = "vpc-0123456789abcdef0"
  peer_cidr_block = "10.80.0.0/16"

  local_route_table_ids = module.vpc.private_route_table_ids
  peer_route_table_ids  = ["rtb-0123456789abcdef0"]

  additional_tags = {
    purpose = "dev1-to-uat-connectivity"
  }
}
```

### Cross-region (same account) — peer accepts out of band

`auto_accept` is left at its default and is coerced to `false` automatically. Only our own side
is routed here; the peer region's return route is created by whatever manages that region.

```hcl
module "vpc_peering_dr" {
  source = "../../modules/vpc-peering"

  env    = "prod"
  region = "ap-south-1"
  owner  = "ai-solutions"

  create_peering = true

  vpc_id      = module.vpc.vpc_id
  peer_vpc_id = "vpc-0aaaabbbbccccdddd0"
  peer_region = "ap-south-2"

  peer_cidr_block       = "10.90.0.0/16"
  local_route_table_ids = module.vpc.private_route_table_ids
}
```

### Cross-account — peer accepts and routes its own side

`peer_route_table_ids` must stay empty; a validation enforces it.

```hcl
module "vpc_peering_negd" {
  source = "../../modules/vpc-peering"

  env    = "prod"
  region = "ap-south-1"
  owner  = "ai-solutions"

  create_peering = true

  vpc_id          = module.vpc.vpc_id
  peer_vpc_id     = "vpc-0ffff1111eeee22220"
  peer_account_id = "000000000000"

  peer_cidr_block       = "10.100.0.0/16"
  local_route_table_ids = module.vpc.private_route_table_ids
}
```

## Verification

No `apply` is performed for this module. Read-only checks:

```bash
terraform fmt -check terraform/modules/vpc-peering/
cd terraform/modules/vpc-peering && terraform init -backend=false && terraform validate
```
