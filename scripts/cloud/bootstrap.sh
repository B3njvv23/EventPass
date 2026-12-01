#!/usr/bin/env bash
# Una vez por cuenta y región, desde CloudShell con la sesión del laboratorio activa.
set -euo pipefail
region=${AWS_REGION:-us-east-1}
export AWS_DEFAULT_REGION="$region"
account=$(aws sts get-caller-identity --query Account --output text)
bucket="eventpass-ep3-${account}-${region}"
if ! aws s3api head-bucket --bucket "$bucket" --expected-bucket-owner "$account" 2>/dev/null; then
  args=(--bucket "$bucket" --region "$region")
  [[ "$region" == us-east-1 ]] || args+=(--create-bucket-configuration "LocationConstraint=$region")
  aws s3api create-bucket "${args[@]}" >/dev/null
fi
aws s3api put-public-access-block --bucket "$bucket" --expected-bucket-owner "$account" \
  --public-access-block-configuration BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
aws s3api put-bucket-versioning --bucket "$bucket" --expected-bucket-owner "$account" --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$bucket" --expected-bucket-owner "$account" \
  --server-side-encryption-configuration '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
echo "ARTIFACT_BUCKET=$bucket"
