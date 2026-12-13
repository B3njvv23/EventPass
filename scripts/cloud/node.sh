#!/usr/bin/env bash
# SSM ejecuta este script como root desde la copia autenticada del release en S3.
set -euo pipefail
umask 077
config=release.json
export AWS_DEFAULT_REGION
AWS_DEFAULT_REGION=$(jq -er '.region' "$config")
export AWS_REGION="$AWS_DEFAULT_REGION"
field() { jq -er --arg key "$1" '.[$key]' "$config"; }

mount_data() {
  local expected device signature uuid mount_path=/var/lib/docker/volumes
  expected=$(field volume_id)
  # Las instancias Nitro exponen el ID EBS como serial NVMe, sin el guion.
  device=$(lsblk -ndo PATH,SERIAL | awk -v id="${expected/-/}" '$2 == id {print $1}')
  [[ -b "$device" ]] || { echo "No se encontró el volumen EBS esperado: $expected"; return 1; }
  if mountpoint -q "$mount_path"; then
    [[ "$(findmnt -n -o MAJ:MIN --target "$mount_path")" == "$(lsblk -dn -o MAJ:MIN "$device")" ]]
    return
  fi
  if systemctl is-active --quiet docker; then
    echo 'Docker activo sin el volumen EBS montado. Revisar el manager antes de continuar.'
    return 1
  fi
  signature=$(wipefs --noheadings --output TYPE "$device" | xargs)
  if [[ -z "$signature" ]]; then
    mkfs.xfs "$device"
  elif [[ "$signature" != xfs ]]; then
    echo "Se encontró una firma inesperada en $expected"
    return 1
  fi
  uuid=$(blkid -s UUID -o value "$device")
  mkdir -p "$mount_path" /etc/systemd/system/docker.service.d
  if ! grep -Fq "UUID=$uuid $mount_path " /etc/fstab; then
    printf 'UUID=%s %s xfs defaults 0 0\n' "$uuid" "$mount_path" >> /etc/fstab
  fi
  printf '[Unit]\nRequiresMountsFor=%s\n' "$mount_path" > /etc/systemd/system/docker.service.d/eventpass-volumes.conf
  systemctl daemon-reload
  mount "$mount_path"
}

case "$1" in
  manager-init)
    mount_data
    systemctl enable --now docker
    manager=$(field manager_ip)
    if [[ "$(docker info -f '{{.Swarm.LocalNodeState}}')" == inactive ]]; then
      docker swarm init --advertise-addr "$manager" >/dev/null
    fi
    [[ "$(docker info -f '{{.Swarm.ControlAvailable}}')" == true ]]
    docker node update --label-add eventpass.db=true "$(docker info -f '{{.Swarm.NodeID}}')" >/dev/null
    token_file=$(mktemp)
    trap 'rm -f "$token_file"' EXIT
    docker swarm join-token -q worker | tr -d '\n' > "$token_file"
    aws ssm put-parameter --name /eventpass-ep3/swarm-worker --type SecureString \
      --value "file://$token_file" --overwrite >/dev/null
    ;;
  worker-join)
    systemctl enable --now docker
    manager=$(field manager_ip)
    if [[ "$(docker info -f '{{.Swarm.LocalNodeState}}')" == inactive ]]; then
      token=$(aws ssm get-parameter --name /eventpass-ep3/swarm-worker --with-decryption --query Parameter.Value --output text)
      docker swarm join --token "$token" "$manager:2377" >/dev/null
      unset token
    fi
    [[ "$(docker info -f '{{.Swarm.ControlAvailable}}')" == false ]]
    docker info -f '{{range .Swarm.RemoteManagers}}{{println .Addr}}{{end}}' | grep -Fxq "$manager:2377"
    ;;
  deploy)
    export QUEUE_MODE=sqs STACK_NAME=eventpass GATEWAY_PORT=8080 SWARM_OVERRIDE=infra/aws/lambda-private.yml
    export USUARIOS_REPLICAS=1 EVENTOS_REPLICAS=1 ORDENES_REPLICAS=1 TICKETS_REPLICAS=1 GATEWAY_REPLICAS=1
    export REGISTRY IMAGE_TAG ADMIN_EMAIL SQS_QUEUE_URL
    REGISTRY=$(field registry); IMAGE_TAG=$(field revision)
    ADMIN_EMAIL=$(field admin_email); SQS_QUEUE_URL=$(field queue_url)
    nodes=$(docker node ls --format '{{.Status}} {{.Availability}} {{.ManagerStatus}}')
    if ! awk '$1 == "Ready" && $2 == "Active" {
      if (NF == 2) workers++
      else if ($3 == "Leader" || $3 == "Reachable") managers++
    } END { exit !(managers && workers) }' <<< "$nodes"; then
      echo 'Se necesita un manager y un worker Ready y Active'
      exit 1
    fi
    aws ecr get-login-password | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
    credentials=$(aws secretsmanager get-secret-value --secret-id "$(field secret_id)" --query SecretString --output text)
    for key in jwt internal admin db_{usuarios,eventos,ordenes,tickets} root_{usuarios,eventos,ordenes,tickets}; do
      if ! docker secret inspect "eventpass_$key" >/dev/null 2>&1; then
        jq -jer --arg key "$key" '.[$key]' <<< "$credentials" | docker secret create "eventpass_$key" - >/dev/null
      fi
    done
    unset credentials
    bash scripts/swarm.sh deploy
    # El enrutador puede estar saludable mientras un servicio Spring sigue arrancando.
    for attempt in {1..90}; do
      services=$(docker stack services eventpass --format '{{.Name}} {{.Replicas}} {{.Image}}')
      if awk 'BEGIN { ok=1 } { split($2,r,"/"); if (r[2]<1 || r[1]!=r[2]) ok=0 } END { exit !(NR>=9 && ok) }' <<< "$services" &&
         awk -v sha=":$IMAGE_TAG" '/eventpass-(usuarios|eventos|ordenes|tickets):/ { n++; if (!index($3,sha)) bad=1 } END {exit !(n==4 && !bad)}' <<< "$services"; then
        printf '%s\n' "$services"
        exit 0
      fi
      sleep 5
    done
    docker stack ps eventpass --no-trunc --format '{{.Name}} {{.CurrentState}} {{.Error}}' | head -80 || true
    exit 1
    ;;
  *) echo 'Acción desconocida'; exit 2 ;;
esac
