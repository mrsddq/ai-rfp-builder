#!/bin/bash
#
# Validate JSON permission set files
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "Validating permission set JSON files..."
echo ""

for file in devops-mlops-permission-set.json developer-permission-set.json; do
  if ! python3 << EOF
import json
try:
  with open('$SCRIPT_DIR/$file') as f:
    json.load(f)
  print("✓ $file is valid JSON")
except json.JSONDecodeError as e:
  print("✗ $file has JSON syntax error:", e)
  exit(1)
EOF
  then
    exit 1
  fi
done

echo ""
echo "Checking for required permissions..."
echo ""

# Check MLOps Admin has iam:ListInstanceProfiles
if grep -q '"iam:ListInstanceProfiles"' "$SCRIPT_DIR/devops-mlops-permission-set.json"; then
  echo "✓ MLOps Admin: iam:ListInstanceProfiles present"
else
  echo "✗ MLOps Admin: iam:ListInstanceProfiles MISSING"
  exit 1
fi

if grep -q '"iam:ListInstanceProfilesForRole"' "$SCRIPT_DIR/devops-mlops-permission-set.json"; then
  echo "✓ MLOps Admin: iam:ListInstanceProfilesForRole present"
else
  echo "✗ MLOps Admin: iam:ListInstanceProfilesForRole MISSING"
  exit 1
fi

# Check Developer has ec2:DescribeInstances
if grep -q '"ec2:DescribeInstances"' "$SCRIPT_DIR/developer-permission-set.json"; then
  echo "✓ Developer: ec2:DescribeInstances present"
else
  echo "✗ Developer: ec2:DescribeInstances MISSING"
  exit 1
fi

if grep -q '"ec2:DescribeInstanceStatus"' "$SCRIPT_DIR/developer-permission-set.json"; then
  echo "✓ Developer: ec2:DescribeInstanceStatus present"
else
  echo "✗ Developer: ec2:DescribeInstanceStatus MISSING"
  exit 1
fi

# Check Developer has ssm:StartSession
if grep -q '"ssm:StartSession"' "$SCRIPT_DIR/developer-permission-set.json"; then
  echo "✓ Developer: ssm:StartSession present"
else
  echo "✗ Developer: ssm:StartSession MISSING"
  exit 1
fi

echo ""
echo "✓ All required permissions validated"
