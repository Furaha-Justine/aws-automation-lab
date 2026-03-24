#!/bin/bash

# Fail fast on errors and undefined variables.
set -euo pipefail

# Defaults (can be overridden at runtime)
PROJECT_TAG="${PROJECT_TAG:-AutomationLab}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"

BUCKET_NAME="${BUCKET_NAME:-devops-lab-bucket-$RANDOM-$RANDOM}"

echo "Creating S3 bucket..."

# us-east-1 does not need LocationConstraint.
if [ "$REGION" = "us-east-1" ]; then
  aws s3api create-bucket \
    --bucket "$BUCKET_NAME" \
    --region "$REGION"
else
  aws s3api create-bucket \
    --bucket "$BUCKET_NAME" \
    --region "$REGION" \
    --create-bucket-configuration "LocationConstraint=$REGION"
fi

echo "Tagging bucket..."

# Tag bucket for easy filtering during cleanup.
aws s3api put-bucket-tagging \
  --bucket "$BUCKET_NAME" \
  --tagging "TagSet=[{Key=Project,Value=$PROJECT_TAG}]"

  
echo "Enabling versioning..."

# Enable versioning to protect against accidental overwrites/deletes.
aws s3api put-bucket-versioning \
  --bucket "$BUCKET_NAME" \
  --versioning-configuration Status=Enabled

echo "Applying bucket policy..."

# Simple public-read policy for lab/demo usage.
cat > policy.json <<EOF
{
 "Version": "2012-10-17",
 "Statement": [
   {
     "Sid": "PublicRead",
     "Effect": "Allow",
     "Principal": "*",
     "Action": "s3:GetObject",
     "Resource": "arn:aws:s3:::$BUCKET_NAME/*"
   }
 ]
}
EOF

echo "Disabling block public access..."
# Allow public policy to take effect for this lab bucket.
aws s3api put-public-access-block \
  --bucket "$BUCKET_NAME" \
  --public-access-block-configuration "BlockPublicAcls=false,IgnorePublicAcls=false,BlockPublicPolicy=false,RestrictPublicBuckets=false"

aws s3api put-bucket-policy \
  --bucket "$BUCKET_NAME" \
  --policy file://policy.json

echo "Creating sample file..."
# Create and upload a test object.
echo "Welcome to DevOps Automation Lab" > welcome.txt

echo "Uploading sample file..."

aws s3 cp welcome.txt "s3://$BUCKET_NAME/"

echo "S3 Bucket Created: $BUCKET_NAME"

rm -f policy.json welcome.txt