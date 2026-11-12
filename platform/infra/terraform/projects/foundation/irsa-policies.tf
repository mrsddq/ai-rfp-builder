# IAM Policies for IRSA Roles
# See IRSA-ROLES.md for full documentation

# 1. External Secrets Operator Policy
data "aws_iam_policy_document" "external_secrets" {
  statement {
    sid    = "SecretsManagerReadAccess"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret"
    ]
    resources = [
      "arn:aws:secretsmanager:ap-south-1:*:secret:mum-secrets-*-rfp-builder-*",
      "arn:aws:secretsmanager:ap-south-2:*:secret:mum-secrets-*-rfp-builder-*"
    ]
  }

  statement {
    sid    = "KMSDecryptForSecrets"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/entity"
      values   = [var.entity]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/project"
      values   = [var.project]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }
}

resource "aws_iam_policy" "external_secrets" {
  name        = "${var.entity}-${var.project}-${var.env}-external-secrets-policy"
  description = "Policy for External Secrets Operator to read Secrets Manager"
  policy      = data.aws_iam_policy_document.external_secrets.json

  tags = merge(local.tags, {
    component = "external-secrets-operator"
  })
}

# 2. KServe Model Storage Policy
# [UPDATED PER OPUS REVIEW] RFPB-196 Phase 0 Task 1: module.s3["system"] is the Terraform
# state bucket, not a model bucket -- granting S3 read there was wrong. Gemma4's models live
# in module.s3_mlops (mlops-bucket.tf, mum-s3-mlops-rfp-builder-dev), added in an earlier
# Phase 0 change. module.s3["system"] access is left in place (existing behavior, not
# removed) and module.s3_mlops access is added alongside it, both scoped to models/*. The
# local below guards module.s3_mlops[0] indexing: that module is count-gated on
# var.create_mlops_bucket (default false), so envs that don't create the bucket get an empty
# resource list instead of an out-of-range index at plan time.
locals {
  kserve_mlops_bucket_resources = var.create_mlops_bucket ? [
    module.s3_mlops[0].s3_bucket_arn,
    "${module.s3_mlops[0].s3_bucket_arn}/models/*"
  ] : []
}

