module "resource_naming" {
  source = "../naming"
  config = {
    entity      = var.entity
    project     = var.project
    env         = var.env
    region      = var.region
    service     = "iam_role"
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

  # Two conditions, not one. Bool aws:MultiFactorAuthPresent fails closed when the
  # key is absent, which is right -- but on its own it is satisfied by any session
  # derived from sts:GetSessionToken, valid for up to 36 hours. The age bound is
  # what makes "MFA required" mean a fresh challenge rather than a recent one.
  mfa_condition = var.require_mfa ? [
    {
      test     = "Bool"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    },
    {
      test     = "NumericLessThan"
      variable = "aws:MultiFactorAuthAge"
      values   = [tostring(var.mfa_max_age)]
    },
  ] : []

  external_id_condition = length(var.trust.external_ids) > 0 ? [{
    test     = "StringEquals"
    variable = "sts:ExternalId"
    values   = var.trust.external_ids
  }] : []

  source_ip_condition = length(var.trust.source_ip_cidrs) > 0 ? [{
    test     = "IpAddress"
    variable = "aws:SourceIp"
    values   = var.trust.source_ip_cidrs
  }] : []

  aws_conditions = concat(local.mfa_condition, local.external_id_condition, local.source_ip_condition)

  # eks_pod_identity is sugar for one service principal. Pod Identity needs
  # sts:TagSession alongside sts:AssumeRole, which every statement here grants.
  service_principals = distinct(concat(
    var.trust.service_principals,
    var.trust.eks_pod_identity ? ["pods.eks.amazonaws.com"] : []
  ))

  aws_trust = length(var.trust.aws_principals) > 0 ? {
    AllowAwsPrincipals = {
      effect     = "Allow"
      actions    = ["sts:AssumeRole", "sts:TagSession"]
      principals = [{ type = "AWS", identifiers = var.trust.aws_principals }]
      condition  = length(local.aws_conditions) > 0 ? local.aws_conditions : null
    }
  } : {}

  # ONE statement covers every service principal, so ONE set of conditions covers
  # them all. That is deliberate and sufficient: nothing in this estate needs a
  # different condition per service principal, and a per-principal condition map
  # would mean one statement per principal and a trust document that grows with it.
  #
  # trust.service_principal_conditions is the only way to condition this statement.
  # source_ip_condition, external_id_condition and mfa_condition are deliberately
  # NOT applied here: aws:SourceIp, sts:ExternalId and aws:MultiFactorAuthPresent
  # are all absent from the request context when an AWS service assumes a role on
  # your behalf, and a condition on an absent key is false, so attaching one would
  # build a service trust nothing can ever satisfy -- clean at validate, clean at
  # plan, clean at apply, broken at runtime. aws:SourceArn and aws:SourceAccount
  # ARE populated on that path, which is why they get a dedicated input.
  #
  # An EMPTY list renders no condition, which trusts the service principal
  # unconditionally. That is the pre-existing behaviour and it is preserved for
  # ec2.amazonaws.com-style principals where there is no source resource to name --
  # but for pods.eks.amazonaws.com it is the confused-deputy hole, so a caller that
  # needs the guard must make sure the list can never arrive empty. See
  # terraform/projects/base-infra/locals.tf for the shape that does that.
  service_trust = length(local.service_principals) > 0 ? {
    AllowServicePrincipals = {
      effect     = "Allow"
      actions    = ["sts:AssumeRole", "sts:TagSession"]
      principals = [{ type = "Service", identifiers = local.service_principals }]
      condition  = length(var.trust.service_principal_conditions) > 0 ? var.trust.service_principal_conditions : null
    }
  } : {}

  # Everything after "oidc-provider/" in the ARN is the provider URL without its
  # scheme, which is exactly the prefix IAM expects on the :sub and :aud keys.
  oidc_trust = {
    for label, cfg in var.trust.oidc_providers :
    "AllowOidc${title(replace(label, "-", ""))}" => {
      effect     = "Allow"
      actions    = ["sts:AssumeRoleWithWebIdentity"]
      principals = [{ type = "Federated", identifiers = [cfg.provider_arn] }]
      condition = [
        {
          test     = "StringEquals"
          variable = "${replace(cfg.provider_arn, "/^arn:[^:]*:iam::[0-9]{12}:oidc-provider\\//", "")}:aud"
          values   = ["sts.amazonaws.com"]
        },
        {
          test     = "StringLike"
          variable = "${replace(cfg.provider_arn, "/^arn:[^:]*:iam::[0-9]{12}:oidc-provider\\//", "")}:sub"
          values   = [for sa in cfg.namespace_service_accounts : "system:serviceaccount:${sa}"]
        },
      ]
    }
  }

  trust_policy_permissions = merge(local.aws_trust, local.service_trust, local.oidc_trust)
}
