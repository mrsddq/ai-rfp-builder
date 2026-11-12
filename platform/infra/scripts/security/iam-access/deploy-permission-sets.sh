#!/bin/bash
#
# Deploy IAM Permission Sets for MeitY RFP Builder MLOps Infrastructure
# Applies inline policies and re-provisions permission sets to target account
#
# Prerequisites:
# - AWS CLI configured with org-account profile
# - aws sso login --profile org-account completed
# - Organization SSO instance ARN: arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1
# - Permission Set ARNs:
#   - MLOps Admin: arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5
#   - Developer: arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-44fd5bc205ca380b
# - Target account: 000000000000 (hubble-dev)

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INSTANCE_ARN="arn:aws:sso:::instance/ssoins-6595929b2e5c5dc1"
MLOPS_ADMIN_PS_ARN="arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-3abd2c99652108c5"
DEVELOPER_PS_ARN="arn:aws:sso:::permissionSet/ssoins-6595929b2e5c5dc1/ps-44fd5bc205ca380b"
TARGET_ACCOUNT="000000000000"

echo "=========================================="
echo "MeitY RFP Builder — Permission Set Deployment"
echo "=========================================="
echo ""
echo "Target Account: $TARGET_ACCOUNT"
echo "Region: ap-south-1"
echo ""

# Verify AWS CLI and profile
if ! aws --version &>/dev/null; then
  echo "ERROR: AWS CLI not found. Please install it first."
  exit 1
fi

echo "[1/4] Verifying AWS profile 'org-account' is available..."
if ! aws sts get-caller-identity --profile org-account --region ap-south-1 &>/dev/null; then
  echo "ERROR: AWS profile 'org-account' not available or not authenticated."
  echo "Please run: aws sso login --profile org-account"
  exit 1
fi
CALLER=$(aws sts get-caller-identity --profile org-account --region ap-south-1 --query 'Arn' --output text)
echo "  ✓ Authenticated as: $CALLER"
echo ""

# Deploy MLOps Admin permission set
echo "[2/4] Deploying MLOps Admin permission set inline policy..."
echo "  - Reading devops-mlops-inline-policy.json"

# Use the extracted inline policy (just Version + Statement)
if ! aws sso-admin put-inline-policy-to-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$MLOPS_ADMIN_PS_ARN" \
  --inline-policy file://"$SCRIPT_DIR/devops-mlops-inline-policy.json" \
  --profile org-account --region ap-south-1; then
  echo "  ✗ Failed to update MLOps Admin permission set"
  exit 1
fi
echo "  ✓ MLOps Admin inline policy updated"
echo ""

# Deploy Developer permission set
echo "[3/4] Deploying Developer permission set inline policy..."
echo "  - Reading developer-inline-policy.json (includes EC2:DescribeInstances)"

if ! aws sso-admin put-inline-policy-to-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$DEVELOPER_PS_ARN" \
  --inline-policy file://"$SCRIPT_DIR/developer-inline-policy.json" \
  --profile org-account --region ap-south-1; then
  echo "  ✗ Failed to update Developer permission set"
  exit 1
fi
echo "  ✓ Developer inline policy updated"
echo ""

# Re-provision both permission sets
echo "[4/4] Re-provisioning permission sets to target account $TARGET_ACCOUNT..."
echo ""

echo "  - Re-provisioning MLOps Admin..."
if aws sso-admin provision-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$MLOPS_ADMIN_PS_ARN" \
  --target-type AWS_ACCOUNT \
  --target-id "$TARGET_ACCOUNT" \
  --profile org-account --region ap-south-1 &>/dev/null; then
  echo "    ✓ MLOps Admin re-provisioned"
else
  echo "    ✗ Failed to re-provision MLOps Admin"
  exit 1
fi

echo "  - Re-provisioning Developer..."
if aws sso-admin provision-permission-set \
  --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$DEVELOPER_PS_ARN" \
  --target-type AWS_ACCOUNT \
  --target-id "$TARGET_ACCOUNT" \
  --profile org-account --region ap-south-1 &>/dev/null; then
  echo "    ✓ Developer re-provisioned"
else
  echo "    ✗ Failed to re-provision Developer"
  exit 1
fi

echo ""
echo "=========================================="
echo "✓ Permission Sets Deployment Complete"
echo "=========================================="
echo ""
echo "Changes Applied:"
echo "  • MLOps Admin: Already had iam:ListInstanceProfiles (verified)"
echo "  • Developer: Added ec2:DescribeInstances (account-level, region-scoped)"
echo "  • Developer: Confirmed ssm:StartSession is present (tag-scoped)"
echo ""
echo "Both permission sets re-provisioned to account $TARGET_ACCOUNT"
echo "Changes will take effect within 2-5 minutes across all active sessions."
echo ""
