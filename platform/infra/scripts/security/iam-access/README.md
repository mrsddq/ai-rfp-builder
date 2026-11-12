# AWS SSO Permission Sets — NeGD RFP Builder

## Files

| File | What it is | Where to deploy |
|------|-----------|-----------------|
| `devops-mlops-permission-set.json` | SSO Permission Set (managed policies + inline) | AWS SSO |
| `developer-permission-set.json` | SSO Permission Set (managed policies + inline + ABAC) | AWS SSO |
| `scp-region-deny.json` | Service Control Policy | AWS Organizations (OU or account) |
| `permission-boundary.json` | IAM Permission Boundary | Target AWS account |
| `eks-devops-admin-policy.json` | Standalone IAM policy for EKS admin | Target AWS account |
| `eks-developer-access-policy.json` | Standalone IAM policy for EKS kubectl | Target AWS account |

## Deployment Order

1. Deploy `scp-region-deny.json` at the OU/account level in AWS Organizations
2. Create IAM policy `NeGD-RFPB-PermissionBoundary` from `permission-boundary.json` in target account
3. Create IAM policies from `eks-devops-admin-policy.json` and `eks-developer-access-policy.json`
4. Create SSO Permission Sets from the two permission-set files (replace ACCOUNT_ID placeholder)
5. Assign permission sets to SSO groups

## ABAC Tags Required on All Resources

- `entity` = `ai-solutions`
- `project` = `negd-rfpb`

## Region Access

| Role | ap-south-1 | ap-south-2 | us-east-1 |
|------|:---:|:---:|:---:|
| DevOps+MLOps | Yes | Yes | Yes |
| Developer | Yes | Yes | No |

## EKS RBAC Note

After AWS IAM access is configured, developers must also be mapped in EKS via Access Entries (preferred) or `aws-auth` ConfigMap with namespace-scoped Kubernetes RBAC bindings.
