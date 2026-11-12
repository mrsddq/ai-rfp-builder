# DataSeedingJobRole IAM Configuration

**Issue:** Pod Identity association fails because `DataSeedingJobRole` doesn't exist.

**Fix:** Add the following to `terraform/projects/base-infra/vars/dev.tfvars` inside the `iam_roles` map (before the closing `}`):

```hcl
  # RFPB-216: KB Bundle RDS seeding job (Phase 3b)
  # Used by: EKS Pod Identity association for rfpb-platform ServiceAccount (S3 + Secrets Manager access)
  data-seeding-job = {
    role_name   = "DataSeedingJobRole"
    description = "KB bundle seeding job for RDS, Qdrant, OpenSearch ingestion"

    max_session_duration = 3600
    require_mfa          = false

    trust = {
      # Pod Identity: allows pods with this role's annotation to assume it
      # aws:SourceAccount scopes it to this account only
      eks_pod_identity = {
        trust_policy = "eks-pod-identity"
      }
    }

    # Least privilege: S3 read-only for KB bundles, Secrets Manager read for DB credentials
    policy_statements = {
      s3_kb_bundle = {
        sid       = "S3ReadKbBundle"
        actions   = ["s3:GetObject", "s3:ListBucket"]
        resources = [
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev/kb-bundle/*",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-uat",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-uat/kb-bundle/*",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-prod",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-prod/kb-bundle/*",
        ]
        condition = [
          {
            test     = "StringEquals"
            variable = "aws:RequestedRegion"
            values   = ["ap-south-1", "ap-south-2"]
          },
        ]
      }

      secrets_manager_db = {
        sid       = "SecretsManagerReadAppDb"
        actions   = ["secretsmanager:GetSecretValue"]
        resources = [
          "arn:aws:secretsmanager:ap-south-1:000000000000:secret:app-db-credentials*",
          "arn:aws:secretsmanager:ap-south-2:000000000000:secret:app-db-credentials*",
        ]
      }

      kms_decrypt = {
        sid       = "KmsDecrypt"
        actions   = ["kms:Decrypt", "kms:DescribeKey"]
        resources = ["arn:aws:kms:ap-south-1:000000000000:key/*"]
        condition = [
          {
            test     = "StringEquals"
            variable = "aws:RequestedRegion"
            values   = ["ap-south-1", "ap-south-2"]
          },
        ]
      }
    }
  }
```

**Location in file:**
- File: `terraform/projects/base-infra/vars/dev.tfvars`
- Insert before line 544 (the closing `}` of `iam_roles`)

**Apply:**
From the main repo (NOT worktree):
```bash
cd /Users/ravish.tiwari/Projects/labsindia/meity/rfp-builder/negd-rfpb-mlops-infra
make tf-apply PROJECT=base-infra ENV=dev
```

**Verify:**
```bash
aws iam get-role --role-name DataSeedingJobRole
# Should output: Role ARN = arn:aws:iam::000000000000:role/DataSeedingJobRole
```

**Then:** Return to worktree and create Pod Identity association (either manual AWS CLI or Terraform).
