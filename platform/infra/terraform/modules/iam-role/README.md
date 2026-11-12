# iam-role Module

Wrapper around `terraform-aws-modules/iam/aws//modules/iam-role` (pinned `6.8.0`) with the
Cactus naming factory and the standard tag set. One role per instantiation, so a caller
declares a map of roles and iterates with `for_each`.

## Why this exists beside `modules/iam`

`terraform/modules/iam` wraps `iam-role-for-service-accounts`, which can only build OIDC
trust. It cannot express an IAM-user principal or a service principal, so it cannot host a
role like `TerraformExecutionRole` that a human assumes, or a role an AWS service assumes.
This module wraps the `iam-role` submodule from the same upstream release and takes the
trust policy as data instead, which covers all three cases including OIDC.

Note that `iam-assumable-role` is **not** the submodule being wrapped. That name only
exists in the upstream v5 line; `6.8.0` ships `iam-role`.

## The `trust` input

Every field is optional, but the variable's validation requires at least one *source* of
trust — `aws_principals`, `service_principals`, `eks_pod_identity` or `oidc_providers`.
A role with an empty trust policy cannot be assumed by anything, so it is rejected at plan
time rather than created.

| Field | Effect |
|---|---|
| `aws_principals` | one `Allow sts:AssumeRole, sts:TagSession` statement with `Principal: AWS` |
| `service_principals` | one statement with `Principal: Service` |
| `eks_pod_identity` | sugar: appends `pods.eks.amazonaws.com` to `service_principals` |
| `oidc_providers` | one `sts:AssumeRoleWithWebIdentity` statement per map entry, with the `:aud` and `:sub` conditions derived from the provider ARN |
| `external_ids` | `sts:ExternalId` condition, **AWS-principal statement only** |
| `source_ip_cidrs` | `aws:SourceIp` condition, **AWS-principal statement only** |
| `service_principal_conditions` | arbitrary conditions, **service-principal statement only** |

`external_ids` and `source_ip_cidrs` are deliberately not applied to the service-principal
statement. `aws:SourceIp` is absent from the request context when an AWS service assumes a
role on your behalf, and a condition on an absent key evaluates false — so attaching it
there would build a trust policy nothing can ever satisfy, and it would validate, plan and
apply cleanly on the way to failing at runtime.

### `service_principal_conditions` — the confused-deputy input

A service-principal trust statement with no condition trusts the *service*, not any
particular resource inside it. For `ec2.amazonaws.com` that is unavoidable and harmless:
there is no source resource to name. For `pods.eks.amazonaws.com` it is a hole. Every EKS
Pod Identity association in **every cluster in the account** is made by the same service
principal, so `trust = { eks_pod_identity = true }` on its own lets anyone who can create an
association in any cluster map any namespace/service-account pair onto this role — the
textbook confused deputy. `aws:SourceIp`, `sts:ExternalId` and the MFA keys cannot close it,
because none of them is populated on the service-assumes-role path.

The keys that *are* populated on that path are `aws:SourceArn` and `aws:SourceAccount`, and
they are AWS's documented guard for Pod Identity. `service_principal_conditions` is how you
attach them:

```hcl
trust = {
  eks_pod_identity = true
  service_principal_conditions = [
    {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = ["arn:aws:eks:ap-south-1:000000000000:podidentityassociation/my-cluster/*"]
    },
    {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = ["000000000000"]
    },
  ]
}
```

It takes the same `{ test, variable, values }` shape as `policy_statements[*].condition`, and
it applies to the **single** combined service-principal statement — the module renders one
statement for all service principals, so one condition set covers all of them. There is no
per-principal condition map, because a per-principal condition would mean one statement per
principal.

Two guards, both because the failure mode is silence rather than an error:

- **An empty list renders no condition at all**, which is unrestricted. That is the
  pre-`service_principal_conditions` behaviour and it is preserved on purpose for principals
  with no source resource, so the module cannot make non-emptiness mandatory. A caller that
  needs the guard is responsible for making sure the list can never *arrive* empty — see
  [`terraform/projects/base-infra`](../../projects/base-infra), which defaults its allow-list
  to an ARN pattern no real resource can match rather than to `[]`.
- **`values = []` on an entry is rejected by a `validation` block.** IAM answers an empty
  condition value array with `MalformedPolicyDocument`, so it is an apply-time failure and
  not a restriction. A second `validation` rejects conditions supplied with no service
  principal to attach them to, the same way `require_mfa` without `aws_principals` is
  rejected.

