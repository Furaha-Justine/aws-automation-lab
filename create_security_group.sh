#!/bin/bash

set -euo pipefail

GROUP_NAME="${GROUP_NAME:-devops-sg}"
DESCRIPTION="${DESCRIPTION:-Security group for automation lab}"
PROJECT_TAG="${PROJECT_TAG:-AutomationLab}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"

# Check if security group already exists
echo "Checking for existing security group: $GROUP_NAME..."

SG_ID=$(aws ec2 describe-security-groups \
  --region "$REGION" \
  --filters "Name=group-name,Values=$GROUP_NAME" \
  --query 'SecurityGroups[0].GroupId' \
  --output text 2>/dev/null || echo "None")

if [[ "$SG_ID" != "None" && -n "$SG_ID" ]]; then
  echo "Security group already exists: $SG_ID"
else
  echo "Creating new security group: $GROUP_NAME..."
  SG_ID=$(aws ec2 create-security-group \
    --region "$REGION" \
    --group-name "$GROUP_NAME" \
    --description "$DESCRIPTION" \
    --tag-specifications "ResourceType=security-group,Tags=[{Key=Project,Value=$PROJECT_TAG}]" \
    --query 'GroupId' \
    --output text)
  echo "Security group created: $SG_ID"
fi

echo "Configuring ingress rules..."

# Add SSH rule (idempotent - ignore if already exists)
echo "Authorizing SSH port 22..."
aws ec2 authorize-security-group-ingress \
  --region "$REGION" \
  --group-id "$SG_ID" \
  --protocol tcp \
  --port 22 \
  --cidr 0.0.0.0/0 \
  2>/dev/null || echo "SSH rule already exists or cannot be added"

# Add HTTP rule (idempotent - ignore if already exists)
echo "Authorizing HTTP port 80..."
aws ec2 authorize-security-group-ingress \
  --region "$REGION" \
  --group-id "$SG_ID" \
  --protocol tcp \
  --port 80 \
  --cidr 0.0.0.0/0 \
  2>/dev/null || echo "HTTP rule already exists or cannot be added"

# Ensure tags are set
echo "Ensuring project tags..."
aws ec2 create-tags \
  --region "$REGION" \
  --resources "$SG_ID" \
  --tags "Key=Project,Value=$PROJECT_TAG" "Key=Name,Value=$GROUP_NAME" \
  2>/dev/null || true

echo ""
echo "Security Group Details:"
echo "Group ID: $SG_ID"
echo "Group Name: $GROUP_NAME"
echo ""
echo "Ingress Rules:"
aws ec2 describe-security-groups \
  --region "$REGION" \
  --group-ids "$SG_ID" \
  --query "SecurityGroups[0].IpPermissions[*].[IpProtocol,FromPort,ToPort,IpRanges[0].CidrIp]" \
  --output table

echo ""
echo "Security group configured successfully."