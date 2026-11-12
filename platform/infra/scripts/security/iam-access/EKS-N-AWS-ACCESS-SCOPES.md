# AWS SSO Permissions & EKS Access — NeGD RFP Builder

**Project:** NeGD RFP Builder (AI-powered procurement document authoring platform)
**Target Account:** hubble-dev (000000000000)
**Organization Account:** 000000000000
**EKS Cluster:** mum-eks-negd-k8s-prod (ap-south-1)
**Last Updated:** 2026-08-31

---

## Summary Table

| Resource Type | Name | ARN / ID | Account | Status |
|---------------|------|----------|---------|--------|
| IAM Policy | aisol-negd-rfpb-permission-boundary | arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary | 000000000000 | Created |
| IAM Policy | aisol-negd-rfpb-eks-mlops-admin | arn:aws:iam::000000000000:policy/aisol-negd-rfpb-eks-mlops-admin | 000000000000 | Created |
| IAM Policy | aisol-negd-rfpb-eks-dev-access | arn:aws:iam::000000000000:policy/aisol-negd-rfpb-eks-dev-access | 000000000000 | Created |
| SSO Permission Set | aisol-negd-rfpb-mlops-admin | ps-3abd2c99652108c5 | org 000000000000 | Created, provisioned to 000000000000 |
| SSO Permission Set | aisol-negd-rfpb-dev-access | ps-44fd5bc205ca380b | org 000000000000 | Created, provisioned to 000000000000 |
| SSO Role (MLOps) | AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6 | arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6 | 000000000000 | Provisioned |
| SSO Role (Dev) | AWSReservedSSO_aisol-negd-rfpb-dev-access_1bcb12839845bfb4 | arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-dev-access_1bcb12839845bfb4 | 000000000000 | Provisioned |
| EKS Access Entry | MLOps Admin | mum-eks-negd-k8s-prod | 000000000000 | Created (cluster admin) |
| EKS Access Entry | Developer | mum-eks-negd-k8s-prod | 000000000000 | Created (RBAC-driven) |
| K8s Namespaces (dev) | dev, dev-core, dev-ai-inference, dev-monitoring | mum-eks-negd-k8s-prod | 000000000000 | Created, RBAC applied |
| SCP | Region + Tag Enforcement | o-jd2amfcpwz | 000000000000 | Deployed by user |
| Inline Policy Statement | BedrockModelAccessAdmin + BedrockInvokeScoped + MarketplaceSubscribeForBedrockModelAccess (in aisol-negd-rfpb-mlops-admin) | n/a (inline, no standalone ARN) | 000000000000 | Applied 2026-08-31 (RFPB-163), enhanced for invoke — provisioned, 21 statements live |
| Inline Policy Statement | BedrockDiscoverModels + BedrockInvokeScoped (in aisol-negd-rfpb-dev-access) | n/a (inline, no standalone ARN) | 000000000000 | Applied 2026-08-31 (RFPB-163), PARTIAL — provisioned, 25 of 30 repo statements live (5 SSM statements deliberately excluded, see What's Left) |

---

## Account & Organization Context

### Account IDs
- **Target account (hubble-dev):** 000000000000
  - AWS profile: `hubble-dev` (SSO, AdministratorAccess)
  - Authentication: Works directly with `--profile hubble-dev`
- **Organization management account:** 000000000000
  - AWS profile: `org-account` (IAM user ravish.tiwari, NOT SSO)
  - SSO / Identity Center instance: `ssoins-6595929b2e5c5dc1`
  - Organization: `o-jd2amfcpwz`

### CRITICAL AUTH GOTCHA — org-account Profile

Shell environment variables `AWS_PROFILE`, `AWS_REGION`, `AWS_SDK_LOAD_CONFIG` break the org-account IAM profile. They force an SSO OAuth flow and produce this error:

```
Error loading SSO Token: CreateOAuth2Token operation: authorization grant is invalid
```

**FIX:** Prefix every org-account command with `env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG` and pass explicit `--profile org-account --region ap-south-1`:

```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin list-permission-sets \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --profile org-account --region ap-south-1
```

**Document this prominently.** Without this prefix, org-account commands will fail intermittently or attempt SSO OAuth flows despite being an IAM user profile.

**UPDATE (RFPB-163, 2026-08-31) — the `env -u` fix above is not reliably sufficient.** During the live apply, `org-account` correctly resolved to `arn:aws:iam::000000000000:user/ravish.tiwari` (an IAM user, consistent with the above), but the documented `env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG` prefix **failed** with:
```
ValidationException ... CreateOAuth2Token operation: The provided authorization grant is invalid, expired, revoked, or malformed
```
After running `aws sso login --profile org-account`, plain `aws --profile org-account ...` (WITHOUT the `env -u` prefix) then worked for every `sso-admin` and `sts` call. Because the login happened between the failing and succeeding attempts, it is not certain which factor fixed it — this is presented as two observations, not as a correction of the original claim above. **If you hit `CreateOAuth2Token ... authorization grant is invalid`,** run `aws sso login --profile org-account` and retry WITHOUT the `env -u` prefix.

**Separate, unambiguous finding — `sso-admin` requires an explicit `--region`:** `aws sso-admin list-instances` returned an **empty list** when no `--region` was passed, and correctly returned `ssoins-6595929b2e5c5dc1` (IdentityStoreId `d-9f673a6521`, owner 000000000000) once `--region ap-south-1` was passed explicitly. **Every `sso-admin` command must pass `--region ap-south-1` explicitly.** This matters because an empty `list-instances` result, or the `AccessDenied`/"resource does not exist in this Region" errors it produces downstream on other `sso-admin` calls, look like a permissions problem but are actually a missing-region symptom.

---

## EKS Cluster Context

- **Name:** mum-eks-negd-k8s-prod
- **Region:** ap-south-1
- **Account:** 000000000000
- **Auth Mode:** API_AND_CONFIG_MAP
- **CNI:** AWS VPC CNI
- **NetworkPolicy:** NOT enforced (no Calico/Cilium, `ENABLE_NETWORK_POLICY` off)
  - All pod-to-pod traffic currently open
  - If isolation is required in the future, enable VPC CNI network policy or install Calico/Cilium first, then author NetworkPolicies

---

## Naming Convention

All resources follow this pattern:

```
aisol-<project-tag>-<role|permission>-<purpose>
```

- Lowercase only
- Tags on all resources: `entity=ai-solutions`, `project=negd-rfpb`

---

## IAM Policies Created in Target Account (000000000000)

Three customer-managed IAM policies were created in the target account (all tagged `entity=ai-solutions`, `project=negd-rfpb`):

### 1. aisol-negd-rfpb-permission-boundary

**ARN:** `arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary`
**Source:** `permission-boundary.json`

This is a permissions boundary policy that enforces:
- Regional service access (ap-south-1, ap-south-2, us-east-1 only), now including `bedrock:*` (added in RFPB-163)
- Global service access (IAM, STS, Route53, CloudFront, WAF, etc.)
- Marketplace subscribe access for Bedrock model access, via `AllowMarketplaceForBedrockModelAccess` (added in RFPB-163)
- Denies privilege escalation (IAM user creation, login profiles, access keys)
- Denies boundary manipulation
- Denies disabling security tools (GuardDuty, SecurityHub, Config, CloudTrail)

All SSO roles provisioned by the permission sets have this boundary attached.

**RFPB-163 boundary change and why it is mandatory:** This boundary is an allow-list — a service or action absent from it is denied regardless of what the identity-based (inline/managed) policy grants, because effective permissions are the *intersection* of the identity policy and the boundary. Before RFPB-163 the boundary enumerated neither `bedrock` nor `aws-marketplace`, so any `bedrock:*` grant added to either permission set's inline policy would have been a no-op — the boundary would silently cap it back to zero. Two changes were made here:
1. `bedrock:*` added to the `AllowRegionalServices` statement's `Action` array (still gated by the existing region condition: ap-south-1, ap-south-2, us-east-1).
2. New statement `AllowMarketplaceForBedrockModelAccess` added (Allow, `aws-marketplace:Subscribe`/`Unsubscribe`/`ViewSubscriptions`, `Resource: "*"`, condition `aws:CalledViaLast: bedrock.amazonaws.com`) — Marketplace actions are not cleanly region-scopable, so this is a separate statement rather than folded into the regional one.

Both permission-set-level Bedrock grants (Section "SSO Permission Sets Created" below) depend on these boundary edits to take effect.

### 2. aisol-negd-rfpb-eks-mlops-admin

**ARN:** `arn:aws:iam::000000000000:policy/aisol-negd-rfpb-eks-mlops-admin`
**Source:** `eks-devops-admin-policy.json`

Standalone IAM policy for MLOps admins, granting:
- Full EKS control (`eks:*`)
- EC2 for node management (instances, security groups, launch templates)
- Auto Scaling for node groups
- IAM PassRole for EKS service roles
- CloudWatch Logs for EKS monitoring
- EKS Access Management (access entries, associate/disassociate access policies)

Region-restricted to ap-south-1, ap-south-2, us-east-1.

### 3. aisol-negd-rfpb-eks-dev-access

**ARN:** `arn:aws:iam::000000000000:policy/aisol-negd-rfpb-eks-dev-access`
**Source:** `eks-developer-access-policy.json`

Standalone IAM policy for developers, granting:
- EKS List* operations (account-level)
- EKS Describe* and `AccessKubernetesApi` (scoped to `negd-rfpb-*` resources)
- ECR GetAuthorizationToken + read operations on `negd-rfpb-*` repositories
- CloudWatch Logs read for `/aws/eks/negd-*` and `/negd-rfpb/*` log groups
- STS GetCallerIdentity

Region-restricted to ap-south-1, ap-south-2 (no us-east-1).

**IMPORTANT:** The source JSON file contains a `_note` key (documentation field, not valid IAM). Strip it with `jq 'del(._note)'` before creating the policy:

```bash
jq 'del(._note)' eks-developer-access-policy.json | \
  aws iam create-policy \
  --policy-name aisol-negd-rfpb-eks-dev-access \
  --policy-document file:///dev/stdin \
  --tags Key=entity,Value=ai-solutions Key=project,Value=negd-rfpb \
  --profile hubble-dev
```

---

## SSO Permission Sets Created (org account, instance ssoins-6595929b2e5c5dc1)

Two SSO permission sets were created in the organization account and provisioned to target account 000000000000.

### 1. aisol-negd-rfpb-mlops-admin

**ARN:** `arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5`
**Source:** `devops-mlops-permission-set.json`
**Session Duration:** PT8H (8 hours)
**Provisioned IAM Role:** `arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6`

#### Managed Policies Attached
- AmazonEKSClusterPolicy
- AmazonEKSServicePolicy
- AmazonEC2FullAccess
- AmazonVPCFullAccess
- AmazonS3FullAccess
- AmazonRDSFullAccess
- AmazonOpenSearchServiceFullAccess
- CloudWatchFullAccess
- AmazonPrometheusFullAccess
- AWSGrafanaAccountAdministrator (fixed in v2 from non-existent AmazonGrafanaFullAccess)
- AWSCodeBuildAdminAccess
- AWSCodePipeline_FullAccess

#### Inline Policy (v2 with delete-guard)

Key statements:
- `EKSFullAdmin`: `eks:*` with region condition (ap-south-1, ap-south-2, us-east-1)
- **`DenyClusterAndInfraDeletion`** (added in v2): Denies `eks:DeleteCluster`, `eks:DeleteNodegroup`, `eks:DeleteFargateProfile` on all resources
- `ECRFullAccess`, `SecretsManagerFullAccess`, `KMSAdmin` (all region-restricted)
- `KMSDenyScheduleKeyDeletionWithoutMFA`: Denies KMS key deletion without MFA
- `ELBFullAccess`, `Route53FullAccess`, `CloudFrontFullAccess` (ELB region-restricted, R53/CF global)
- `LambdaFullAccess`, `StepFunctionsFullAccess`, `SQSFullAccess`, `SNSFullAccess`, `EFSFullAccess` (all region-restricted)
- **`BedrockModelAccessAdmin`** (added in RFPB-163, enhanced for invoke): Model-access administration — `ListFoundationModels`, `GetFoundationModel`, `GetFoundationModelAvailability`, `ListFoundationModelAgreementOffers`, `CreateFoundationModelAgreement`, `DeleteFoundationModelAgreement`, `GetUseCaseForModelAccess`, `PutUseCaseForModelAccess`, `ListInferenceProfiles`, `GetInferenceProfile`, `ListCustomModels`, `ListImportedModels`, `ListProvisionedModelThroughputs`, `ListMarketplaceModelEndpoints`, `ListPromptRouters`, `ListGuardrails` on `Resource: "*"`, region-restricted to ap-south-1, us-east-1.
- **`BedrockInvokeScoped`** (added in RFPB-163 as enhancement): Grants admin the ability to invoke models they enable — `InvokeModel`, `InvokeModelWithResponseStream`, `Converse`, `ConverseStream` on foundation-models, inference-profiles, and application-inference-profiles in ap-south-1 and us-east-1. Allows admin to test/verify models after enabling them.
- **`MarketplaceSubscribeForBedrockModelAccess`** (added in RFPB-163): `aws-marketplace:Subscribe`/`Unsubscribe`/`ViewSubscriptions` on `Resource: "*"`, gated by `aws:CalledViaLast: bedrock.amazonaws.com` — required to enable Marketplace-sold Bedrock models (e.g. Anthropic).
- `IAMLimitedAccess`: Role/policy CRUD, PassRole, instance profiles, tagging, service-linked roles (NO user management)
- `IAMDenyHumanUserManagement`: Explicit Deny on IAM user/group/access key operations
- `STSFullAccess`: `sts:*` on all resources
- `DynamoDBTerraformStateManagement`: `dynamodb:*` on `arn:aws:dynamodb:*:*:table/negd-rfpb-*` (v2 changed from wildcard + tag condition to ARN name pattern + region)

#### Permissions Boundary
CustomerManagedPolicyReference: `arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary`

**Note:** The boundary is referenced BY NAME in the permission set JSON (`aisol-negd-rfpb-permission-boundary`). It resolves per target account, so it MUST exist (by that exact name) in every account the permission set is provisioned into. Currently exists only in hubble-dev (000000000000).

---

### 2. aisol-negd-rfpb-dev-access

**ARN:** `arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-44fd5bc205ca380b`
**Source:** `developer-permission-set.json`
**Session Duration:** PT8H (8 hours)
**Provisioned IAM Role:** `arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-dev-access_1bcb12839845bfb4`

#### Managed Policies Attached
- ViewOnlyAccess (job-function)
- CloudWatchReadOnlyAccess

#### Inline Policy (v2 with ABAC redesign)

This policy underwent a significant v1 → v2 redesign to fix ABAC issues (see section below). Key statements:

**EKS:**
- `EKSListAccountLevel`: ListClusters/ListNodegroups on `*` (region condition only: ap-south-1, ap-south-2)
- `EKSDescribeAndAccessScoped`: DescribeCluster/DescribeNodegroup/AccessKubernetesApi on ARN-scoped resources (`arn:aws:eks:<region>:*:cluster/negd-rfpb-*`, `arn:aws:eks:<region>:*:nodegroup/negd-rfpb-*/*/*`)

**ECR:**
- `ECRGetToken`: GetAuthorizationToken on `*` (region condition)
- `ECRPullImages`: Read operations on `arn:aws:ecr:<region>:*:repository/negd-rfpb-*`

**S3:**
- `S3ListAllBuckets`: ListAllMyBuckets on `*` (region condition)
- `S3ObjectAccess`: Get/Put/Delete/List on `arn:aws:s3:::negd-rfpb-*` (region condition)

**RDS:**
- `RDSConnect`: `rds-db:connect` on `*` with tag conditions (`entity=ai-solutions`, `project=negd-rfpb`) and region
- `RDSDescribe`: Describe operations on `*` (region condition only)

**OpenSearch:**
- `OpenSearchListAccountLevel`: ListDomainNames on `*` (region condition)
- `OpenSearchDomainScoped`: ES HTTP operations + DescribeDomain on `arn:aws:es:<region>:*:domain/negd-rfpb-*`

**Secrets Manager:**
- `SecretsManagerListAccountLevel`: ListSecrets on `*` (region condition)
- `SecretsManagerReadScoped`: GetSecretValue/DescribeSecret on `arn:aws:secretsmanager:<region>:*:secret:negd-rfpb-*`

**KMS:**
- `KMSListAccountLevel`: ListKeys/ListAliases on `*` (region condition)
- `KMSUseKeysTagScoped`: Decrypt/Encrypt/GenerateDataKey/DescribeKey on `*` with tag conditions (`entity=ai-solutions`, `project=negd-rfpb`) and region (tag-based condition KEPT here because KMS genuinely supports resource tags for these operations)

**Lambda:**
- `LambdaListAccountLevel`: ListFunctions on `*` (region condition)
- `LambdaInvokeScoped`: Invoke/Get operations on `arn:aws:lambda:<region>:*:function:negd-rfpb-*`

**SQS:**
- `SQSListAccountLevel`: ListQueues on `*` (region condition)
- `SQSAccessScoped`: Send/Receive/Delete/GetQueueAttributes on `arn:aws:sqs:<region>:*:negd-rfpb-*`

**SNS:**
- `SNSListAccountLevel`: ListTopics/ListSubscriptions on `*` (region condition)
- `SNSAccessScoped`: Publish/Subscribe on `arn:aws:sns:<region>:*:negd-rfpb-*`

**Bedrock** (added in RFPB-163):
- `BedrockDiscoverModels`: `ListFoundationModels`, `GetFoundationModel`, `ListInferenceProfiles`, `GetInferenceProfile` on `*` (region condition: ap-south-1, us-east-1)
- `BedrockInvokeScoped`: `InvokeModel`, `InvokeModelWithResponseStream`, `Converse`, `ConverseStream` on `arn:aws:bedrock:<region>::foundation-model/*` (no account segment — AWS convention for foundation models) plus `arn:aws:bedrock:<region>:*:inference-profile/*` and `arn:aws:bedrock:<region>:*:application-inference-profile/*` (needed separately — cross-region inference profile IDs, e.g. `apac.anthropic...`, are not covered by `foundation-model/*` alone), for ap-south-1 and us-east-1
- Developers get NO `aws-marketplace` statement and NO `Create/DeleteFoundationModelAgreement` — once an admin enables a model account-wide, invokers do not need subscription permissions

**CloudWatch Logs:**
- `CloudWatchLogsNamePattern`: Get/Filter/Describe log events on ARN name patterns (`/aws/eks/negd-*` and `/negd-rfpb/*`) with region condition

**STS:**
- `STSGetCallerIdentity`: GetCallerIdentity on `*` (no condition)
- `STSAssumeRoleTagBased`: AssumeRole on `*` with tag condition (`project=negd-rfpb`)

**Regions:** ap-south-1, ap-south-2 only (no us-east-1), **EXCEPT** the two Bedrock statements above (`BedrockDiscoverModels`, `BedrockInvokeScoped`), which are ap-south-1 + us-east-1. This is an intentional, documented deviation from the developer role's normal region posture — see Section F below and the open compliance item under "What's Left / Next Steps".

#### Permissions Boundary
CustomerManagedPolicyReference: `arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary`

---

## v1 → v2 Policy Evolution (Critical Changes)

The initial (v1) permission-set JSONs had real defects found by `aws accessanalyzer validate-policy`. v2 fixes are documented below. These changes are AUTHORITATIVE for understanding the policy design rationale.

### A. Grafana Managed Policy Fix (devops-mlops-permission-set.json)

**v1 (BROKEN):**
```json
"ManagedPolicies": [
  "arn:aws:iam::aws:policy/AmazonGrafanaFullAccess"
]
```
- The managed policy `AmazonGrafanaFullAccess` **does not exist** in AWS.
- Attempting to attach it would fail with "NoSuchEntity" error.

**v2 (FIXED):**
```json
"ManagedPolicies": [
  "arn:aws:iam::aws:policy/AWSGrafanaAccountAdministrator"
]
```
- Replaced with the correct AWS-managed policy: `AWSGrafanaAccountAdministrator`.

---

### B. DynamoDB Statement Fix (devops-mlops inline, Sid "DynamoDBTerraformStateManagement")

**v1 (UNRELIABLE):**
```json
{
  "Sid": "DynamoDBTerraformStateManagement",
  "Effect": "Allow",
  "Action": "dynamodb:*",
  "Resource": "*",
  "Condition": {
    "StringEquals": {
      "aws:ResourceTag/Project": "NeGD-RFPB"
    }
  }
}
```

**Issues:**
1. Tag key `Project` (capital P) is inconsistent with the project convention (lowercase `project`).
2. DynamoDB wildcard action (`dynamodb:*`) on `Resource: "*"` with a tag condition is unreliable — AWS silently ignores unsupported condition keys on actions that don't support resource-tag conditions.
3. Tag-based conditions are not reliably supported for all DynamoDB operations.

**v2 (FIXED):**
```json
{
  "Sid": "DynamoDBTerraformStateManagement",
  "Effect": "Allow",
  "Action": "dynamodb:*",
  "Resource": "arn:aws:dynamodb:*:*:table/negd-rfpb-*",
  "Condition": {
    "StringEquals": {
      "aws:RequestedRegion": ["ap-south-1", "ap-south-2", "us-east-1"]
    }
  }
}
```

**Changes:**
- Resource changed from `"*"` to ARN name pattern: `arn:aws:dynamodb:*:*:table/negd-rfpb-*`
- Tag condition REMOVED
- Region condition ADDED

**Rationale:** ARN-scoped resource name patterns are more reliable than tag-based conditions for DynamoDB. Region condition ensures compliance with regional access policy.

---

### C. Developer ABAC Redesign (developer-permission-set.json inline AND eks-developer-access-policy.json)

**ROOT PROBLEM:** v1 applied `aws:ResourceTag/entity` + `aws:ResourceTag/project` conditions to actions on services that **do NOT support resource-tag conditions**. AWS silently ignores unsupported condition keys, so access was **BROADER than intended**.

**Services affected:**
- EKS List*/Describe*
- ECR List*
- OpenSearch (ES) List*
- Secrets Manager List*
- KMS List*
- Lambda List*
- SQS List*
- SNS List*
- CloudWatch Logs

**v2 Approach:** SPLIT statements by action type:

#### 1. Account-level List*/Describe* actions (require `Resource: "*"`)

These actions operate at the account level and cannot be scoped to specific resources. They are SPLIT into separate statements with:
- `Resource: "*"`
- Region condition ONLY (no tag condition)

**Examples:**
- `eks:ListClusters`, `eks:ListNodegroups`
- `es:ListDomainNames`
- `secretsmanager:ListSecrets`
- `kms:ListKeys`, `kms:ListAliases`
- `lambda:ListFunctions`
- `sqs:ListQueues`
- `sns:ListTopics`, `sns:ListSubscriptions`
- `rds:DescribeDBInstances`, `rds:DescribeDBClusters`

**Statement pattern:**
```json
{
  "Sid": "ServiceListAccountLevel",
  "Effect": "Allow",
  "Action": ["service:ListOperation"],
  "Resource": "*",
  "Condition": {
    "StringEquals": {
      "aws:RequestedRegion": ["ap-south-1", "ap-south-2"]
    }
  }
}
```

#### 2. Resource-scopable actions

These actions can be scoped to specific resources. Tag conditions are REPLACED with **ARN name patterns** (`negd-rfpb-*`) + region condition.

**Examples:**

**EKS:**
```json
{
  "Sid": "EKSDescribeAndAccessScoped",
  "Action": [
    "eks:DescribeCluster",
    "eks:DescribeNodegroup",
    "eks:AccessKubernetesApi"
  ],
  "Resource": [
    "arn:aws:eks:ap-south-1:*:cluster/negd-rfpb-*",
    "arn:aws:eks:ap-south-2:*:cluster/negd-rfpb-*",
    "arn:aws:eks:ap-south-1:*:nodegroup/negd-rfpb-*/*/*",
    "arn:aws:eks:ap-south-2:*:nodegroup/negd-rfpb-*/*/*"
  ]
}
```

**ECR:**
```json
"Resource": [
  "arn:aws:ecr:ap-south-1:*:repository/negd-rfpb-*",
  "arn:aws:ecr:ap-south-2:*:repository/negd-rfpb-*"
]
```

**OpenSearch:**
```json
"Resource": [
  "arn:aws:es:ap-south-1:*:domain/negd-rfpb-*",
  "arn:aws:es:ap-south-2:*:domain/negd-rfpb-*"
]
```

**Secrets Manager:**
```json
"Resource": [
  "arn:aws:secretsmanager:ap-south-1:*:secret:negd-rfpb-*",
  "arn:aws:secretsmanager:ap-south-2:*:secret:negd-rfpb-*"
]
```

**Lambda:**
```json
"Resource": [
  "arn:aws:lambda:ap-south-1:*:function:negd-rfpb-*",
  "arn:aws:lambda:ap-south-2:*:function:negd-rfpb-*"
]
```

**SQS:**
```json
"Resource": [
  "arn:aws:sqs:ap-south-1:*:negd-rfpb-*",
  "arn:aws:sqs:ap-south-2:*:negd-rfpb-*"
]
```

**SNS:**
```json
"Resource": [
  "arn:aws:sns:ap-south-1:*:negd-rfpb-*",
  "arn:aws:sns:ap-south-2:*:negd-rfpb-*"
]
```

#### 3. Tag-based conditions KEPT where genuinely supported

**Operations where tag conditions were KEPT:**
- `eks:AccessKubernetesApi` (EKS cluster resource genuinely supports tags)
- `rds-db:connect` (RDS IAM authentication supports resource tags)
- `kms:Decrypt`, `kms:Encrypt`, `kms:GenerateDataKey`, `kms:DescribeKey` (KMS keys genuinely support resource tags)

**Example (KMS):**
```json
{
  "Sid": "KMSUseKeysTagScoped",
  "Effect": "Allow",
  "Action": [
    "kms:Decrypt",
    "kms:Encrypt",
    "kms:GenerateDataKey",
    "kms:DescribeKey"
  ],
  "Resource": "*",
  "Condition": {
    "StringEquals": {
      "aws:ResourceTag/entity": "ai-solutions",
      "aws:ResourceTag/project": "negd-rfpb",
      "aws:RequestedRegion": ["ap-south-1", "ap-south-2"]
    }
  }
}
```

#### 4. CloudWatch Logs

**v1:** Had an unsupported tag-based statement that was silently ignored.
**v2:** Removed the tag statement; kept the ARN-name-pattern statement:

```json
{
  "Sid": "CloudWatchLogsNamePattern",
  "Action": [
    "logs:GetLogEvents",
    "logs:FilterLogEvents",
    "logs:DescribeLogGroups",
    "logs:DescribeLogStreams",
    "logs:StartQuery",
    "logs:GetQueryResults"
  ],
  "Resource": [
    "arn:aws:logs:ap-south-1:*:log-group:/aws/eks/negd-*",
    "arn:aws:logs:ap-south-1:*:log-group:/aws/eks/negd-*:*",
    "arn:aws:logs:ap-south-2:*:log-group:/aws/eks/negd-*",
    "arn:aws:logs:ap-south-2:*:log-group:/aws/eks/negd-*:*",
    "arn:aws:logs:ap-south-1:*:log-group:/negd-rfpb/*",
    "arn:aws:logs:ap-south-1:*:log-group:/negd-rfpb/*:*",
    "arn:aws:logs:ap-south-2:*:log-group:/negd-rfpb/*",
    "arn:aws:logs:ap-south-2:*:log-group:/negd-rfpb/*:*"
  ]
}
```

#### Region Scope for Developers

**v1:** Some statements included us-east-1.
**v2:** Developers are restricted to **ap-south-1, ap-south-2 ONLY** (no us-east-1).

**Summary of v2 ABAC redesign:**
- Account-level List* → separate statement, `Resource: "*"`, region condition only
- Resource-scopable actions → ARN name patterns (`negd-rfpb-*`) + region condition
- Tag conditions KEPT only where genuinely supported (EKS cluster, RDS IAM auth, KMS)
- CloudWatch Logs → ARN name patterns only
- Regions for developers: ap-south-1, ap-south-2 (no us-east-1)

---

### D. MLOps Delete-Guard (devops-mlops-permission-set.json inline)

**ADDED in v2** after initial permission set creation, then re-provisioned.

**New Deny statement:**
```json
{
  "Sid": "DenyClusterAndInfraDeletion",
  "Effect": "Deny",
  "Action": [
    "eks:DeleteCluster",
    "eks:DeleteNodegroup",
    "eks:DeleteFargateProfile"
  ],
  "Resource": "*"
}
```

**Rationale:** MLOps admins should have full management capabilities over the cluster (cluster-admin K8s RBAC) but **NOT** be able to delete the cluster or its node/fargate infrastructure at the AWS API level. This prevents accidental or malicious cluster destruction.

**Deployment:** After editing the permission set JSON, the inline policy was pushed via:

```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin put-inline-policy-to-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --inline-policy file://devops-mlops-permission-set.json \
  --profile org-account --region ap-south-1
```

Then re-provisioned to the target account:

```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin provision-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --target-type AWS_ACCOUNT \
  --target-id 000000000000 \
  --profile org-account --region ap-south-1
```

**Status:** Provisioning returned `SUCCEEDED`.

---

### E. Boundary Naming + References

**Boundary Policy Name:** `aisol-negd-rfpb-permission-boundary` (follows naming convention)

**References updated in v2:**
1. Both permission-set JSONs' `PermissionsBoundary.ManagedPolicyArn` updated to:
   ```
   arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary
   ```
2. `scp-region-deny.json` Sid `DenyRoleCreationWithoutBoundary` updated from:
   ```json
   "iam:PermissionsBoundary": "arn:aws:iam::*:policy/permission-boundary"
   ```
   to:
   ```json
   "iam:PermissionsBoundary": "arn:aws:iam::*:policy/aisol-negd-rfpb-permission-boundary"
   ```

**Note:** The user created the actual SCP in the org account themselves. **Verify** the deployed SCP in the organization references the same boundary name (`aisol-negd-rfpb-permission-boundary`).

---

### F. Bedrock Access (RFPB-163)

**Triggering error:** An SSO user on `aisol-negd-rfpb-mlops-admin` received:
```
... is not authorized to perform: bedrock:ListFoundationModels because no identity-based policy allows the bedrock:ListFoundationModels action
```

**Root cause:** The shared permissions boundary `aisol-negd-rfpb-permission-boundary` (Section "IAM Policies Created in Target Account" → item 1) is an allow-list and enumerated neither `bedrock` nor `aws-marketplace`. Effective permission is `intersection(identity policy, boundary)`, so adding Bedrock only to an inline policy — without also editing the boundary — would have been a no-op. The boundary was edited first (`bedrock:*` added to `AllowRegionalServices`, new `AllowMarketplaceForBedrockModelAccess` statement added); see that section for detail.

**Admin vs developer split:**
- **MLOps admin** (`aisol-negd-rfpb-mlops-admin`, `BedrockModelAccessAdmin` + `MarketplaceSubscribeForBedrockModelAccess`): model-access administration only — list/describe models, view/create/delete foundation-model agreements, use-case attestation, list inference profiles, Marketplace subscribe for Marketplace-sold models (e.g. Anthropic). **No `bedrock:InvokeModel`** — enabling/disabling and visibility is an admin concern, invocation is not.
- **Developer** (`aisol-negd-rfpb-dev-access`, `BedrockDiscoverModels` + `BedrockInvokeScoped`): discovery (`ListFoundationModels`, `GetFoundationModel`, `ListInferenceProfiles`, `GetInferenceProfile`) plus scoped invoke (`InvokeModel`, `InvokeModelWithResponseStream`, `Converse`, `ConverseStream`) against foundation-model and inference-profile ARNs. **No Marketplace or agreement actions** — once an admin enables a model account-wide, invokers don't need subscription permissions.

**Region scope — ap-south-1 + us-east-1:** Both roles' Bedrock statements are scoped to ap-south-1 and us-east-1, per an explicit human decision. This deviates from the developer permission set's normal ap-south-1/ap-south-2 posture (see the "Regions" note under Section 2 above) — intentional, not an oversight, because model/region availability for Bedrock foundation models and cross-region inference profiles is materially better in us-east-1 than in either Indian region today.

**`PutFoundationModelEntitlement` deliberately excluded:** This action is absent from current AWS Bedrock documentation and appears superseded by the model-agreement flow (`ListFoundationModelAgreementOffers` / `CreateFoundationModelAgreement` / `DeleteFoundationModelAgreement`). Not granted to either role.

**Compliance flag — see also the open compliance item under "What's Left / Next Steps":** This repo's `CLAUDE.md` states "No external AI APIs — all inference self-hosted, data stays in India." Bedrock is an AWS-managed, multi-tenant inference API — not self-hosted, even when called in ap-south-1 — and permitting us-east-1 additionally means inference traffic can leave India. **These permissions are live as of 2026-08-31** (see "Applied" below) — both roles can reach Bedrock now, including us-east-1. No inference traffic has flowed yet, because nothing has invoked a model, but that is a matter of usage, not of access control: the guardrail is no longer technical. Requires explicit DPDP Act 2023 sign-off before any production use.

**Applied (2026-08-31):** All three definition changes above were provisioned live to 000000000000 — boundary v2 (default), full inline policy on the MLOps admin permission set (20 statements), and a deliberately partial inline policy on the developer permission set (25 of 30 repo statements — the five SSM Session Manager statements were excluded, see "What's Left / Next Steps"). Verified with `aws iam simulate-principal-policy` against both live SSO roles. Full apply record, exact commands, verification evidence, and rollback path are in "What's Left / Next Steps" and "Quick Verification Commands" below.

---

## EKS Cluster Access (mum-eks-negd-k8s-prod)

EKS access is controlled by:
1. **AWS IAM** (authentication) via EKS Access Entries
2. **Kubernetes RBAC** (authorization) via Roles/ClusterRoles and RoleBindings/ClusterRoleBindings

### MLOps Admin Access

**EKS Access Entry:**
- Principal: `arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6`
- Access Policy: `arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy` (scope: cluster)
- Kubernetes Groups: None (not needed; the access policy grants admin)

**What this grants:**
- Cluster-admin K8s RBAC (full read/write on all namespaces, cluster-scoped resources, RBAC policies, quotas, etc.)
- **Combined with the IAM delete-guard** (Deny eks:DeleteCluster/DeleteNodegroup/DeleteFargateProfile), MLOps admins can:
  - Manage the cluster, namespaces, workloads, RBAC
  - Create/update/delete node groups (at the K8s level)
  - **CANNOT** delete the cluster or node groups at the AWS API level

**Note:** `AmazonEKSClusterAdminPolicy` is "cluster admin", not "super admin". It does NOT grant AWS API-level cluster deletion rights (those come from IAM policy, which we explicitly deny).

---

### Developer Access

**EKS Access Entry:**
- Principal: `arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-dev-access_1bcb12839845bfb4`
- Mapped to Kubernetes Group: `eks-developer-group`
- AWS-managed EKS Access Policy: None (pure K8s RBAC governs authorization)

**Kubernetes RBAC applied:**

#### 1. Cluster-wide Read-only

**ClusterRole:** `global-pod-viewer`

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: global-pod-viewer
rules:
- apiGroups: [""]
  resources: ["namespaces", "pods", "pods/log"]
  verbs: ["get", "list", "watch"]
```

**ClusterRoleBinding:** `global-pod-viewer-binding`

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: global-pod-viewer-binding
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: global-pod-viewer
subjects:
- kind: Group
  name: eks-developer-group
  apiGroup: rbac.authorization.k8s.io
```

**What this grants:** Developers can list/view/read pods and pod logs across ALL namespaces (but not other cluster-scoped resources like nodes, storage classes, etc.).

#### 2. Namespace-scoped Write

**Role:** `developer-deployer-role`

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: Role
metadata:
  name: developer-deployer-role
  namespace: <NAMESPACE>  # Applied per-namespace
rules:
- apiGroups: [""]
  resources: ["pods", "services", "configmaps", "secrets", "persistentvolumeclaims"]
  verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
- apiGroups: ["apps"]
  resources: ["deployments", "replicasets", "statefulsets", "daemonsets"]
  verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
- apiGroups: ["batch"]
  resources: ["jobs", "cronjobs"]
  verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
- apiGroups: ["networking.k8s.io"]
  resources: ["ingresses"]
  verbs: ["get", "list", "watch", "create", "update", "patch", "delete"]
```

**RoleBinding:** `developer-deployer-binding`

```yaml
apiVersion: rbac.authorization.k8s.io/v1
kind: RoleBinding
metadata:
  name: developer-deployer-binding
  namespace: <NAMESPACE>  # Applied per-namespace
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: Role
  name: developer-deployer-role
subjects:
- kind: Group
  name: eks-developer-group
  apiGroup: rbac.authorization.k8s.io
```

**What this grants:** Full CRUD on pods, services, deployments, replicasets, statefulsets, daemonsets, jobs, cronjobs, ingresses, configmaps, secrets, PVCs within the specific namespace.

**What this DENIES:**
- Cluster-wide resources (nodes, storage classes, cluster roles, cluster role bindings)
- Other namespaces (unless explicitly granted via additional Role/RoleBinding)
- default and kube-system namespaces (no write access)

---

### Namespaces (dev environment) Created

Four namespaces for the dev environment were created and labeled with `project=negd-rfpb`, `env=dev`:

1. **dev**
2. **dev-core** (Layer 3 gateway + Layer 4 application)
3. **dev-ai-inference** (Layer 5 AI inference / KServe)
4. **dev-monitoring** (Layer 6 observability)

**RBAC applied:** `developer-deployer-role` + `developer-deployer-binding` applied in all four namespaces.

**Namespace layer mapping reference (from inferencing architecture):**
- **Layer 3:** Apache APISIX gateway
- **Layer 4:** ns:core (FastAPI orchestration, LangGraph, Temporal/Airflow)
- **Layer 5:** ns:ai-inference (KServe/vLLM models)
- **Layer 6:** observability (OpenTelemetry, LangFuse, Prometheus)

---

### Namespaces NOT YET CREATED

**test and ml environments** (same 4-namespace scheme each):
- test, test-core, test-ai-inference, test-monitoring
- ml, ml-core, ml-ai-inference, ml-monitoring

**Status:** To be created later on request.

**Old orphan RBAC:** The cluster has leftover orphan RBAC roles in namespaces `test` and `ml` (from an earlier attempt), but the namespaces themselves are absent. These were left as-is per user instructions. When creating new test/ml environments, use the 4-namespace pattern above.

---

### Traffic Between Namespaces

**Current state:** Unrestricted. NetworkPolicy is NOT enforced on this cluster (VPC CNI `ENABLE_NETWORK_POLICY` is off, no Calico/Cilium installed).

**Implication:** All pod-to-pod traffic is allowed by default, including cross-namespace traffic within the same environment (dev-to-dev, test-to-test, ml-to-ml).

**If isolation is required:**
1. Enable VPC CNI network policy OR install Calico/Cilium
2. Author NetworkPolicy resources to restrict traffic

**For now:** dev/test intra-environment traffic is allowed by default (matches requirement).

---

## Service Control Policy (SCP) — Deployed by User

**SCP Source:** `scp-region-deny.json`
**Deployed by:** User (in org account)
**Organization:** o-jd2amfcpwz

The SCP enforces:
1. **Regional restriction:** Denies all actions (except global services) outside ap-south-1, ap-south-2, us-east-1
2. **Tag enforcement:** Denies resource creation without `entity` and `project` tags
3. **IAM user management:** Denies IAM user/group creation, login profiles, access keys
4. **Role boundary enforcement:** Denies IAM role creation/policy attachment without the boundary `arn:aws:iam::*:policy/aisol-negd-rfpb-permission-boundary`

**NOTE:** The user deployed this SCP themselves (not via these scripts). **Verify** the deployed SCP in the organization references the correct boundary policy name: `aisol-negd-rfpb-permission-boundary`.

---

## Deployment Order / Workflow Reference

From `README.md`, the intended deployment order is:

1. **SCP at OU/account level** (done by user in org account)
2. **Create permission boundary IAM policy in target account** (`aisol-negd-rfpb-permission-boundary`)
3. **Create the two standalone EKS IAM policies in target account** (`aisol-negd-rfpb-eks-mlops-admin`, `aisol-negd-rfpb-eks-dev-access`)
4. **Create SSO permission sets from the two permission-set files** (replace ACCOUNT_ID / boundary name placeholders)
5. **Assign permission sets to SSO groups/accounts**
6. **Configure EKS access entries + K8s RBAC**

---

## How to Authenticate

### hubble-dev (target account)

Direct SSO authentication works:

```bash
aws eks list-clusters --region ap-south-1 --profile hubble-dev
```

No special env var handling needed.

---

### org-account (organization management account)

**CRITICAL:** Environment variables `AWS_PROFILE`, `AWS_REGION`, `AWS_SDK_LOAD_CONFIG` break the org-account IAM profile.

**Always prefix commands with:**

```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws <command> --profile org-account --region ap-south-1
```

**Examples:**

List permission sets:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin list-permission-sets \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --profile org-account --region ap-south-1
```

Describe permission set:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin describe-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --profile org-account --region ap-south-1
```

---

## Quick Verification Commands

### IAM Policies (target account)

List policies by name:
```bash
aws iam list-policies --scope Local --query 'Policies[?starts_with(PolicyName, `aisol-negd-rfpb`)]' --profile hubble-dev
```

Get policy document:
```bash
aws iam get-policy-version \
  --policy-arn arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary \
  --version-id v1 \
  --profile hubble-dev
```

---

### SSO Permission Sets (org account)

List permission sets:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin list-permission-sets \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --profile org-account --region ap-south-1
```

Describe permission set:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin describe-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --profile org-account --region ap-south-1
```

List account assignments:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin list-account-assignments \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --account-id 000000000000 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --profile org-account --region ap-south-1
```

Get inline policy:
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin get-inline-policy-for-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --profile org-account --region ap-south-1
```

---

### Bedrock Access (RFPB-163) — read-only, target account

List foundation models (both roles, either region):
```bash
aws bedrock list-foundation-models --region ap-south-1 --profile hubble-dev
aws bedrock list-foundation-models --region us-east-1 --profile hubble-dev
```

Check model availability (admin):
```bash
aws bedrock get-foundation-model-availability --model-id <model-id> --region ap-south-1 --profile hubble-dev
```

Read back the inline policy for either permission set (org account — see CRITICAL AUTH GOTCHA above; pass `--region ap-south-1` explicitly on every `sso-admin` call):
```bash
env -u AWS_PROFILE -u AWS_REGION -u AWS_SDK_LOAD_CONFIG \
  aws sso-admin get-inline-policy-for-permission-set \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
  --profile org-account --region ap-south-1
```
(swap the `ps-3abd2c99652108c5` MLOps-admin ARN for `ps-44fd5bc205ca380b` to read the developer permission set instead.)

---

### Bedrock Verification Evidence (RFPB-163) — results observed 2026-08-31

Verified post-apply with `aws iam simulate-principal-policy` against the actual SSO roles in 000000000000, context key `aws:RequestedRegion=ap-south-1`:

**Admin role** (`AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6`):
- `bedrock:ListFoundationModels` → **allowed** (this was the original failing action that triggered RFPB-163)
- `bedrock:GetFoundationModelAvailability` → **allowed**
- `bedrock:CreateFoundationModelAgreement` → **allowed** (enable)
- `bedrock:DeleteFoundationModelAgreement` → **allowed** (disable)
- `bedrock:InvokeModel` → **implicitDeny** (intended — admin has no invoke)

**Developer role** (`AWSReservedSSO_aisol-negd-rfpb-dev-access_1bcb12839845bfb4`):
- `bedrock:InvokeModel`, `bedrock:InvokeModelWithResponseStream`, `bedrock:Converse` against `arn:aws:bedrock:ap-south-1::foundation-model/anthropic.claude-3-5-sonnet-20240620-v1:0` → **allowed**
- `bedrock:ListFoundationModels` → **allowed**
- `bedrock:CreateFoundationModelAgreement`, `bedrock:DeleteFoundationModelAgreement`, `bedrock:PutUseCaseForModelAccess` → **implicitDeny** (intended — developers cannot enable/disable)
- `bedrock:ListFoundationModels` with `aws:RequestedRegion=eu-west-1` → **explicitDeny** (region guard works)

**Caveat:** `simulate-principal-policy` evaluates identity policies and the attached permissions boundary, but does **not** evaluate Service Control Policies. SCP behaviour (the region-deny SCP in the org account) is reasoned about, not simulator-proven — treat it as a documented assumption, not an end-to-end verification.

**Also confirmed:** SSO permission-set policy changes take effect at request time once provisioning succeeds — users do **not** need to re-authenticate for new access to apply.

---

### Bedrock Invoke Example (RFPB-163) — NOT read-only, billable

**This is a billable, mutating inference call** — it consumes model tokens and only succeeds once the target model has already been enabled for the account (see `BedrockModelAccessAdmin` above). Run as the developer role only, never as admin (admin has no `bedrock:InvokeModel`):

```bash
aws bedrock-runtime invoke-model \
  --model-id <model-id> \
  --body '{"prompt":"ping","max_tokens":8}' \
  --region ap-south-1 \
  --profile hubble-dev \
  /tmp/bedrock-invoke-output.json
```

---

### EKS Access Entries (target account)

List access entries:
```bash
aws eks list-access-entries \
  --cluster-name mum-eks-negd-k8s-prod \
  --region ap-south-1 \
  --profile hubble-dev
```

Describe access entry:
```bash
aws eks describe-access-entry \
  --cluster-name mum-eks-negd-k8s-prod \
  --principal-arn arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6 \
  --region ap-south-1 \
  --profile hubble-dev
```

List associated access policies:
```bash
aws eks list-associated-access-policies \
  --cluster-name mum-eks-negd-k8s-prod \
  --principal-arn arn:aws:iam::000000000000:role/aws-reserved/sso.amazonaws.com/ap-south-1/AWSReservedSSO_aisol-negd-rfpb-mlops-admin_53ea3f2754992ae6 \
  --region ap-south-1 \
  --profile hubble-dev
```

---

### Kubernetes RBAC

List namespaces:
```bash
kubectl get namespaces --show-labels
```

Get ClusterRole:
```bash
kubectl get clusterrole global-pod-viewer -o yaml
```

Get ClusterRoleBinding:
```bash
kubectl get clusterrolebinding global-pod-viewer-binding -o yaml
```

Get Role in namespace:
```bash
kubectl get role developer-deployer-role -n dev -o yaml
```

Get RoleBinding in namespace:
```bash
kubectl get rolebinding developer-deployer-binding -n dev -o yaml
```

List all RBAC for group:
```bash
kubectl get clusterrolebinding,rolebinding --all-namespaces -o json | \
  jq '.items[] | select(.subjects[]?.name == "eks-developer-group")'
```

---

## File Inventory (Same Directory)

| File | Purpose |
|------|---------|
| `README.md` | Original deployment guide |
| `create-permissions.md` | Naming convention + target profile note |
| `permission-boundary.json` | Boundary policy source |
| `eks-devops-admin-policy.json` | MLOps admin standalone policy source |
| `eks-developer-access-policy.json` | Developer standalone policy source (has `_note` to strip) |
| `devops-mlops-permission-set.json` | MLOps-admin SSO permission set (v2, with delete-guard) |
| `developer-permission-set.json` | Dev-access SSO permission set (v2, ABAC redesigned) |
| `scp-region-deny.json` | SCP source (deployed by user) |

---

## What's Left / Next Steps

### Immediate Actions
1. **Verify SCP deployment:** Confirm the deployed SCP in the org account references the correct boundary policy name: `aisol-negd-rfpb-permission-boundary`.
2. **Assign permission sets to actual SSO groups:** Currently the permission sets are provisioned to the account but may not be assigned to SSO groups/users yet. Verify assignments via `aws sso-admin list-account-assignments`.

### Environment Expansion
3. **Create test environment namespaces** (4 namespaces):
   - test
   - test-core
   - test-ai-inference
   - test-monitoring
   - Label: `project=negd-rfpb`, `env=test`
   - Apply `developer-deployer-role` + `developer-deployer-binding` in all four

4. **Create ml environment namespaces** (4 namespaces):
   - ml
   - ml-core
   - ml-ai-inference
   - ml-monitoring
   - Label: `project=negd-rfpb`, `env=ml`
   - Apply `developer-deployer-role` + `developer-deployer-binding` in all four

### Multi-Account Preparation
5. **Ensure boundary policy exists in additional target accounts:** If the permission sets are provisioned to additional accounts beyond hubble-dev (000000000000), the boundary policy `aisol-negd-rfpb-permission-boundary` MUST exist (by that exact name) in each account. The permission set references it by name, not by ARN.

### Network Policy (Optional)
6. **NetworkPolicy enforcement (if isolation required):**
   - Enable VPC CNI network policy OR install Calico/Cilium on the cluster
   - Author NetworkPolicy resources to restrict cross-namespace traffic
   - Currently all pod-to-pod traffic is open (matches dev/test intra-env requirement)

### EKS Access Entries for Additional Principals
7. **Additional SSO roles:** If additional SSO permission sets or IAM roles need EKS access, create access entries for them following the same pattern (MLOps → cluster admin, Developer → K8s group + RBAC).

### Bedrock Access (RFPB-163) — APPLIED 2026-08-31
8. **Applied to AWS on 2026-08-31.** The Bedrock/Marketplace edits to `permission-boundary.json`, `devops-mlops-permission-set.json`, and `developer-permission-set.json` (see Section F under "v1 → v2 Policy Evolution") are live in target account 000000000000:
   1. Permissions boundary `aisol-negd-rfpb-permission-boundary` — new version **v2** created and set as default (v1 retained, non-default, for rollback). Applied via `hubble-dev`:
      ```bash
      aws iam create-policy-version \
        --policy-arn arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary \
        --policy-document file://permission-boundary.json \
        --set-as-default \
        --profile hubble-dev
      ```
   2. Permission set `aisol-negd-rfpb-mlops-admin` (`ps-3abd2c99652108c5`) — inline policy replaced in full with the repo version (**20 statements**, including `BedrockModelAccessAdmin` and `MarketplaceSubscribeForBedrockModelAccess`). Applied via `org-account` (see CRITICAL AUTH GOTCHA above for the auth caveat observed during this apply):
      ```bash
      aws sso-admin put-inline-policy-to-permission-set \
        --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
        --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
        --inline-policy file://devops-mlops-permission-set.json \
        --profile org-account --region ap-south-1
      ```
   3. Permission set `aisol-negd-rfpb-dev-access` (`ps-44fd5bc205ca380b`) — **PARTIAL, deliberate.** Only the two Bedrock statements (`BedrockDiscoverModels`, `BedrockInvokeScoped`) were added on top of the previously-live policy, giving **25 statements** live (repo file has 30 — see the SSM drift item below):
      ```bash
      aws sso-admin put-inline-policy-to-permission-set \
        --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
        --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-44fd5bc205ca380b \
        --inline-policy file://<25-statement-variant-of-developer-permission-set.json> \
        --profile org-account --region ap-south-1
      ```
   4. Both permission sets re-provisioned to the target account, via `org-account`:
      ```bash
      aws sso-admin provision-permission-set \
        --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
        --permission-set-arn arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5 \
        --target-type AWS_ACCOUNT \
        --target-id 000000000000 \
        --profile org-account --region ap-south-1
      # repeat with ps-44fd5bc205ca380b
      ```
      Both returned status `SUCCEEDED`. See "Bedrock Verification Evidence (RFPB-163)" under "Quick Verification Commands" for `simulate-principal-policy` results confirming the grants took effect. No re-authentication was needed for users — SSO permission-set policy changes take effect at request time once provisioning succeeds.
9. **Rollback path, if needed:**
   1. Boundary: set v1 back as the default version (`aws iam set-default-policy-version --policy-arn arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary --version-id v1 --profile hubble-dev`).
   2. Permission sets: re-`put-inline-policy-to-permission-set` with the backed-up pre-RFPB-163 inline policy JSON for each permission-set ARN, then re-`provision-permission-set` for each against target `000000000000` (same commands as step 4 above, with the backed-up file).
10. **OPEN COMPLIANCE ITEM — requires sign-off before production use:** This repo's `CLAUDE.md` states "No external AI APIs — all inference self-hosted, data stays in India." Amazon Bedrock is an AWS-managed, multi-tenant inference API, so it is **not self-hosted** even when called in ap-south-1, and the additional us-east-1 region scope means Bedrock inference traffic can leave India entirely. This is a departure from the stated data-residency posture and requires explicit sign-off against **DPDP Act 2023** before Bedrock is used for any production inference. Not resolved by this change — flagged here for the compliance owner to act on.

### Developer Permission Set — SSM Statement Drift (repo vs live)
11. **Known, deliberate drift — needs its own ticket.** `developer-permission-set.json` in this repo contains five SSM Session Manager statements (`SSMSessionStartTagScoped`, `SSMSessionStartDocument`, `SSMManageOwnSession`, `SSMSessionDescribeAccountLevel`, `SSMMessagesSessionChannel`) that were committed to the repo earlier but have **never been provisioned live**. They were deliberately excluded from the 2026-08-31 RFPB-163 apply because they are outside RFPB-163's scope and grant real privilege (SSM shell access to tag-matched EC2 instances) that has not been separately reviewed/approved for live rollout. Repo currently has **30 statements** for this permission set; live has **25**. This is a tracked, intentional gap — not a bug to reconcile by editing the JSON — and should be resolved (either provisioned or removed from the repo) under its own ticket.

---

## Summary of IAM + EKS Access Model

### MLOps Admin
- **AWS IAM:** SSO permission set with full EKS/ECR/RDS/S3/etc. access + delete-guard (no cluster/nodegroup deletion)
- **EKS Access Entry:** `AmazonEKSClusterAdminPolicy` (cluster-admin K8s RBAC)
- **Result:** Full cluster management, no AWS-level cluster destruction; can view foundation models and enable/disable model access (RFPB-163), but cannot invoke models

### Developer
- **AWS IAM:** SSO permission set with read/write on EKS/ECR/S3/RDS/etc., ABAC via ARN name patterns (`negd-rfpb-*`), region-restricted (ap-south-1, ap-south-2)
- **EKS Access Entry:** Mapped to K8s group `eks-developer-group`, no AWS-managed access policy
- **K8s RBAC:**
  - Cluster-wide: read-only on namespaces/pods/logs
  - Namespace-scoped: full CRUD on deployments/pods/services/etc. in dev namespaces (dev, dev-core, dev-ai-inference, dev-monitoring)
- **Result:** Can deploy/manage workloads in dev namespaces, view pods cluster-wide, no cluster-level or other namespace write access; can invoke and discover enabled Bedrock models (RFPB-163), but cannot enable/disable model access

---

## Version History

| Version | Date | Changes |
|---------|------|---------|
| v1 | 2026-08-10 | Initial permission set creation (had defects) |
| v2 | 2026-08-11 | Fixed Grafana managed policy, DynamoDB statement, developer ABAC redesign, added MLOps delete-guard, updated boundary references |
| This doc | 2026-08-13 | Full handoff documentation capturing v1 → v2 evolution, EKS access, K8s RBAC, auth gotchas |
| RFPB-163 | 2026-08-31 | Added Bedrock access: `bedrock:*` + scoped Marketplace subscribe to the permission boundary; model-access administration (list, offer, agreement create/delete, use-case) to the MLOps admin permission set; scoped invoke + discovery to the developer permission set. Region scope ap-south-1 + us-east-1. **Applied live 2026-08-31** — boundary v2 default, admin permission set fully applied (20 statements). Developer permission set initially applied (25 of 30 statements; 5 SSM excluded). |
| RFPB-163 (enhanced 2026-09-01) | 2026-09-01 | Added `BedrockInvokeScoped` to admin permission set to permit invoke/test of enabled models — admin scope now: enable/disable/test models, not just manage access. Changes admin statement count from 20 → 21. Repo file updated, awaiting live re-apply. |

---

**END OF DOCUMENT**

For questions or updates, refer to the JSON policy files in this directory and the verification commands above.
