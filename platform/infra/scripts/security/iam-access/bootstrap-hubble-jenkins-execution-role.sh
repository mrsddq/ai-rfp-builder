#!/usr/bin/env bash
#
# bootstrap-hubble-jenkins-execution-role.sh
#
# RFPB-89 — ad-hoc, out-of-band bootstrap. NOT Terraform.
#
# WHY THIS IS A SCRIPT AND NOT A TERRAFORM RESOURCE. foundation's dev1 Jenkins
# IRSA roles (jenkins_controller_role / jenkins_agent_role, terraform/projects/
# foundation/main.tf's module "iam_irsa") were created WITH zero IAM write
# permissions -- they can run kubectl/helm-shaped applies but cannot
# self-apply the foundation project itself, because foundation's own IAM
# resources are IAM resources. There is no principal in account 000000000000
# yet that can run `terraform apply` against foundation. This script creates
# that principal via the AWS CLI, using whatever human/SSO credentials the
# operator already has (profile hubble-dev, AdministratorAccess), so it does
# not depend on the chicken-and-egg it is meant to break.
#
# WHAT IT MIRRORS. terraform/projects/base-infra/vars/dev.tfvars's
# `jenkins-execution` entry (role_name = "JenkinsExecutionRole", account
# 000000000000/negd) plus the IAM/STS statements merged onto it in
# terraform/projects/base-infra/locals.tf (`terraform_execution_iam_statements`,
# `shared_execution_service_statements`) is the ENTIRE permission set given to
# negd's Jenkins execution role: 7 AWS managed policies + 19 inline statements
# (8 service-level, 11 IAM/STS). This script reproduces that exact set for
# hubble/000000000000 -- same actions, same conditions, same managed policy
# ARNs -- with only the account ID, region and OIDC trust changed. Do not add
# actions here without adding them to the source-of-truth tfvars/locals.tf
# first: the two must stay in step, or a future foundation self-apply will
# find this role narrower (or wider) than what Terraform expects to manage.
#
# WHY OIDC AND NOT POD IDENTITY. negd's JenkinsExecutionRole trusts
# pods.eks.amazonaws.com (EKS Pod Identity). hubble/dev1's jenkins-controller
# and jenkins-agent IRSA roles (foundation/vars/dev1.tfvars's irsa_roles map)
# both use OIDC federation instead -- that is the trust mechanism already live
# for every other dev1 IRSA role, so this role matches it rather than
# introducing a second mechanism. It trusts the SAME two service accounts
# those two roles are scoped to: platform-system:jenkins (controller) and
# platform-system:jenkins-agent (agent), so either pod can assume it.
#
# WHAT THIS SCRIPT DELIBERATELY DOES NOT DO:
#   - Does not create the OIDC provider. It is already registered (see
#     terraform/projects/foundation/vars/dev1.tfvars, oidc_provider_arn) --
#     this script only verifies it, and aborts if it is missing.
#   - Does not create the permissions boundary policy
#     (aisol-negd-rfpb-permission-boundary). scp-region-deny.json's
#     DenyRoleCreationWithoutBoundary statement requires every role in this
#     account to carry it, and foundation/main.tf's jenkins-controller /
#     jenkins-agent roles already reference the same ARN successfully, so it
#     must already exist in 000000000000. This script only verifies it, and
#     aborts if it is missing.
#   - Does not touch account 000000000000 (negd) or the real
#     JenkinsExecutionRole there.
#
# Convention: scripts/security/iam-access/EKS-N-AWS-ACCESS-SCOPES.md (target
# account 000000000000, profile hubble-dev, direct SSO auth, no env -u
# workaround needed -- that workaround is for org-account only).
#
set -euo pipefail

# ---------------------------------------------------------------------------
# 0. Configuration
# ---------------------------------------------------------------------------
ACCOUNT_ID="000000000000"
REGION="ap-south-1"
AWS_PROFILE_NAME="${AWS_PROFILE:-hubble-dev}"

ROLE_NAME="JenkinsExecutionRole"
ROLE_PATH="/"
ROLE_DESCRIPTION="Terraform execution role for dev1 CI, ad-hoc bootstrap (RFPB-89). Mirrors negd's JenkinsExecutionRole (base-infra) permission set. Unblocks foundation self-apply on hubble/000000000000. NOT managed by Terraform."
MAX_SESSION_DURATION=3600
INLINE_POLICY_NAME="jenkins-execution-inline"