`require_mfa = true` adds **two** conditions to the AWS-principal statement, not one:
`aws:MultiFactorAuthPresent = true` and `aws:MultiFactorAuthAge < mfa_max_age`. The boolean
alone is satisfied by any session derived from `sts:GetSessionToken`, which an IAM user with
long-lived access keys can mint for up to 36 hours; the age bound is what makes "MFA
required" mean a fresh challenge. `require_mfa` without `trust.aws_principals` is rejected,
because there is no statement for the condition to attach to.

## `use_name_prefix = false` — do not remove it

Upstream defaults `use_name_prefix` to `true`, which passes the name to
`aws_iam_role.name_prefix` and lets AWS append a random suffix, producing `<name>-a1b2c3d4`
instead of the name asked for. This module pins it to `false` because external consumers
reference roles by literal name — the S3 backend's `assume_role` block names
`TerraformExecutionRole`, and so will Jenkins' Pod Identity association.

`role_name` bypasses the naming factory for exactly that case. Without it the factory emits
its own convention, e.g. `mum-rl-terraform-execution-rfp-builder-dev`, which is right for a
role nothing external names.

## Inline vs managed policy

`managed_policy_arns` attaches existing policies. `policy_statements` is rendered as an
**inline** role policy rather than a customer-managed one: the inline limit is 10,240
characters against 6,144 for a managed policy, so a generated policy that outgrows the
managed limit still fits. A non-empty map turns the inline policy on; an empty map creates
no policy at all. `principals` / `not_principals` are not exposed, because principals in an
inline policy are meaningless.

## `create = false`

Creates no IAM resources and returns `null` from `iam_role_arn`, `iam_role_name` and
`iam_role_unique_id`. It does **not** make the module inert: `module.resource_naming` is
instantiated unconditionally from `locals.tf`, so a `null_resource` and a `random_string`
are still planned.

## Verification outputs

`trust_policy_permissions` and `policy_statements` are not part of `modules/iam`'s output
convention. Both are handed to the upstream submodule, which renders them into an
`aws_iam_policy_document` internally, so without these outputs there is no way to assert on
the trust policy or the inline policy short of an apply. They expose the locals and the
input, not a rendered document, so `terraform console` evaluates them with no credentials
and no provider call.

## Example

Roles declared as data and iterated, which is the shape `terraform/projects/base-infra`
uses:

```hcl
module "iam_roles" {
  source   = "../../modules/iam-role"
  for_each = var.iam_roles

  entity      = var.entity
  project     = var.project
  env         = var.env
  region      = var.region
  owner       = var.owner
  name_prefix = coalesce(each.value.name_prefix, each.key)

  additional_tags = var.additional_tags

  role_name            = each.value.role_name
  description          = each.value.description
  path                 = each.value.path
  max_session_duration = each.value.max_session_duration
  require_mfa          = each.value.require_mfa

  trust               = each.value.trust
  managed_policy_arns = each.value.managed_policy_arns
  policy_statements   = each.value.policy_statements

  permissions_boundary_arn = local.permission_boundary_arn
}
```

A single role assumed by an IAM user, with MFA and a permissions boundary:

```hcl
module "terraform_execution" {
  source = "../../modules/iam-role"

  entity = "negd"
  env    = "dev"
  region = "ap-south-1"
  owner  = "platform-team"

  role_name   = "TerraformExecutionRole"
  description = "Scoped execution role for the base-infra estate"

  permissions_boundary_arn = local.permission_boundary_arn
  managed_policy_arns      = ["arn:aws:iam::aws:policy/AmazonEC2FullAccess"]

  require_mfa = true
  mfa_max_age = 1800

  trust = {
    aws_principals = ["arn:aws:iam::000000000000:user/owner@example.com"]
  }

  policy_statements = {
    ReadTerraformState = {
      actions   = ["s3:GetObject", "s3:PutObject"]
      resources = ["arn:aws:s3:::example-state-bucket/*"]
    }
  }
}
```

A role for an EKS workload, using Pod Identity. Note the condition: `trust = { eks_pod_identity
= true }` alone would be assumable from any cluster in the account.

```hcl
module "jenkins_agent" {
  source = "../../modules/iam-role"

  entity = "negd"
  env    = "dev"
  region = "ap-south-1"
  owner  = "platform-team"

  name_prefix              = "jenkins-agent"
  permissions_boundary_arn = local.permission_boundary_arn

  trust = {
    eks_pod_identity = true
    service_principal_conditions = [
      {
        test     = "ArnLike"
        variable = "aws:SourceArn"
        values   = ["arn:aws:eks:ap-south-1:000000000000:podidentityassociation/my-cluster/*"]
      },
      {
        test     = "StringEquals"
        variable = "aws:SourceAccount"
        values   = ["000000000000"]
      },
    ]
  }

  policy_statements = {
    PullImages = {
      actions   = ["ecr:GetAuthorizationToken", "ecr:BatchGetImage"]
      resources = ["*"]
    }
  }
}
```
