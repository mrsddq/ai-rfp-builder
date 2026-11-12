#!/bin/bash
# Whitelist current IP in EKS cluster security group + PublicAccessCidrs for terraform/kubectl access
# Usage: ./scripts/ops/whitelist-my-ip.sh [env]
# Default env: dev

set -e

ENV="${1:-dev}"
REGION="ap-south-1"
ACCOUNT_ID="000000000000"
CLUSTER_NAME="mum-k8s-rfp-builder-${ENV}"

# Ensure AWS_PROFILE is set for negd-iam
export AWS_PROFILE="${AWS_PROFILE:-negd-iam}"

# Get current IP
MY_IP=$(curl -s https://checkip.amazonaws.com | xargs)
echo "Current IP: $MY_IP"
echo "Environment: $ENV"
echo "AWS Profile: $AWS_PROFILE"
echo ""

# Find EKS cluster security group by Kubernetes tag
echo "Finding security group for cluster: $CLUSTER_NAME"
CLUSTER_SG=$(aws ec2 describe-security-groups \
  --region "$REGION" \
  --filters "Name=tag:kubernetes.io/cluster/$CLUSTER_NAME,Values=owned" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null)

if [ -z "$CLUSTER_SG" ] || [ "$CLUSTER_SG" = "None" ]; then
  echo "❌ Could not find cluster security group for $CLUSTER_NAME"
  echo "Available security groups tagged with kubernetes.io/cluster/$CLUSTER_NAME:"
  aws ec2 describe-security-groups --region "$REGION" \
    --filters "Name=tag:kubernetes.io/cluster/$CLUSTER_NAME,Values=*" \
    --query 'SecurityGroups[].{Name:GroupName,ID:GroupId}' \
    --output table
  exit 1
fi

echo "✅ Found security group: $CLUSTER_SG"

# === STEP 1: Add IP to Security Group ===
echo "[1/2] Whitelisting IP in cluster security group..."

# Check if rule already exists in security group
SG_EXISTS=$(aws ec2 describe-security-groups \
  --region "$REGION" \
  --group-ids "$CLUSTER_SG" \
  --query "SecurityGroups[0].IpPermissions[?IpProtocol=='tcp' && FromPort==443].IpRanges[?IpCidr=='${MY_IP}/32'].IpCidr" \
  --output text 2>/dev/null || echo "")

if [ -n "$SG_EXISTS" ]; then
  echo "  ✓ IP already exists in security group rules"
else
  echo "  Adding ingress rule: $MY_IP/32 -> port 443/tcp"
  aws ec2 authorize-security-group-ingress \
    --region "$REGION" \
    --group-id "$CLUSTER_SG" \
    --protocol tcp \
    --port 443 \
    --cidr "${MY_IP}/32" \
    2>/dev/null || echo "  ⚠️  Rule may already exist or error occurred (continuing...)"
fi

# === STEP 2: Add IP to EKS PublicAccessCidrs ===
echo "[2/2] Updating EKS cluster PublicAccessCidrs..."

# Get current PublicAccessCidrs
CURRENT_CIDRS=$(aws eks describe-cluster \
  --name "$CLUSTER_NAME" \
  --region "$REGION" \
  --query 'cluster.resourcesVpcConfig.publicAccessCidrs' \
  --output json)

echo "  Current PublicAccessCidrs: $CURRENT_CIDRS"

# Check if IP is already in the list
if echo "$CURRENT_CIDRS" | grep -q "$MY_IP/32"; then
  echo "  ✓ IP already in PublicAccessCidrs"
else
  echo "  Adding $MY_IP/32 to PublicAccessCidrs..."

  # Create new CIDR list with current IP
  NEW_CIDRS=$(echo "$CURRENT_CIDRS" | jq --arg ip "$MY_IP/32" '. += [$ip] | sort | unique')

  # Update cluster config
  aws eks update-cluster-config \
    --name "$CLUSTER_NAME" \
    --region "$REGION" \
    --resources-vpc-config endpointPublicAccess=true,endpointPrivateAccess=true,publicAccessCidrs=$(echo "$NEW_CIDRS" | jq -r '@csv' | sed 's/"//g') \
    > /dev/null

  echo "  ✓ Update initiated (takes 1-2 minutes)"
fi

echo ""
echo "✅ Whitelisting complete!"
echo ""
echo "Next steps:"
echo "  1. Wait ~2 min for EKS endpoint update to complete"
echo "  2. Run: make tf-plan PROJECT=base-infra ENV=$ENV"
echo "  3. Run: make tf-apply PROJECT=base-infra ENV=$ENV"
