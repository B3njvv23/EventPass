#!/usr/bin/env bash
# Requiere sesión AWS, Terraform ya aplicado y cuatro imágenes ECR con la revisión.
set -euo pipefail
: "${AWS_REGION:?}" "${ARTIFACT_BUCKET:?}" "${REVISION:?}"
[[ "$REVISION" =~ ^[0-9a-f]{40}$ ]] || { echo 'Se requiere el SHA completo'; exit 2; }
export AWS_DEFAULT_REGION="$AWS_REGION"
release="eventpass/releases/$REVISION/${GITHUB_RUN_ID:-local}-${GITHUB_RUN_ATTEMPT:-$(date +%s)}"
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
tf() { terraform -chdir=infra/aws output -raw "$1"; }
manager=$(tf manager_id)
worker=$(tf worker_id)

# Learner Lab puede detener las EC2 entre sesiones. Reanuda solo las del stack.
nodes=("$manager" "$worker")
states=$(aws ec2 describe-instances --instance-ids "${nodes[@]}" \
  --query 'Reservations[].Instances[].[InstanceId,State.Name]' --output text)
for node in "${nodes[@]}"; do
  state=$(awk -v id="$node" '$1 == id {print $2}' <<< "$states")
  case "$state" in
    stopping)
      aws ec2 wait instance-stopped --instance-ids "$node"
      aws ec2 start-instances --instance-ids "$node" >/dev/null
      ;;
    stopped) aws ec2 start-instances --instance-ids "$node" >/dev/null ;;
    running|pending) ;;
    *) echo "Estado de la instancia $node: ${state:-desconocido}" >&2; exit 1 ;;
  esac
done
aws ec2 wait instance-running --instance-ids "${nodes[@]}"

jq -n --arg region "$AWS_REGION" --arg revision "$REVISION" --arg registry "$(tf registry)" \
  --arg admin_email "${ADMIN_EMAIL:-admin@eventpass.local}" --arg queue_url "$(tf queue_url)" \
  --arg secret_id "$(tf secret_id)" --arg manager_ip "$(tf manager_ip)" --arg volume_id "$(tf volume_id)" \
  '$ARGS.named' > "$temp/release.json"
tar -czf "$temp/release.tgz" deploy/swarm/stack.yml deploy/swarm/nginx.conf \
  infra/aws/lambda-private.yml scripts/swarm.sh scripts/cloud/node.sh -C "$temp" release.json
aws s3 cp --only-show-errors "$temp/release.tgz" "s3://$ARTIFACT_BUCKET/$release/swarm.tgz"
bundle_hash=$(sha256sum "$temp/release.tgz" | cut -d' ' -f1)

run_node() {
  local instance="$1" action="$2" online status command_id commands result
  for attempt in {1..90}; do
    online=$(aws ssm describe-instance-information --filters "Key=InstanceIds,Values=$instance" \
      --query 'InstanceInformationList[0].PingStatus' --output text)
    [[ "$online" == Online ]] && break
    sleep 5
  done
  [[ "$online" == Online ]] || { echo "SSM no disponible en $instance"; return 1; }
  commands=$(cat <<EOF
set -eu
umask 077
stage=\$(mktemp -d)
trap 'rm -rf "\$stage"' EXIT
cd "\$stage"
aws s3 cp --only-show-errors 's3://$ARTIFACT_BUCKET/$release/swarm.tgz' release.tgz --region '$AWS_REGION'
echo '$bundle_hash  release.tgz' | sha256sum --check --status
tar -xzf release.tgz
if ! rpm -q docker jq xfsprogs >/dev/null; then dnf install -y docker jq xfsprogs >/var/log/eventpass-packages.log; fi
bash scripts/cloud/node.sh '$action'
EOF
)
  jq -n --arg cmd "$commands" '{commands:[$cmd],executionTimeout:["1200"]}' > "$temp/ssm.json"
  command_id=$(aws ssm send-command --document-name AWS-RunShellScript --instance-ids "$instance" \
    --comment "EventPass $action ${REVISION:0:12}" --parameters "file://$temp/ssm.json" \
    --query Command.CommandId --output text)
  echo "SSM $action $instance $command_id"
  # El waiter estándar termina a los ~100 s, antes de que arranque MySQL por primera vez.
  for attempt in {1..255}; do
    if result=$(aws ssm get-command-invocation --command-id "$command_id" --instance-id "$instance" 2>"$temp/ssm.err"); then
      status=$(jq -r .Status <<< "$result")
      case "$status" in
        Success) jq -r .StandardOutputContent <<< "$result"; return 0 ;;
        Pending|InProgress|Delayed) ;;
        *) jq -r '.Status,.StandardErrorContent,.StandardOutputContent' <<< "$result"; return 1 ;;
      esac
    elif ! grep -q InvocationDoesNotExist "$temp/ssm.err"; then
      cat "$temp/ssm.err" >&2
      return 1
    fi
    sleep 5
  done
  echo "SSM superó el tiempo de espera: $command_id"
  return 1
}

run_node "$manager" manager-init
run_node "$worker" worker-join
run_node "$manager" deploy