# Already-registered OIDC provider for the hubble/dev1 EKS cluster.
# Source: terraform/projects/foundation/vars/dev1.tfvars (oidc_provider_arn).
OIDC_PROVIDER_ARN="arn:aws:iam::000000000000:oidc-provider/oidc.eks.ap-south-1.amazonaws.com/id/49B0E6BFD78B8DBA4CAEEE0215EF138E"
OIDC_PROVIDER_URL="${OIDC_PROVIDER_ARN#*oidc-provider/}"

# Same two service accounts foundation/vars/dev1.tfvars' irsa_roles map scopes
# the jenkins-controller / jenkins-agent IRSA roles to.
JENKINS_SERVICE_ACCOUNTS=(
  "platform-system:jenkins"
  "platform-system:jenkins-agent"
)

# Required by scp-region-deny.json's DenyRoleCreationWithoutBoundary. Must
# already exist in this account -- see the header comment above.
PERMISSIONS_BOUNDARY_ARN="arn:aws:iam::${ACCOUNT_ID}:policy/aisol-negd-rfpb-permission-boundary"

# Tags. entity/project/env match terraform/modules/naming's tag set
# (terraform/projects/foundation/vars/base.tfvars: entity=ai-solutions,
# project=rfp-builder, owner=meity-mlops-team) so aws:ResourceTag/project
# conditions below line up with the estate Terraform itself tags. managedBy is
# "manual-bootstrap", not "terraform" -- this role is explicitly NOT
# Terraform-managed, and a future foundation apply must not assume it is.
TAG_ENTITY="ai-solutions"
TAG_PROJECT="rfp-builder"
TAG_ENV="dev1"
TAG_OWNER="meity-mlops-team"
TAG_MANAGED_BY="manual-bootstrap"

DRY_RUN="${DRY_RUN:-false}"

AWS=(aws --profile "${AWS_PROFILE_NAME}" --region "${REGION}")

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

log() { printf '==> %s\n' "$1"; }

run() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

# ---------------------------------------------------------------------------
# 1. Preflight -- confirm we are operating against 000000000000, not negd.
# ---------------------------------------------------------------------------
log "Step 1/8: preflight -- verifying profile '${AWS_PROFILE_NAME}' targets account ${ACCOUNT_ID}"

if ! command -v aws >/dev/null 2>&1; then
  echo "ERROR: aws CLI not found on PATH." >&2
  exit 1
fi

CALLER_ACCOUNT="$("${AWS[@]}" sts get-caller-identity --query 'Account' --output text)"
if [[ "${CALLER_ACCOUNT}" != "${ACCOUNT_ID}" ]]; then
  echo "ERROR: profile '${AWS_PROFILE_NAME}' resolves to account ${CALLER_ACCOUNT}, expected ${ACCOUNT_ID} (hubble/dev1)." >&2
  echo "        Refusing to continue -- this script must never run against negd (000000000000)." >&2
  exit 1
fi
log "Confirmed: profile '${AWS_PROFILE_NAME}' -> account ${CALLER_ACCOUNT}"

# ---------------------------------------------------------------------------
# 2. Verify the OIDC provider is already registered. Do not create it.
# ---------------------------------------------------------------------------
log "Step 2/8: verifying OIDC provider is already registered"

if ! "${AWS[@]}" iam get-open-id-connect-provider --open-id-connect-provider-arn "${OIDC_PROVIDER_ARN}" >/dev/null 2>&1; then
  echo "ERROR: OIDC provider ${OIDC_PROVIDER_ARN} not found in account ${ACCOUNT_ID}." >&2
  echo "        This script does not create OIDC providers -- it is expected to already exist" >&2
  echo "        (see terraform/projects/foundation/vars/dev1.tfvars). Aborting." >&2
  exit 1
fi
log "Confirmed: OIDC provider ${OIDC_PROVIDER_ARN} exists"

# ---------------------------------------------------------------------------
# 3. Verify the permissions boundary policy is already in place.
# ---------------------------------------------------------------------------
log "Step 3/8: verifying permissions boundary policy is already in place"

if ! "${AWS[@]}" iam get-policy --policy-arn "${PERMISSIONS_BOUNDARY_ARN}" >/dev/null 2>&1; then
  echo "ERROR: permissions boundary ${PERMISSIONS_BOUNDARY_ARN} not found in account ${ACCOUNT_ID}." >&2
  echo "        scp-region-deny.json denies iam:CreateRole/AttachRolePolicy without this boundary attached." >&2
  echo "        This script does not create the boundary policy -- it is expected to already exist" >&2
  echo "        (foundation's jenkins-controller/jenkins-agent roles already reference it). Aborting." >&2
  exit 1
