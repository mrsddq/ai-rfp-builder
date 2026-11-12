# IAM Permission Sets — Changes & Deployment

**Date:** 2026-09-07
**Project:** MeitY RFP Builder MLOps Infrastructure
**Target Account:** 000000000000 (hubble-dev)
**Region:** ap-south-1

---

## Summary of Changes

### 1. MLOps Admin Permission Set (`devops-mlops-permission-set.json`)

**Status:** No changes needed — permissions already present.

**Verification:**
- ✓ `iam:ListInstanceProfiles` — PRESENT (line 249)
- ✓ `iam:ListInstanceProfilesForRole` — PRESENT (line 250)
- ✓ `AmazonEC2FullAccess` managed policy — PRESENT (enables all EC2 launch permissions)

**Root Cause of Original Error:**
The `iam:ListInstanceProfiles` permission exists in the permission set definition, but the permission set needs to be **re-provisioned** to the target account for the change to take effect. The AccessDenied error indicates the old version (without the permission) is still active in the target account's SSO role.

---

### 2. Developer Permission Set (`developer-permission-set.json`)

**Status:** UPDATED — Added missing EC2 describe permissions.

**Changes:**
Added new statement `EC2DescribeInstancesAccountLevel` (inserted before `SSMSessionStartTagScoped`):

```json
{
  "Sid": "EC2DescribeInstancesAccountLevel",
  "Effect": "Allow",
  "Action": [
    "ec2:DescribeInstances",
    "ec2:DescribeInstanceStatus"
  ],
  "Resource": "*",
  "Condition": {
    "StringEquals": {
      "aws:RequestedRegion": ["ap-south-1", "ap-south-2"]
    }
  }
}
```

**Why:**
- Developers can now use SSM Session Manager to connect to EC2 instances (`ssm:StartSession` was already present)
- However, they were unable to list/describe running instances to get instance IDs
- This permission enables `ec2:DescribeInstances` (list instances) and `ec2:DescribeInstanceStatus` (check instance health)
- Region-scoped to ap-south-1 and ap-south-2 (dev and cross-region DR), consistent with developer role design
- Tag scope: Inherited from SSM statement (developers can only start sessions on instances tagged with `entity=ai-solutions` + `project=negd-rfpb`)

**Existing Permissions (Verified):**
- ✓ `ssm:StartSession` (line 361, 378) — tag-scoped to ai-solutions/negd-rfpb instances
- ✓ `ssm:TerminateSession` — manage own sessions
- ✓ `ssm:DescribeInstanceInformation` — list instances available for SSM Session Manager
- ✓ `ssm:DescribeSessions` — view session history
- ✓ `ssmmessages:*` — session communication channel

---

## Permission Boundary Note

Both permission sets reference:
```
arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary
```

The boundary is an allow-list. Effective permissions = intersection(identity policy, boundary).
**The boundary MUST include `ec2:Describe*` actions.** Verify the boundary policy includes:
```json
{
  "Effect": "Allow",
  "Action": ["ec2:Describe*"],
  "Resource": "*"
}
```

If not, add it before deploying (Section "Deployment" below).

---

## Deployment

### Prerequisites

1. **AWS CLI** installed and configured
2. **org-account profile** authenticated:
   ```bash
   aws sso login --profile org-account
   ```
3. **Credentials verified:**
   ```bash
   aws sts get-caller-identity --profile org-account --region ap-south-1
   ```
   Should return: `arn:aws:iam::000000000000:user/ravish.tiwari` (org account)

### Step 1: Validate Permission Sets

```bash
cd scripts/security/iam-access/
./validate-permissions.sh
```

Expected output:
```
✓ devops-mlops-permission-set.json is valid JSON
✓ developer-permission-set.json is valid JSON
✓ MLOps Admin: iam:ListInstanceProfiles present
✓ MLOps Admin: iam:ListInstanceProfilesForRole present
✓ Developer: ec2:DescribeInstances present
✓ Developer: ec2:DescribeInstanceStatus present
✓ Developer: ssm:StartSession present
✓ All required permissions validated
```

### Step 2: Deploy Permission Sets

```bash
./deploy-permission-sets.sh
```

This script:
1. Verifies org-account authentication
2. Updates MLOps Admin inline policy (re-provisions to add ListInstanceProfiles)
3. Updates Developer inline policy (re-provisions with EC2 describe permissions)
4. Re-provisions both permission sets to account 000000000000

Expected output:
```
✓ MLOps Admin inline policy updated
✓ Developer inline policy updated
✓ MLOps Admin re-provisioned
✓ Developer re-provisioned
✓ Permission Sets Deployment Complete
```

### Step 3: Verify in Target Account

After deployment, test permissions in account 000000000000 (hubble-dev):

```bash
# Test as MLOps Admin
aws iam list-instance-profiles \
  --profile hubble-dev --region ap-south-1

# Test as Developer
aws ec2 describe-instances \
  --query 'Reservations[].Instances[*].[InstanceId, State.Name, Tags]' \
  --profile hubble-dev --region ap-south-1
```

---

## Troubleshooting

### Issue: Permission Sets Still Show Old Permissions

**Solution:** Permissions propagate within 2-5 minutes. If still failing after 5 minutes:
1. Log out of AWS SSO (browser + CLI)
2. Clear local cache: `rm -rf ~/.aws/sso/cache/`
3. Re-login: `aws sso login --profile hubble-dev`
4. Retry

### Issue: `AccessDenied` on `aws sso-admin` commands

**Solution:** The `org-account` profile requires explicit region and clear environment:
```bash
aws sso login --profile org-account
# Then plain commands (no env -u prefix needed anymore):
aws sso-admin list-permission-sets \
  --instance-arn arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1 \
  --profile org-account --region ap-south-1
```

### Issue: EC2:DescribeInstances Still Denied

**Check:** Permission boundary must allow `ec2:Describe*`:
```bash
aws iam get-policy \
  --policy-arn arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary \
  --profile hubble-dev --region ap-south-1

# Then get policy version:
aws iam get-policy-version \
  --policy-arn arn:aws:iam::000000000000:policy/aisol-negd-rfpb-permission-boundary \
  --version-id <VersionId from above> \
  --profile hubble-dev --region ap-south-1
```

If `ec2:Describe*` is missing, edit the boundary to add it and re-provision permission sets.

---

## Rollback

If needed, to restore previous state:
1. Revert `developer-permission-set.json` to remove the `EC2DescribeInstancesAccountLevel` statement
2. Run `./deploy-permission-sets.sh` again
3. Permissions will roll back within 2-5 minutes

---

## References

- **Scope Document:** `EKS-N-AWS-ACCESS-SCOPES.md` (Section "SSO Permission Sets Created")
- **Permission Boundary:** `permission-boundary.json`
- **Deployment Scripts:** `deploy-permission-sets.sh`, `validate-permissions.sh`

---

## Sign-Off

**Modified By:** Claude (AI Code Assistant)
**Reviewed By:** [Pending]
**Deployed By:** [Pending]
**Deployment Date:** [To be filled after `deploy-permission-sets.sh` execution]
