#!/bin/bash

# Fail fast on errors and undefined variables.
set -euo pipefail

# Defaults (can be overridden: PROJECT_TAG=TeamA ./create_ec2.sh)
PROJECT_TAG="${PROJECT_TAG:-AutomationLab}"
KEY_NAME="${KEY_NAME:-devops-key-$(date +%s)}"
INSTANCE_TYPE="${INSTANCE_TYPE:-t2.micro}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"

echo "Creating key pair..."

# Create a new key pair and save private key locally.
aws ec2 create-key-pair \
  --region "$REGION" \
  --key-name "$KEY_NAME" \
  --tag-specifications "ResourceType=key-pair,Tags=[{Key=Project,Value=$PROJECT_TAG}]" \
  --query 'KeyMaterial' \
  --output text > "${KEY_NAME}.pem"

chmod 400 "${KEY_NAME}.pem"

echo "Finding latest Amazon Linux 2 AMI..."

# Pick the most recent Amazon Linux 2 AMI in the selected region.
AMI_ID=$(aws ec2 describe-images \
  --region "$REGION" \
  --owners amazon \
  --filters "Name=name,Values=amzn2-ami-hvm-*-x86_64-gp2" \
  --query "Images | sort_by(@, &CreationDate) | [-1].ImageId" \
  --output text)

echo "AMI: $AMI_ID"

echo "Getting security group..."

# Reuse the expected security group created by create_security_group.sh.
SG_ID=$(aws ec2 describe-security-groups \
  --region "$REGION" \
  --filters Name=group-name,Values=devops-sg \
  --query 'SecurityGroups[0].GroupId' \
  --output text)

if [ "$SG_ID" == "None" ] || [ -z "$SG_ID" ]; then
  echo "Error: Security group 'devops-sg' not found!"
  echo "Run create_security_group.sh first."
  exit 1
fi

echo "Using Security Group: $SG_ID"

echo "Launching EC2 instance..."

# Launch one tagged instance and attach the security group.
INSTANCE_ID=$(aws ec2 run-instances \
  --region "$REGION" \
  --image-id "$AMI_ID" \
  --count 1 \
  --instance-type "$INSTANCE_TYPE" \
  --key-name "$KEY_NAME" \
  --security-group-ids "$SG_ID" \
  --tag-specifications "ResourceType=instance,Tags=[{Key=Project,Value=$PROJECT_TAG}]" \
  --query 'Instances[0].InstanceId' \
  --output text)

echo "Waiting for instance to run..."

# Wait until instance is running before reading public IP.
aws ec2 wait instance-running --region "$REGION" --instance-ids "$INSTANCE_ID"

PUBLIC_IP=$(aws ec2 describe-instances \
  --region "$REGION" \
  --instance-ids "$INSTANCE_ID" \
  --query "Reservations[0].Instances[0].PublicIpAddress" \
  --output text)

echo "EC2 Instance Created"
echo "Instance ID: $INSTANCE_ID"
echo "Public IP: $PUBLIC_IP"
echo "Key Pair: $KEY_NAME.pem"










