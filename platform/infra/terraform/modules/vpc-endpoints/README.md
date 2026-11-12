# vpc-endpoints Module

Reusable AWS VPC endpoints wrapper for `negd-rfpb-mlops-infra`. Creates Gateway and Interface
VPC endpoints for private access to AWS services. Built by wrapping the vpc-endpoints submodule
from `terraform-aws-modules/vpc/aws` (v6.7.x).

Naming and tags come from `terraform/modules/naming`; nothing is hardcoded.

## Purpose

Deploy private endpoints to AWS services (S3, KMS, Secrets Manager, EKS, etc.) without exposing
traffic to the internet. Reduces data egress costs and improves security by keeping traffic inside
the VPC.

## Service types

**Gateway endpoints** (S3, DynamoDB): Free, route-table based. AWS manages the routing; no
network interfaces created.

**Interface endpoints** (KMS, Secrets Manager, EKS, ECR, etc.): ~$7.30 per AZ/month per endpoint.
AWS creates network interfaces (ENIs) in your subnets and provisions a private hosted zone (if
enabled) so service DNS names resolve to the endpoint inside the VPC.

## RDS exclusion

**RDS is deliberately excluded.** AWS has no native VPC endpoint for RDS. RDS instances are
already VPC-native and are reached over their DB subnet group's network interfaces. If a future
story needs the Aurora Data API (rds-data endpoint), add it to the endpoints map; this module
will provision it like any other interface endpoint.

## Interface endpoints and security groups

**This module does NOT create a security group by default.** When `security_group_ids` is empty
(the default), AWS attaches the **VPC default security group** to interface endpoints. If that
security group has no ingress rules (the common case), your applications cannot reach the
endpoints on 443. Before deploying, either:

1. Supply `security_group_ids` with a security group allowing HTTPS (443) ingress from your VPC CIDR, or
2. Update the VPC default security group to permit the traffic.

This is a deliberate deferral: supporting security group provisioning is possible but out of scope
for this ticket.

## Resources created

| Resource | Created when |
|---|---|
| `aws_vpc_endpoint` (Gateway or Interface) | per entry in `endpoints` when `create_endpoints = true` |
| `aws_vpc_endpoint_route_table_association` | for Gateway endpoints with route tables attached |
| `aws_vpc_endpoint_subnet_association` | for Interface endpoints with subnets specified |

## Flags

| Flag | Default | Effect |
|---|---|---|
| `create_endpoints` | `false` | Master switch. When `false`, zero resources are planned and all outputs are empty maps. |

Endpoint configuration is controlled per-service via the `endpoints` map (see Inputs below).

## Inputs

### Standard (identity and tagging)

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `entity` | `string` | `"ai-solutions"` | no | Entity name, fed to the naming factory. |
| `project` | `string` | `"rfp-builder"` | no | Project name, fed to the naming factory. |
| `env` | `string` | — | **yes** | Environment. One of `dev`, `dev1`, `uat`, `prod`, `dr`. |
| `region` | `string` | — | **yes** | AWS region. Used for naming short code and service endpoint lookup. |
| `name_prefix` | `string` | `null` | no | Optional name prefix. Leave `null` (not `""`) when unused. |
| `additional_tags` | `map(string)` | `{}` | no | Extra tags merged over the factory tags. |
| `owner` | `string` | — | **yes** | Value for the `owner` tag. |

### VPC endpoints configuration

| Name | Type | Default | Required | Description |
|---|---|---|---|---|
| `vpc_id` | `string` | — | **yes** | ID of the VPC to attach endpoints to. Any VPC — this module is decoupled from the vpc module. |
| `endpoints` | `any` | `{}` | no | Map of endpoints to create. See schema below. |
| `subnet_ids` | `list(string)` | `[]` | no | Default subnet IDs (one per AZ, private tier) where Interface endpoint ENIs are placed. Ignored by Gateway endpoints. |
| `security_group_ids` | `list(string)` | `[]` | no | Pre-existing security group IDs attached to Interface endpoints. AWS attaches the VPC default security group if this list is empty. |
| `route_table_ids` | `list(string)` | `[]` | no | Default route table IDs for Gateway endpoints. Ignored by Interface endpoints. |

### `endpoints` map schema

Each key is a short identifier (e.g., `s3`, `kms`, `secretsmanager`). Each value is an object
supporting these optional fields:

```hcl
endpoints = {
  s3 = {
    service      = "s3"                    # (required) AWS service short name
    service_type = "Gateway"               # "Gateway" or "Interface"; must be explicit
    private_dns_enabled = true             # Interface only; enables private hosted zone
    subnet_ids = ["subnet-123", ...]       # Interface only; unioned with var.subnet_ids
    security_group_ids = ["sg-456", ...]   # Interface only; unioned with var.security_group_ids
    policy = jsonencode({...})             # Optional endpoint access policy
    route_table_ids = ["rtb-789", ...]     # Gateway only; replaces var.route_table_ids for this entry
  }
}
```

**Important:** Always set `service_type` explicitly. Upstream defaults it to `Interface`, but `s3`
and `dynamodb` exist as both Gateway (free) and Interface (billable) endpoints. Omitting
`service_type` silently provisions expensive Interface endpoints for those services.

## Outputs

| Name | Description |
|---|---|
| `endpoint_ids` | Map of endpoint short identifier → VPC endpoint ID |
| `endpoint_arns` | Map of endpoint short identifier → VPC endpoint ARN |
| `endpoint_dns_entries` | Map of endpoint short identifier → DNS entry details (for Interface endpoints only; empty for Gateway) |
| `endpoint_network_interface_ids` | Map of endpoint short identifier → ENI IDs (for Interface endpoints only; empty for Gateway) |

## Usage

```hcl
module "endpoints" {
  source = "./terraform/modules/vpc-endpoints"

  entity      = "ai-solutions"
  project     = "rfp-builder"
  env         = "dev"
  region      = "ap-south-1"
  owner       = "platform-team"

  vpc_id                = module.vpc.vpc_id
  create_endpoints      = true
  subnet_ids            = module.vpc.private_subnets
  security_group_ids    = [aws_security_group.vpce.id]
  route_table_ids       = module.vpc.private_route_table_ids

  endpoints = {
    s3 = {
      service      = "s3"
      service_type = "Gateway"
    }
    kms = {
      service             = "kms"
      service_type        = "Interface"
      private_dns_enabled = true
    }
    secretsmanager = {
      service             = "secretsmanager"
      service_type        = "Interface"
      private_dns_enabled = true
    }
    eks = {
      service             = "eks"
      service_type        = "Interface"
      private_dns_enabled = true
    }
  }

  additional_tags = {
    "Environment" = "dev"
  }
}
```

Then create a security group to allow HTTPS from your VPC:

```hcl
resource "aws_security_group" "vpce" {
  name        = "vpc-endpoints-sg"
  vpc_id      = module.vpc.vpc_id

  ingress {
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = [module.vpc.vpc_cidr_block]
  }

  tags = merge(
    module.endpoints.tags,
    { Name = "vpc-endpoints-sg" }
  )
}
```
