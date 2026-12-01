#!/usr/bin/env bash
# Se ejecuta desde Actions o una terminal autorizada con credenciales de sesión.
set -euo pipefail
: "${AWS_REGION:?}" "${ARTIFACT_BUCKET:?}" "${REVISION:?}"
export AWS_DEFAULT_REGION="$AWS_REGION"
[[ "$REVISION" =~ ^[0-9a-f]{40}$ ]]
action="${1:-all}"
case "$action" in
  all|provision|publish|deploy) ;;
  *) echo 'Uso: release.sh [all|provision|publish|deploy]' >&2; exit 2 ;;
esac

account=$(aws sts get-caller-identity --query Account --output text)
if [[ -n "${TF_VAR_expected_account_id:-}" && "$account" != "$TF_VAR_expected_account_id" ]]; then
  echo 'La sesión AWS pertenece a una cuenta distinta de la configurada' >&2
  exit 1
fi
aws s3api head-bucket --bucket "$ARTIFACT_BUCKET" --expected-bucket-owner "$account"
versioning=$(aws s3api get-bucket-versioning --bucket "$ARTIFACT_BUCKET" --query Status --output text)
[[ "$versioning" == Enabled ]] || { echo 'Activa versionado S3 con bootstrap.sh'; exit 1; }
terraform -chdir=infra/aws init -input=false -lockfile=readonly \
  -backend-config="bucket=$ARTIFACT_BUCKET" -backend-config="region=$AWS_REGION"

provision() (
  : "${LAMBDA_JAR:?}"
  [[ -s "$LAMBDA_JAR" ]] || { echo "Falta el JAR Lambda: $LAMBDA_JAR" >&2; return 1; }
  export TF_VAR_region="$AWS_REGION" TF_VAR_artifact_bucket="$ARTIFACT_BUCKET"
  export TF_VAR_lambda_key="eventpass/releases/$REVISION/lambda.jar"
  export TF_VAR_lambda_version
  TF_VAR_lambda_version=$(aws s3api put-object --bucket "$ARTIFACT_BUCKET" --key "$TF_VAR_lambda_key" \
    --body "$LAMBDA_JAR" --query VersionId --output text)
  [[ "$TF_VAR_lambda_version" != None && "$TF_VAR_lambda_version" != null ]]
  plan=$(mktemp)
  trap 'rm -f "$plan"' EXIT
  terraform -chdir=infra/aws plan -input=false -lock-timeout=5m -out="$plan"
  terraform -chdir=infra/aws apply -input=false "$plan"
)

publish() (
  local registry service repo lookup
  registry=$(terraform -chdir=infra/aws output -raw registry)
  aws ecr get-login-password | docker login --username AWS --password-stdin "$registry"
  lookup=$(mktemp)
  trap 'rm -f "$lookup"' EXIT
  for service in usuarios eventos ordenes tickets; do
    repo="eventpass-$service"
    # Una etiqueta inmutable puede existir si el despliegue anterior quedó a medias.
    if ! aws ecr describe-images --repository-name "$repo" --image-ids "imageTag=$REVISION" >/dev/null 2>"$lookup"; then
      if ! grep -q ImageNotFoundException "$lookup"; then cat "$lookup" >&2; return 1; fi
      docker build --label "org.opencontainers.image.revision=$REVISION" -t "$registry/$repo:$REVISION" "$service"
      docker push "$registry/$repo:$REVISION"
    fi
    aws ecr describe-images --repository-name "$repo" --image-ids "imageTag=$REVISION" \
      --query 'imageDetails[0].[repositoryName,imageTags[0],imageDigest]' --output text
  done
)

case "$action" in
  all) provision; publish; bash scripts/cloud/deploy.sh ;;
  provision) provision ;;
  publish) publish ;;
  deploy) bash scripts/cloud/deploy.sh ;;
esac