fi
log "Confirmed: permissions boundary ${PERMISSIONS_BOUNDARY_ARN} exists"

# ---------------------------------------------------------------------------
# 4. Build the trust policy: OIDC federation, scoped to the two Jenkins SAs.
# ---------------------------------------------------------------------------
log "Step 4/8: building trust policy document"

SUB_VALUES_JSON=""
for sa in "${JENKINS_SERVICE_ACCOUNTS[@]}"; do
  SUB_VALUES_JSON+="\"system:serviceaccount:${sa}\","
done
SUB_VALUES_JSON="[${SUB_VALUES_JSON%,}]"

TRUST_POLICY_FILE="${TMP_DIR}/trust-policy.json"
cat >"${TRUST_POLICY_FILE}" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowOidcJenkins",
      "Effect": "Allow",
      "Principal": {
        "Federated": "${OIDC_PROVIDER_ARN}"
      },
      "Action": "sts:AssumeRoleWithWebIdentity",
      "Condition": {
        "StringEquals": {
          "${OIDC_PROVIDER_URL}:aud": "sts.amazonaws.com"
        },
        "StringLike": {
          "${OIDC_PROVIDER_URL}:sub": ${SUB_VALUES_JSON}
        }
      }
    }
  ]
}
EOF

# ---------------------------------------------------------------------------
# 5. Build the inline policy: 8 service-level + 11 IAM/STS statements, exactly
#    mirroring JenkinsExecutionRole (base-infra/vars/dev.tfvars +
#    base-infra/locals.tf's terraform_execution_iam_statements /
#    shared_execution_service_statements).
# ---------------------------------------------------------------------------
log "Step 5/8: building inline policy document (19 statements)"

