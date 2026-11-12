# DataSeedingRole Design - Long-Term Solution

**Status:** Design document for comprehensive seeding role with parity to platform services

**Account:** 000000000000 (ap-south-1)
**Namespace:** dev-data
**ServiceAccount:** seeding-rds

---

## Requirements

The seeding role must have the same AWS permissions as the api, retrieval, extraction platform services:

1. ✅ **S3 Access** - Download KB data from mlops bucket
2. ✅ **Secrets Manager Access** - Fetch RDS credentials + JWT secrets
3. ✅ **RDS Connect** - Write to PostgreSQL (schema + data)
4. ✅ **Kubernetes Native** - Access same secrets/configs as platform services

---

## Permission Scope

### S3 Permissions (KB Bundle Download)

```json
{
  "Effect": "Allow",
  "Action": [
    "s3:GetObject",
    "s3:ListBucket"
  ],
  "Resource": [
    "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev/kb-bundle/*",
    "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev"
  ]
}
```

### Secrets Manager (Platform Secrets Access)

Platform services access these secrets via External Secrets Operator:
- `app-jwt-secret` - JWT signing key
- `mum-secrets-dev-rfp-builder-rds-*` - RDS connection credentials (host, port, user, password, dbname)
- `app-db-credentials` - Database credentials (synced from Secrets Manager)

```json
{
  "Effect": "Allow",
  "Action": [
    "secretsmanager:GetSecretValue"
  ],
  "Resource": [
    "arn:aws:secretsmanager:ap-south-1:000000000000:secret:mum-secrets-dev-rfp-builder*",
    "arn:aws:secretsmanager:ap-south-1:000000000000:secret:app-*"
  ]
}
```

### RDS Connection (PostgreSQL Write Access)

Seeding job needs to create schema + insert data:

```json
{
  "Effect": "Allow",
  "Action": [
    "rds-db:connect"
  ],
  "Resource": [
    "arn:aws:rds-db:ap-south-1:000000000000:dbuser:*/*"
  ]
}
```

### Kubernetes Integration (ConfigMaps + Secrets)

Seeding job reads platform configs same as app services:

```
Secrets:
  - app-jwt-secret (in platform-system)
  - app-db-credentials (in app namespace)

ConfigMaps:
  - api-template-config (in app namespace) - template rules
  - rfpb-platform-config (in app namespace) - app config
```

---

## Trust Policy (Fixed - Pod Identity Safe)

**IMPORTANT:** Do NOT use OIDC WebIdentity format for Pod Identity. Use the service principal:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": {
        "Service": "pods.eks.amazonaws.com"
      },
      "Action": "sts:AssumeRole",
      "Condition": {
        "StringEquals": {
          "aws:SourceAccount": "000000000000"
        }
      }
    }
  ]
}
```

---

## Implementation Checklist

### Phase 1: Role Creation (Done)

- [x] Create IAM role `DataSeedingRole`
- [x] Update trust policy to `pods.eks.amazonaws.com` (fixed)
- [ ] **FIX:** Delete current role + recreate with correct trust policy
- [ ] Attach inline policy with S3 + Secrets Manager + RDS permissions

### Phase 2: Kubernetes Integration

- [ ] Create Pod Identity Association:
  ```
  aws eks create-pod-identity-association \
    --cluster-name mum-k8s-rfp-builder-dev \
    --namespace dev-data \
    --service-account seeding-rds \
    --role-arn arn:aws:iam::000000000000:role/DataSeedingRole
  ```

### Phase 3: Terraform Integration

Add to `terraform/projects/platform/seeding.tf`:

```hcl
resource "aws_iam_role" "data_seeding_role" {
  name = "DataSeedingRole"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "pods.eks.amazonaws.com"
      }
      Action = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "aws:SourceAccount" = "000000000000"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "data_seeding_policy" {
  name = "DataSeedingPolicy"
  role = aws_iam_role.data_seeding_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # S3 permissions
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:ListBucket"
        ]
        Resource = [
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev/kb-bundle/*",
          "arn:aws:s3:::mum-s3-mlops-rfp-builder-dev"
        ]
      },
      # Secrets Manager
      {
        Effect = "Allow"
        Action = ["secretsmanager:GetSecretValue"]
        Resource = "arn:aws:secretsmanager:ap-south-1:000000000000:secret:mum-secrets-dev-rfp-builder*"
      },
      # RDS IAM auth
      {
        Effect = "Allow"
        Action = ["rds-db:connect"]
        Resource = "arn:aws:rds-db:ap-south-1:000000000000:dbuser:*/*"
      }
    ]
  })
}

resource "aws_eks_pod_identity_association" "data_seeding" {
  cluster_name    = data.aws_eks_cluster.this.name
  namespace       = "dev-data"
  service_account = "seeding-rds"
  role_arn        = aws_iam_role.data_seeding_role.arn
}
```

### Phase 4: Testing

```bash
# Deploy test job that:
# 1. Downloads from S3 (init container)
# 2. Reads Secrets Manager (main container)
# 3. Connects to RDS (main container)

kubectl apply -f /tmp/seeding-kb-job.yaml
kubectl logs -n dev-data -f job/rfpb-ingestion-seed
```

---

## Current Blocker

Trust policy validation failing because we tried Pod Identity with OIDC format.

**Fix:**
1. Delete `DataSeedingRole` manually
2. Recreate with correct trust policy (`pods.eks.amazonaws.com`)
3. Or keep and update assume-role-policy

---

## Verification Commands

```bash
# Verify role trust policy
aws iam get-role --role-name DataSeedingRole --profile negd-iam \
  --query 'Role.AssumeRolePolicyDocument'

# List inline policies
aws iam list-role-policies --role-name DataSeedingRole --profile negd-iam

# Create Pod Identity association
aws eks create-pod-identity-association \
  --cluster-name mum-k8s-rfp-builder-dev \
  --namespace dev-data \
  --service-account seeding-rds \
  --role-arn arn:aws:iam::000000000000:role/DataSeedingRole \
  --region ap-south-1 \
  --profile negd-iam

# Verify association
aws eks list-pod-identity-associations \
  --cluster-name mum-k8s-rfp-builder-dev \
  --region ap-south-1 \
  --profile negd-iam
```

---

## Next Steps

1. ✅ **Delete DataSeedingRole** (current one with wrong trust policy)
2. ✅ **Recreate with correct `pods.eks.amazonaws.com` trust policy**
3. ✅ **Create Pod Identity Association**
4. ✅ **Test S3 download + Secrets Manager + RDS access**
5. ✅ **Add to Terraform for long-term maintenance**
