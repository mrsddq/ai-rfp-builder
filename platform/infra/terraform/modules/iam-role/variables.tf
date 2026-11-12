variable "entity" {
  description = "Owning entity. Must be one of the values in terraform/modules/naming/entities.json."
  type        = string
  default     = "ai-solutions"
}

variable "project" {
  description = "Project name"
  type        = string
  default     = "rfp-builder"
}

variable "env" {
  description = "Environment. Drives the generated name and the tag set only."
  type        = string
  validation {
    condition     = can(regex("^(dev|dev1|uat|prod|dr)$", var.env))
    error_message = "env must be one of: dev, dev1, uat, prod, dr"
  }
}

variable "region" {
  description = "AWS region. Feeds the naming factory's region short code."
  type        = string
}

variable "name_prefix" {
  description = "Extra name segment handed to the naming factory, so one caller can create many distinctly named roles."
  type        = string
  default     = null
}

variable "owner" {
  description = "Owner tag value"
  type        = string
}

variable "additional_tags" {
  description = "Additional tags merged over the naming factory's defaults"
  type        = map(string)
  default     = {}
}

variable "create" {
  description = "Master switch. false creates no IAM resources and every role output is null. It does not make the module inert: module.resource_naming is instantiated unconditionally, so a null_resource is still planned."
  type        = bool
  default     = true
}

variable "role_name" {
  description = "Exact role name, bypassing the naming factory. Needed when an external consumer references the role by literal name."
  type        = string
  default     = null

  validation {
    condition     = var.role_name == null || can(regex("^[\\w+=,.@-]{1,64}$", var.role_name))
    error_message = "role_name must be 1-64 characters of the IAM role name character class [\\w+=,.@-]."
  }
}

variable "description" {
  description = "IAM role description"
  type        = string
  default     = null
}

variable "path" {
  description = "IAM path for the role"
  type        = string
  default     = "/"

  validation {
    condition     = startswith(var.path, "/") && endswith(var.path, "/")
    error_message = "path must begin and end with a forward slash."
  }
}

variable "max_session_duration" {
  description = "Maximum seconds a session assumed through this role may last."
  type        = number
  default     = 3600

  validation {
    condition     = var.max_session_duration >= 3600 && var.max_session_duration <= 43200
    error_message = "max_session_duration must be between 3600 and 43200 seconds."
  }
}

variable "permissions_boundary_arn" {
  description = "ARN of the permissions boundary policy to attach. null only for roles that genuinely must not be bounded."
  type        = string
  default     = null

  validation {
    condition     = var.permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::\\d{12}:policy/.+$", var.permissions_boundary_arn))
    error_message = "permissions_boundary_arn must be an IAM customer-managed policy ARN."
  }
}

variable "managed_policy_arns" {
  description = "Managed or customer-managed policy ARNs to attach to the role."
  type        = list(string)
  default     = []
}