INLINE_POLICY_FILE="${TMP_DIR}/inline-policy.json"
cat >"${INLINE_POLICY_FILE}" <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "EksAdministration",
      "Effect": "Allow",
      "Action": ["eks:*"],
      "Resource": "*"
    },
    {
      "Sid": "KmsCreateAndUse",
      "Effect": "Allow",
      "Action": [
        "kms:CreateAlias", "kms:CreateKey", "kms:Decrypt", "kms:DeleteAlias",
        "kms:Describe*", "kms:Encrypt", "kms:EnableKey", "kms:EnableKeyRotation",
        "kms:GenerateDataKey", "kms:GenerateDataKeyWithoutPlaintext",
        "kms:Get*", "kms:List*", "kms:ReEncryptFrom", "kms:ReEncryptTo",
        "kms:TagResource", "kms:UntagResource", "kms:UpdateAlias",
        "kms:UpdateKeyDescription"
      ],
      "Resource": "*"
    },
    {
      "Sid": "KmsDestructiveWithinProject",
      "Effect": "Allow",
      "Action": [
        "kms:CancelKeyDeletion", "kms:CreateGrant", "kms:DisableKey",
        "kms:DisableKeyRotation", "kms:PutKeyPolicy", "kms:ReplicateKey",
        "kms:RevokeGrant", "kms:ScheduleKeyDeletion"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:ResourceTag/project": "${TAG_PROJECT}" }
      }
    },
    {
      "Sid": "SsmParameterStore",
      "Effect": "Allow",
      "Action": [
        "ssm:AddTagsToResource", "ssm:DeleteParameter", "ssm:DescribeParameters",
        "ssm:GetParameter", "ssm:GetParameters", "ssm:GetParametersByPath",
        "ssm:ListTagsForResource", "ssm:PutParameter", "ssm:RemoveTagsFromResource"
      ],
      "Resource": "*"
    },
    {
      "Sid": "KarpenterSupportingServices",
      "Effect": "Allow",
      "Action": ["sqs:*", "events:*"],
      "Resource": "*"
    },
    {
      "Sid": "CertificatesAndWaf",
      "Effect": "Allow",
      "Action": ["acm:*", "wafv2:*"],
      "Resource": "*"
    },
    {
      "Sid": "ElasticFileSystem",
      "Effect": "Allow",
      "Action": ["elasticfilesystem:*"],
      "Resource": "*"
    },
    {
      "Sid": "Tagging",
      "Effect": "Allow",
      "Action": ["tag:Get*", "tag:TagResources", "tag:UntagResources"],
      "Resource": "*"
    },
    {
      "Sid": "IamRead",
      "Effect": "Allow",
      "Action": ["iam:Get*", "iam:List*", "iam:SimulatePrincipalPolicy"],
      "Resource": "*"
    },
    {
      "Sid": "IamRoleWriteRequiresBoundary",
      "Effect": "Allow",
      "Action": [
        "iam:AttachRolePolicy", "iam:CreateRole", "iam:DeleteRole",
        "iam:DeleteRolePolicy", "iam:DetachRolePolicy",
        "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy",
        "iam:UpdateAssumeRolePolicy", "iam:UpdateRole", "iam:UpdateRoleDescription"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "iam:PermissionsBoundary": "${PERMISSIONS_BOUNDARY_ARN}" }
      }
    },
    {
      "Sid": "IamRoleTaggingWithinProject",
      "Effect": "Allow",
      "Action": ["iam:TagRole", "iam:UntagRole"],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:ResourceTag/project": "${TAG_PROJECT}" }
      }
    },
    {
      "Sid": "PassRoleToEstateServicesOnly",
      "Effect": "Allow",
      "Action": ["iam:PassRole"],
      "Resource": "arn:aws:iam::${ACCOUNT_ID}:role/*",
      "Condition": {
        "StringEquals": {
          "iam:PassedToService": [
            "ec2.amazonaws.com", "eks.amazonaws.com", "eks-nodegroup.amazonaws.com",
            "elasticfilesystem.amazonaws.com", "monitoring.rds.amazonaws.com",
            "pods.eks.amazonaws.com", "rds.amazonaws.com", "vpc-flow-logs.amazonaws.com"
          ]
        }
      }
    },
    {
      "Sid": "DenyTamperingWithProtectedRoles",
      "Effect": "Deny",
      "Action": [
        "iam:AttachRolePolicy", "iam:DeleteRole", "iam:DeleteRolePermissionsBoundary",
        "iam:DeleteRolePolicy", "iam:DetachRolePolicy", "iam:PassRole",
        "iam:PutRolePermissionsBoundary", "iam:PutRolePolicy", "iam:TagRole",
        "iam:UntagRole", "iam:UpdateAssumeRolePolicy", "iam:UpdateRole",
        "iam:UpdateRoleDescription"
      ],
      "Resource": [
        "arn:aws:iam::${ACCOUNT_ID}:role/OrganizationAccountAccessRole",
        "arn:aws:iam::${ACCOUNT_ID}:role/BoundaryAdminRole",
        "arn:aws:iam::${ACCOUNT_ID}:role/aws-reserved/sso.amazonaws.com/*",
        "arn:aws:iam::${ACCOUNT_ID}:role/aws-service-role/*",
        "arn:aws:iam::${ACCOUNT_ID}:role/stacksets-exec-*"
      ]
    },
    {
      "Sid": "DenyMutatingOwnBoundary",
      "Effect": "Deny",
      "Action": [
        "iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion",
        "iam:SetDefaultPolicyVersion", "iam:TagPolicy", "iam:UntagPolicy"
      ],
      "Resource": ["${PERMISSIONS_BOUNDARY_ARN}"]
    },
    {
      "Sid": "IamInstanceProfileAndOidcLifecycle",
      "Effect": "Allow",
      "Action": [
        "iam:AddRoleToInstanceProfile", "iam:CreateInstanceProfile",
        "iam:CreateOpenIDConnectProvider", "iam:DeleteInstanceProfile",
        "iam:DeleteOpenIDConnectProvider", "iam:RemoveRoleFromInstanceProfile",
        "iam:TagInstanceProfile", "iam:TagOpenIDConnectProvider",
        "iam:UntagInstanceProfile", "iam:UntagOpenIDConnectProvider",
        "iam:UpdateOpenIDConnectProviderThumbprint"
      ],
      "Resource": "*"
    },
    {
      "Sid": "CreateProjectTaggedPolicyOnly",
      "Effect": "Allow",
      "Action": ["iam:CreatePolicy"],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:RequestTag/project": "${TAG_PROJECT}" }
      }
    },
    {
      "Sid": "ManageProjectTaggedPolicyVersionsOnly",
      "Effect": "Allow",
      "Action": [
        "iam:CreatePolicyVersion", "iam:DeletePolicy", "iam:DeletePolicyVersion",
        "iam:SetDefaultPolicyVersion", "iam:TagPolicy", "iam:UntagPolicy"
      ],
      "Resource": "*",
      "Condition": {
        "StringEquals": { "aws:ResourceTag/project": "${TAG_PROJECT}" }
      }
    },
    {
      "Sid": "CreateServiceLinkedRoles",
      "Effect": "Allow",
      "Action": ["iam:CreateServiceLinkedRole"],
      "Resource": "*",
      "Condition": {
        "StringEquals": {
          "iam:AWSServiceName": [
            "eks.amazonaws.com", "eks-nodegroup.amazonaws.com",
            "elasticloadbalancing.amazonaws.com", "spot.amazonaws.com"
          ]
        }
      }
    },
    {
      "Sid": "CallerIdentity",
      "Effect": "Allow",
      "Action": ["sts:GetCallerIdentity"],
      "Resource": "*"
    }
  ]
}
EOF

