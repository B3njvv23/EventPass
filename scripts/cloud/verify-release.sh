#!/usr/bin/env bash
set -euo pipefail
: "${AWS_REGION:?}" "${REVISION:?}"
export AWS_DEFAULT_REGION="$AWS_REGION"
mkdir -p target/cloud-evidence
export EVIDENCE_FILE=target/cloud-evidence/compra.json
export API_URL ADMIN_EMAIL ADMIN_PASSWORD
ADMIN_EMAIL=${ADMIN_EMAIL:-admin@eventpass.local}
tf() { terraform -chdir=infra/aws output -raw "$1"; }
API_URL=$(tf api_url)
ADMIN_PASSWORD=$(aws secretsmanager get-secret-value --secret-id "$(tf secret_id)" --query SecretString --output text | jq -er .admin)
node scripts/cloud/smoke.mjs
unset ADMIN_PASSWORD
order=$(jq -er .orden "$EVIDENCE_FILE")
start=$(jq -er '.inicio | sub("\\.[0-9]+Z$";"Z") | fromdateiso8601 * 1000' "$EVIDENCE_FILE")
fn=$(tf function_name)
# El log explícito vincula esa compra con un mensaje de SQS consumido por Java Lambda.
log=target/cloud-evidence/lambda.json
for attempt in {1..30}; do
  aws logs filter-log-events --log-group-name "/aws/lambda/$fn" --start-time "$start" \
    --filter-pattern '"ordenProcesada='"${order}"' mensajeSqs="' --query 'events[].{time:timestamp,message:message}' > "$log"
  jq -e --arg marker "ordenProcesada=$order mensajeSqs=" 'any(.[]; .message | contains($marker))' "$log" >/dev/null && break
  sleep 5
done
jq -e --arg marker "ordenProcesada=$order mensajeSqs=" 'any(.[]; .message | contains($marker))' "$log" >/dev/null || {
  echo 'Falta el log de Lambda asociado a la orden'; exit 1;
}
aws sqs get-queue-attributes --queue-url "$(tf dlq_url)" --attribute-names ApproximateNumberOfMessages > target/cloud-evidence/dlq.json
aws lambda list-event-source-mappings --function-name "$fn" \
  --query 'EventSourceMappings[].{state:State,eventSource:EventSourceArn,batch:BatchSize,response:FunctionResponseTypes}' \
  > target/cloud-evidence/trigger.json
jq -e 'length == 1 and .[0].state == "Enabled" and (.[0].response | index("ReportBatchItemFailures") != null)' target/cloud-evidence/trigger.json >/dev/null
cat "$log"
