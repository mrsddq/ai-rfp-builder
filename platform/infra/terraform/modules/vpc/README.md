# vpc Module

Reusable AWS VPC wrapper for `negd-rfpb-mlops-infra`. Creates a VPC with configurable public,
private, and data-plane subnet tiers, NAT gateways, flow logs, and optional route table route
associations. Built by wrapping `terraform-aws-modules/vpc/aws` (v6.7.x).

Naming and tags come from `terraform/modules/naming`; nothing is hardcoded.

## Purpose

Deploys a production-grade VPC to any region/environment by passing a single `.tfvars` file.
Feature flags control which capabilities are enabled, allowing cost optimization (dev: single NAT,
prod: one NAT per AZ) and progressive rollout.

## Resources created

| Resource | Created when |
|---|---|
| `aws_vpc` | `create_vpc = true` |
| `aws_internet_gateway` | `create_vpc = true` and `create_public_subnets = true` |
| `aws_subnet` (public/private/database) | `create_vpc = true` and respective `*_subnets` list is non-empty |
| `aws_nat_gateway` | `create_vpc = true` and `create_nat = true` |
| `aws_route_table` (public/private/database) | `create_vpc = true` and respective subnets exist |
| `aws_cloudwatch_log_group` (VPC Flow Logs) | `create_vpc = true` and `create_flow_logs = true` |
| `aws_flow_log` | `create_vpc = true` and `create_flow_logs = true` |
| `aws_iam_role` (flow logs) | `create_vpc = true` and `create_flow_logs = true` |

## Flags

| Flag | Default | Effect |
|---|---|---|
| `create_vpc` | `true` | Master switch. When `false`, zero resources are planned. |
| `create_public_subnets` | `true` | Create public subnet tier and internet gateway. |
| `create_nat` | `false` | Create NAT gateway(s) for private subnet egress. |
| `single_nat_gateway` | `true` | Use one shared NAT gateway (set `false` for per-AZ HA). Only applies when `create_nat = true`. |
| `create_data_plane` | `false` | Create database/cache subnet tier with a dedicated route table. |
| `create_flow_logs` | `false` | Enable VPC Flow Logs to CloudWatch. |

## Inputs

### Standard (identity and tagging)

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `entity` | `string` | `"ai-solutions"` | no | Entity name, fed to the naming factory. |
| `project` | `string` | `"rfp-builder"` | no | Project name, fed to the naming factory. |
| `env` | `string` | — | **yes** | Environment. One of `dev`, `dev1`, `uat`, `prod`, `dr`. |
| `region` | `string` | — | **yes** | AWS region. Used for naming short code. |
| `name_prefix` | `string` | `null` | no | Optional name prefix. Leave `null` (not `""`) when unused. |
| `additional_tags` | `map(string)` | `{}` | no | Extra tags merged over the factory tags. |
| `owner` | `string` | — | **yes** | Value for the `owner` tag. |

### VPC sizing and structure

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `cidr` | `string` | — | **yes** | IPv4 CIDR block for the VPC, e.g., `10.80.0.0/16`. |
| `azs` | `list(string)` | — | **yes** | List of availability zones to spread subnets across. |
| `public_subnets` | `list(string)` | `[]` | no | Public subnet CIDRs, one per AZ. Ignored when `create_public_subnets = false`. |
| `private_subnets` | `list(string)` | `[]` | no | Private subnet CIDRs (workload tier), one per AZ. |
| `database_subnets` | `list(string)` | `[]` | no | Data-plane subnet CIDRs (RDS/cache), one per AZ. Ignored when `create_data_plane = false`. |

## Outputs

| Name | Description |
|---|---|
| `vpc_id` | ID of the VPC |
| `vpc_arn` | ARN of the VPC |
| `vpc_cidr_block` | IPv4 CIDR block of the VPC |
| `public_subnets` | IDs of the public subnets |
| `private_subnets` | IDs of the private subnets |
| `database_subnets` | IDs of the data-plane (database) subnets |
| `database_subnet_group_name` | Name of the DB subnet group |
| `natgw_ids` | IDs of the NAT gateways |
| `nat_public_ips` | Public Elastic IPs attached to the NAT gateways |
| `nat_ids` | Allocation IDs of the Elastic IPs |
| `igw_id` | ID of the internet gateway |
| `private_route_table_ids` | IDs of the private route tables |
| `public_route_table_ids` | IDs of the public route tables |
| `database_route_table_ids` | IDs of the data-plane route tables |
| `azs` | Availability zones the subnets were spread across |
| `public_subnet_arns` | ARNs of the public subnets |
| `private_subnet_arns` | ARNs of the private subnets |
| `database_subnet_arns` | ARNs of the data-plane subnets |
| `public_subnets_cidr_blocks` | CIDR blocks of the public subnets |
| `private_subnets_cidr_blocks` | CIDR blocks of the private subnets |
| `database_subnets_cidr_blocks` | CIDR blocks of the data-plane subnets |
| `vpc_flow_log_id` | ID of the VPC flow log, or null when `create_flow_logs = false` |

## Name format

```
<region-short-code>-vpc-<project>-<env>
```

Example: `mum-vpc-rfp-builder-dev` for the vpc module in ap-south-1 (mum).

## Usage

```hcl
module "network" {
  source = "./terraform/modules/vpc"

  entity      = "ai-solutions"
  project     = "rfp-builder"
  env         = "dev"
  region      = "ap-south-1"
  owner       = "platform-team"

  cidr = "10.80.0.0/16"
  azs  = ["ap-south-1a", "ap-south-1b", "ap-south-1c"]

  create_public_subnets = true
  public_subnets        = ["10.80.0.0/20", "10.80.16.0/20", "10.80.32.0/20"]

  private_subnets = ["10.80.64.0/19", "10.80.96.0/19", "10.80.128.0/19"]

  create_nat         = true
  single_nat_gateway = false  # one per AZ for HA

  create_data_plane = true
  database_subnets  = ["10.80.160.0/22", "10.80.164.0/22", "10.80.168.0/22"]

  create_flow_logs = true

  additional_tags = {
    "Environment" = "dev"
    "Team"        = "platform"
  }
}
```

Then consume the outputs:

```hcl
resource "aws_security_group" "app" {
  vpc_id = module.network.vpc_id
  …
}

resource "aws_db_subnet_group" "rds" {
  subnet_ids = module.network.database_subnets
  …
}
```