# ---------------------------------------------------------------------------
# 6. Create the role if absent, else update its trust policy. Idempotent.
# ---------------------------------------------------------------------------
log "Step 6/8: creating or updating role '${ROLE_NAME}'"

if "${AWS[@]}" iam get-role --role-name "${ROLE_NAME}" >/dev/null 2>&1; then
  log "Role '${ROLE_NAME}' already exists -- updating trust policy in place"
  run "${AWS[@]}" iam update-assume-role-policy \
    --role-name "${ROLE_NAME}" \
    --policy-document "file://${TRUST_POLICY_FILE}"
else
  log "Role '${ROLE_NAME}' does not exist -- creating"
  run "${AWS[@]}" iam create-role \
    --role-name "${ROLE_NAME}" \
    --path "${ROLE_PATH}" \
    --description "${ROLE_DESCRIPTION}" \
    --max-session-duration "${MAX_SESSION_DURATION}" \
    --permissions-boundary "${PERMISSIONS_BOUNDARY_ARN}" \
    --assume-role-policy-document "file://${TRUST_POLICY_FILE}" \
    --tags \
      "Key=entity,Value=${TAG_ENTITY}" \
      "Key=project,Value=${TAG_PROJECT}" \
      "Key=env,Value=${TAG_ENV}" \
      "Key=owner,Value=${TAG_OWNER}" \
      "Key=managedBy,Value=${TAG_MANAGED_BY}"
fi

# ---------------------------------------------------------------------------
# 7. Attach the 7 managed policies (idempotent -- only attaches what's
#    missing; never detaches, so a manual out-of-band grant is not clobbered
#    on re-run).
# ---------------------------------------------------------------------------
log "Step 7/8: attaching managed policies"

MANAGED_POLICY_ARNS=(
  "arn:aws:iam::aws:policy/AmazonEC2FullAccess"
  "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryFullAccess"
  "arn:aws:iam::aws:policy/AmazonS3FullAccess"
  "arn:aws:iam::aws:policy/AmazonRDSFullAccess"
  "arn:aws:iam::aws:policy/SecretsManagerReadWrite"
  "arn:aws:iam::aws:policy/CloudWatchFullAccessV2"
  "arn:aws:iam::aws:policy/AmazonRoute53FullAccess"
)

ATTACHED_POLICY_ARNS="$("${AWS[@]}" iam list-attached-role-policies \
  --role-name "${ROLE_NAME}" --query 'AttachedPolicies[].PolicyArn' --output text 2>/dev/null || true)"

for policy_arn in "${MANAGED_POLICY_ARNS[@]}"; do
  if [[ "${ATTACHED_POLICY_ARNS}" == *"${policy_arn}"* ]]; then
    log "Already attached: ${policy_arn}"
  else
    log "Attaching: ${policy_arn}"
    run "${AWS[@]}" iam attach-role-policy --role-name "${ROLE_NAME}" --policy-arn "${policy_arn}"
  fi
done

# ---------------------------------------------------------------------------
# 8. Put the inline policy (put-role-policy is an upsert -- safe to re-run).
# ---------------------------------------------------------------------------
log "Step 8/8: writing inline policy '${INLINE_POLICY_NAME}'"

run "${AWS[@]}" iam put-role-policy \
  --role-name "${ROLE_NAME}" \
  --policy-name "${INLINE_POLICY_NAME}" \
  --policy-document "file://${INLINE_POLICY_FILE}"

if [[ "${DRY_RUN}" == "true" ]]; then
  log "DRY_RUN=true -- no AWS API calls that mutate state were made."
else
  ROLE_ARN="$("${AWS[@]}" iam get-role --role-name "${ROLE_NAME}" --query 'Role.Arn' --output text)"
  log "Done. ${ROLE_NAME} ready: ${ROLE_ARN}"
fi
