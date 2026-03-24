#!/bin/bash

# Exit on error, undefined variable, and failed pipeline command.
set -euo pipefail

# Default values can be overridden at runtime, e.g. PROJECT_TAG=TeamA ./cleanup_resources.sh
PROJECT_TAG="${PROJECT_TAG:-AutomationLab}"
REGION="${AWS_REGION:-${AWS_DEFAULT_REGION:-us-east-1}}"

echo ""
echo "============================="
echo "EC2 Instance Cleanup"
echo "============================="
echo "Finding instances to terminate..."

INSTANCE_IDS=$(aws ec2 describe-instances \
 --region "$REGION" \
 --filters "Name=tag:Project,Values=$PROJECT_TAG" \
 --query "Reservations[].Instances[].InstanceId" \
 --output text)

if [ -n "$INSTANCE_IDS" ] && [ "$INSTANCE_IDS" != "None" ]; then
  echo "Terminating instances..."
  # Terminate all matching instances and wait for completion before deleting dependencies (like SGs).
  aws ec2 terminate-instances --region "$REGION" --instance-ids $INSTANCE_IDS >/dev/null
  aws ec2 wait instance-terminated --region "$REGION" --instance-ids $INSTANCE_IDS
else
  echo "No instances found"
fi

echo ""
echo "============================="
echo "Security Group Cleanup"
echo "============================="
echo "Finding security groups..."

SG_IDS=$(aws ec2 describe-security-groups \
 --region "$REGION" \
 --filters "Name=tag:Project,Values=$PROJECT_TAG" \
 --query "SecurityGroups[].GroupId" \
 --output text)

if [ -n "$SG_IDS" ] && [ "$SG_IDS" != "None" ]; then
  for sg in $SG_IDS; do
    echo "Deleting security group $sg"
    # Keep going even if a group cannot be deleted immediately (dependency race/permission issue).
    aws ec2 delete-security-group --region "$REGION" --group-id "$sg" || true
  done
fi

echo ""
echo "============================="
echo "Key Pair Cleanup"
echo "============================="
echo "Cleaning up key pairs..."
KEY_PAIRS=$(aws ec2 describe-key-pairs \
  --region "$REGION" \
  --filters "Name=tag:Project,Values=$PROJECT_TAG" \
  --query "KeyPairs[].KeyName" \
  --output text)

if [ -n "$KEY_PAIRS" ] && [ "$KEY_PAIRS" != "None" ]; then
  for kp in $KEY_PAIRS; do
    echo "Deleting key pair: $kp"
    aws ec2 delete-key-pair --region "$REGION" --key-name "$kp" || true
  done
fi

echo ""
echo "============================="
echo "S3 Bucket Cleanup"
echo "============================="
echo "Cleaning up S3 buckets..."

# Returns success if the bucket has tag Project=$PROJECT_TAG.
is_project_bucket() {
  local bucket_name="$1"
  local matching_tag_count

  matching_tag_count=$(aws s3api get-bucket-tagging \
    --bucket "$bucket_name" \
    --query "length(TagSet[?Key=='Project' && Value=='$PROJECT_TAG'])" \
    --output text 2>/dev/null || echo "0")

  [ "$matching_tag_count" != "0" ] && [ "$matching_tag_count" != "None" ]
}

# Deletes all object versions and delete markers in a versioned bucket.
# This loop continues until the bucket has no remaining versions or markers.
delete_all_versions_and_markers() {
  local bucket_name="$1"
  local versions
  local delete_markers

  while true; do
    versions=$(aws s3api list-object-versions \
      --bucket "$bucket_name" \
      --query 'Versions[].[Key,VersionId]' \
      --output text 2>/dev/null || true)

    if [ -n "$versions" ] && [ "$versions" != "None" ]; then
      while IFS=$'\t' read -r key version_id; do
        [ -z "$key" ] && continue
        [ -z "$version_id" ] && continue
        aws s3api delete-object \
          --bucket "$bucket_name" \
          --key "$key" \
          --version-id "$version_id" >/dev/null || true
      done <<< "$versions"
    fi

    delete_markers=$(aws s3api list-object-versions \
      --bucket "$bucket_name" \
      --query 'DeleteMarkers[].[Key,VersionId]' \
      --output text 2>/dev/null || true)

    if [ -n "$delete_markers" ] && [ "$delete_markers" != "None" ]; then
      while IFS=$'\t' read -r key version_id; do
        [ -z "$key" ] && continue
        [ -z "$version_id" ] && continue
        aws s3api delete-object \
          --bucket "$bucket_name" \
          --key "$key" \
          --version-id "$version_id" >/dev/null || true
      done <<< "$delete_markers"
    fi

    if { [ -z "$versions" ] || [ "$versions" = "None" ]; } && { [ -z "$delete_markers" ] || [ "$delete_markers" = "None" ]; }; then
      break
    fi
  done
}

ALL_BUCKETS=$(aws s3api list-buckets --query 'Buckets[].Name' --output text)

# S3 list-buckets has no server-side tag filter, so we check each bucket tag client-side.
for BUCKET in $ALL_BUCKETS; do
  if is_project_bucket "$BUCKET"; then
    echo "Processing tagged bucket: $BUCKET"

    echo "Deleting current objects..."
    # Removes latest/current object versions.
    aws s3 rm "s3://$BUCKET" --recursive >/dev/null 2>&1 || true

    echo "Deleting all versions and delete markers..."
    delete_all_versions_and_markers "$BUCKET"

    echo "Deleting bucket policy..."
    # Policy removal avoids AccessDenied edge cases during delete-bucket.
    aws s3api delete-bucket-policy --bucket "$BUCKET" >/dev/null 2>&1 || true

    echo "Deleting bucket..."
    aws s3api delete-bucket --bucket "$BUCKET"
  fi
done

echo "Cleanup complete."