variable "trust" {
  description = <<-EOT
    Who may assume this role. Every field is optional but at least one must be populated.
      aws_principals     - IAM user/role ARNs or account ids (sts:AssumeRole)
      service_principals - AWS service principals, e.g. "ec2.amazonaws.com"
      eks_pod_identity   - true appends "pods.eks.amazonaws.com" to service_principals
      oidc_providers      - map of label => { provider_arn, namespace_service_accounts }
                            for sts:AssumeRoleWithWebIdentity ("<namespace>:<sa>" entries)
      external_ids       - sts:ExternalId values required on the AWS-principal statement
      source_ip_cidrs    - aws:SourceIp allow-list, applied to the AWS-principal
                           statement ONLY. aws:SourceIp is not populated for calls
                           an AWS service makes on your behalf, so applying it to
                           the service-principal statement would produce a trust
                           that can never be satisfied -- and it would validate,
                           plan and apply cleanly on the way to failing.
      service_principal_conditions
                         - conditions attached to the ONE service-principal
                           statement, in the same { test, variable, values } shape
                           policy_statements uses. This is where a confused-deputy
                           guard goes: without it, "eks_pod_identity = true" trusts
                           pods.eks.amazonaws.com unconditionally, so ANY Pod
                           Identity association in ANY cluster in the account can
                           map any service account onto this role. AWS's documented
                           guard is aws:SourceArn (+ aws:SourceAccount). Empty means
                           no condition, which is the pre-existing behaviour and is
                           unrestricted -- a caller that needs the guard must supply
                           it and must not let the list degrade to empty.
  EOT
  type = object({
    aws_principals     = optional(list(string), [])
    service_principals = optional(list(string), [])
    eks_pod_identity   = optional(bool, false)
    external_ids       = optional(list(string), [])
    source_ip_cidrs    = optional(list(string), [])
    oidc_providers = optional(map(object({
      provider_arn               = string
      namespace_service_accounts = list(string)
    })), {})
    service_principal_conditions = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })), [])
  })

  validation {
    condition = anytrue([
      length(var.trust.aws_principals) > 0,
      length(var.trust.service_principals) > 0,
      var.trust.eks_pod_identity,
      length(var.trust.oidc_providers) > 0,
    ])
    error_message = "trust must populate at least one of aws_principals, service_principals, eks_pod_identity or oidc_providers. A role with no trust policy cannot be assumed by anything."
  }

  # Same class of mistake as require_mfa without aws_principals: a condition with
  # no statement to attach to is silently discarded, and the caller believes the
  # trust is restricted when it is not.
  validation {
    condition = length(var.trust.service_principal_conditions) == 0 || anytrue([
      length(var.trust.service_principals) > 0,
      var.trust.eks_pod_identity,
    ])
    error_message = "trust.service_principal_conditions needs a service principal: the condition attaches to the service-principal statement, which is not rendered when service_principals is empty and eks_pod_identity is false."
  }

  # IAM rejects an empty condition value array with MalformedPolicyDocument, so an
  # entry with values = [] is an apply-time failure and not a restriction. Caught
  # here rather than left to AWS, because the failure lands mid-apply.
  validation {
    condition     = alltrue([for c in var.trust.service_principal_conditions : length(c.values) > 0])
    error_message = "every trust.service_principal_conditions entry needs a non-empty values list; IAM rejects an empty condition value array."
  }
}

variable "policy_statements" {
  description = "Inline policy statements keyed by Sid. Attached as an inline role policy (10,240-char limit) rather than a managed policy (6,144), so a generated policy that outgrows the managed limit still fits. Empty map means no inline policy."
  type = map(object({
    sid           = optional(string)
    effect        = optional(string, "Allow")
    actions       = optional(list(string))
    not_actions   = optional(list(string))
    resources     = optional(list(string), ["*"])
    not_resources = optional(list(string))
    condition = optional(list(object({
      test     = string
      variable = string
      values   = list(string)
    })))
  }))
  default = {}
}

variable "require_mfa" {
  description = "Adds aws:MultiFactorAuthPresent = true and aws:MultiFactorAuthAge < mfa_max_age to the AWS-principal trust statement."
  type        = bool
  default     = false

  validation {
    condition     = !var.require_mfa || length(var.trust.aws_principals) > 0
    error_message = "require_mfa has no effect without trust.aws_principals: the MFA condition is only attached to the AWS-principal trust statement."
  }
}

variable "mfa_max_age" {
  description = "Seconds since the MFA challenge, above which the trust no longer matches. Only used when require_mfa is true. aws:MultiFactorAuthPresent alone is satisfied by any session derived from sts:GetSessionToken, which an IAM user with long-lived keys can mint for up to 36 hours."
  type        = number
  default     = 3600

  validation {
    condition     = var.mfa_max_age >= 300 && var.mfa_max_age <= 43200
    error_message = "mfa_max_age must be between 300 and 43200 seconds."
  }
}