data "aws_iam_policy_document" "kserve_models" {
  statement {
    sid    = "S3ModelBucketAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]
    # [UPDATED PER OPUS REVIEW] added module.s3_mlops (models/*) alongside the pre-existing
    # module.s3["system"] (models/*) grant -- see local.kserve_mlops_bucket_resources above.
    resources = concat(
      [
        module.s3["system"].s3_bucket_arn,
        "${module.s3["system"].s3_bucket_arn}/models/*"
      ],
      local.kserve_mlops_bucket_resources
    )
  }

  statement {
    sid    = "KMSDecryptForS3"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey"
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/entity"
      values   = ["mlops"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/project"
      values   = ["rfp-builder"]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }
}

resource "aws_iam_policy" "kserve_models" {
  name        = "${var.entity}-${var.project}-${var.env}-kserve-models-policy"
  description = "Policy for KServe to read model artifacts from S3"
  policy      = data.aws_iam_policy_document.kserve_models.json

  tags = merge(local.tags, {
    component = "kserve-inference"
  })
}

# 3. MLflow Artifact Storage Policy
data "aws_iam_policy_document" "mlflow_artifacts" {
  statement {
    sid    = "S3ArtifactBucketAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]
    resources = [
      module.s3["system"].s3_bucket_arn,
      "${module.s3["system"].s3_bucket_arn}/mlflow/*"
    ]
  }

  statement {
    sid    = "KMSForS3"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:GenerateDataKey"
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/entity"
      values   = [var.entity]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:ResourceTag/project"
      values   = [var.project]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }
}

resource "aws_iam_policy" "mlflow_artifacts" {
  name        = "${var.entity}-${var.project}-${var.env}-mlflow-artifacts-policy"
  description = "Policy for MLflow to read/write artifacts in S3"
  policy      = data.aws_iam_policy_document.mlflow_artifacts.json

  tags = merge(local.tags, {
    component = "mlflow"
  })
}

# 4. Cert-Manager Route53 DNS01 Policy
data "aws_iam_policy_document" "cert_manager" {
  statement {
    sid    = "Route53ChangeRecords"
    effect = "Allow"
    actions = [
      "route53:GetChange",
      "route53:ChangeResourceRecordSets",
      "route53:ListResourceRecordSets"
    ]
    resources = [
      "arn:aws:route53:::hostedzone/*",
      "arn:aws:route53:::change/*"
    ]
  }

  statement {
    sid    = "Route53ListHostedZones"
    effect = "Allow"
    actions = [
      "route53:ListHostedZones",
      "route53:ListHostedZonesByName"
    ]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "cert_manager" {
  name        = "${var.entity}-${var.project}-${var.env}-cert-manager-policy"
  description = "Policy for cert-manager Route53 DNS01 challenge"
  policy      = data.aws_iam_policy_document.cert_manager.json

  tags = merge(local.tags, {
    component = "cert-manager"
  })
}

# 4. Jenkins Controller Policy
# Controller runs in-cluster and schedules pods via Kubernetes API (RBAC-based).
# EKS API access intentionally omitted - cluster access is via in-cluster RBAC, not AWS EKS API.
data "aws_iam_policy_document" "jenkins_controller" {
  statement {
    sid       = "STSGetCallerIdentity"
    effect    = "Allow"
    actions   = ["sts:GetCallerIdentity"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "jenkins_controller" {
  name        = "${var.entity}-${var.project}-${var.env}-jenkins-controller-policy"
  description = "Policy for Jenkins controller - schedules pods via in-cluster K8s RBAC"
  policy      = data.aws_iam_policy_document.jenkins_controller.json

  tags = merge(local.tags, {
    component = "jenkins-controller"
  })
}

# 5. Jenkins Agent Policy
# Agents run builds: push/pull ECR images, store artifacts in S3, decrypt with KMS.
# EKS API access intentionally omitted - cluster access is via in-cluster RBAC, not AWS EKS API.
# CloudWatch Logs omitted - logs shipped via Loki; Jenkins build logs stored in Jenkins.
data "aws_iam_policy_document" "jenkins_agent" {
  # ECR GetAuthorizationToken (account-level, must be Resource: "*")
  statement {
    sid       = "ECRGetAuthToken"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }

  # ECR Push/Pull on project repositories (scoped to actual ECR repos)
  statement {
    sid    = "ECRPushPullProjectRepos"
    effect = "Allow"
    actions = [
      "ecr:BatchGetImage",
      "ecr:BatchCheckLayerAvailability",
      "ecr:CompleteLayerUpload",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:PutImage",
      "ecr:UploadLayerPart",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:ListImages"
    ]
    resources = [for k, m in module.ecr : m.repository_arn]
  }

  # S3 bucket-level access (ListBucket, GetBucketLocation) on system bucket
  statement {
    sid    = "S3SystemBucketAccess"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation"
    ]
    resources = [module.s3["system"].s3_bucket_arn]
  }

  # S3 object-level access (Get/Put/Delete) on jenkins/ and artifacts/ prefixes
  statement {
    sid    = "S3ArtifactObjectAccess"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject"
    ]
    resources = [
      "${module.s3["system"].s3_bucket_arn}/jenkins/*",
      "${module.s3["system"].s3_bucket_arn}/artifacts/*"
    ]
  }

  # KMS Decrypt/GenerateDataKey for S3 encryption (scoped to S3 KMS key)
  statement {
    sid    = "KMSDecryptForS3"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
      "kms:DescribeKey"
    ]
    resources = [module.kms["s3"].key_arn]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }

  # STS GetCallerIdentity
  statement {
    sid       = "STSGetCallerIdentity"
    effect    = "Allow"
    actions   = ["sts:GetCallerIdentity"]
    resources = ["*"]
  }
}

resource "aws_iam_policy" "jenkins_agent" {
  name        = "${var.entity}-${var.project}-${var.env}-jenkins-agent-policy"
  description = "Policy for Jenkins agents to push/pull ECR images and access S3 artifacts"
  policy      = data.aws_iam_policy_document.jenkins_agent.json

  tags = merge(local.tags, {
    component = "jenkins-agent"
  })
}

# 6. AWS Load Balancer Controller Policy (TargetGroupBinding-only)
# The ALB, target group, listener and rules are all Terraform's (RFPB-172 D4) - the controller's
# only in-cluster job is to keep pod IPs registered against the target group Terraform owns, via
# the TargetGroupBinding CRD. Every action below must also be covered by the account permissions
# boundary (aisol-negd-rfpb-permission-boundary, an allow-list attached to every IRSA role via
# local.permissions_boundary_arn) - see scripts/security/iam-access/EKS-N-AWS-ACCESS-SCOPES.md.
# Deliberately OMITTED (say why, do not add without raising it first):
#   - Create*/Delete* on LoadBalancer, TargetGroup, Listener, Rule - Terraform owns those.
#   - acm:*, wafv2:*/waf*, shield:*, cognito-idp:* - not the controller's job here, and acm:* is
#     outside the permissions boundary entirely.
#   - ec2:AuthorizeSecurityGroupIngress / RevokeSecurityGroupIngress - Terraform owns the node-SG
#     rule (T033). Add only if verification proves the controller needs it.
data "aws_iam_policy_document" "alb_controller" {
  # Read-only Describe* across ELB and EC2 (network interfaces, instances, subnets, security
  # groups, VPCs) that the controller needs to reconcile TargetGroupBinding state.
  statement {
    sid    = "ELBAndEC2DescribeForTargetGroupBinding"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:Describe*",
      "ec2:Describe*"
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }

  # The only mutating actions the controller performs against a target group it does not own:
  # register/deregister pod IPs, keep target group attributes/tags in sync. Scoped to THIS
  # env's target group only - the naming module (../modules/naming) deterministically names
  # every target group it creates "<region-shortcode>-tg-rfp-builder-<env>" (mum-* in
  # ap-south-1, hyd-* in ap-south-2; see modules/naming/regions.json), with randomise = false,
  # so the name is exact and predictable. Without this scoping the role could DeregisterTargets
  # against the owner's pre-existing, unrelated internet-facing NGINX NLB target groups (U-6
  # leaves that NLB in place) - and, since every env shares one account, against another env's.
  statement {
    sid    = "TargetGroupBindingWrite"
    effect = "Allow"
    actions = [
      "elasticloadbalancing:RegisterTargets",
      "elasticloadbalancing:DeregisterTargets",
      "elasticloadbalancing:ModifyTargetGroupAttributes",
      "elasticloadbalancing:AddTags"
    ]
    # Scoped to THIS env's target groups, not the project's. Every env lives in the same
    # account today, so "mum-tg-rfp-builder-*" would let dev1's controller DeregisterTargets
    # against mum-tg-rfp-builder-prod — one stale ARN in a TargetGroupBinding, or one
    # workspace mix-up, and the controller drains prod's NGINX pods out of prod's edge.
    resources = [
      # No wildcard on the env segment either: "…-dev*" would match "…-dev1".
      "arn:aws:elasticloadbalancing:*:*:targetgroup/mum-tg-rfp-builder-${var.env}/*",
      "arn:aws:elasticloadbalancing:*:*:targetgroup/hyd-tg-rfp-builder-${var.env}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = ["ap-south-1", "ap-south-2"]
    }
  }

  # NOTE: no iam:CreateServiceLinkedRole statement here. Verified live on this account
  # (aws iam get-role --role-name AWSServiceRoleForElasticLoadBalancing, created 2025-07-23,
  # predates this branch) that AWSServiceRoleForElasticLoadBalancing already exists - the NLB
  # running since 2026-08-17 depends on it. The grant would be dead weight; add it back only if
  # a future account/region genuinely lacks the service-linked role.
}

resource "aws_iam_policy" "alb_controller" {
  name        = "${var.entity}-${var.project}-${var.env}-alb-controller-policy"
  description = "Least-privilege policy for AWS Load Balancer Controller - TargetGroupBinding only, ALB/TG/Listener/Rule stay Terraform-owned"
  policy      = data.aws_iam_policy_document.alb_controller.json

  tags = merge(local.tags, {
    component = "alb-controller"
  })
}
