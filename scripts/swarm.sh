#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
stack="${STACK_NAME:-eventpass}"
services=(usuarios eventos ordenes tickets)
secrets=(jwt internal admin)
for service in "${services[@]}"; do secrets+=("db_$service" "root_$service"); done

die() { printf '%s\n' "$*" >&2; exit 1; }

local_secrets() {
    # Solo el propietario atraviesa el directorio. Los archivos montados son legibles por el UID del contenedor.
    umask 077
    mkdir -p .secrets
    chmod 700 .secrets
    for suffix in "${secrets[@]}"; do
        file=".secrets/eventpass_$suffix"
        if [[ ! -e "$file" ]]; then
            (set -o noclobber; tr -d '\r\n' < <(openssl rand -hex 32) > "$file")
        fi
        [[ -s "$file" ]] || die "Archivo vacío: $file"
        chmod 444 "$file"
    done
    echo "Secretos locales listos en .secrets/."
}

require_manager() {
    [[ "$(docker info --format '{{.Swarm.ControlAvailable}}')" == true ]] || die "Ejecuta esta operación en un manager activo."
}

require_images() {
    [[ -n "${REGISTRY:-}" && -n "${IMAGE_TAG:-}" ]] || die "Faltan REGISTRY e IMAGE_TAG."
}

db_nodes() {
    docker node ls --filter 'node.label=eventpass.db=true' --format '{{.ID}}'
}

wait_for_services() {
    local deadline=$((SECONDS + ${DEPLOY_TIMEOUT:-900})) name counts state ready observed
    while (( SECONDS < deadline )); do
        ready=true
        observed=0
        while read -r name counts; do
            [[ -n "$name" ]] || continue
            observed=$((observed + 1))
            state=$(docker service inspect --format '{{if .UpdateStatus}}{{.UpdateStatus.State}}{{end}}' "$name")
            case "$state" in
                paused|rollback_started|rollback_paused|rollback_completed) die "$name: $state. Revisa docker service ps --no-trunc $name." ;;
                updating) ready=false ;;
            esac
            [[ "${counts%/*}" == "${counts#*/}" ]] || ready=false
        done < <(docker stack services "$stack" --format '{{.Name}} {{.Replicas}}')
        if [[ "$ready" == true && "$observed" -ge 9 ]]; then
            docker stack services "$stack"
            return
        fi
        sleep 5
    done
    docker stack ps "$stack" --no-trunc >&2
    die "El stack no convergió antes del límite de tiempo."
}

case "${1:-}" in
    local-secrets)
        local_secrets
        ;;
    init)
        state=$(docker info --format '{{.Swarm.LocalNodeState}}')
        if [[ "$state" == inactive ]]; then
            : "${MANAGER_ADDRESS:?Define MANAGER_ADDRESS con la IP privada estable del manager.}"
            docker swarm init --advertise-addr "$MANAGER_ADDRESS" >/dev/null
        fi
        require_manager
        nodes=$(db_nodes)
        if [[ -z "$nodes" ]]; then
            docker node update --label-add eventpass.db=true "$(docker info --format '{{.Swarm.NodeID}}')" >/dev/null
        fi
        docker node ls
        ;;
    join)
        : "${MANAGER_ADDRESS:?Define MANAGER_ADDRESS con la IP privada del manager.}"
        : "${SWARM_TOKEN:?Proporciona el token de incorporación del cluster.}"
        [[ "$(docker info --format '{{.Swarm.LocalNodeState}}')" == inactive ]] || die "El nodo ya pertenece a un Swarm. Verifica docker node ls en el manager."
        docker swarm join --token "$SWARM_TOKEN" "$MANAGER_ADDRESS:2377"
        ;;
    secrets)
        require_manager
        for suffix in "${secrets[@]}"; do
            name="eventpass_$suffix"
            if ! docker secret inspect "$name" >/dev/null 2>&1; then
                [[ -s ".secrets/$name" ]] || die "Falta .secrets/$name; ejecuta local-secrets o usa secretos aprovisionados."
                docker secret create "$name" ".secrets/$name" >/dev/null
            fi
        done
        echo "Secretos de Swarm listos."
        ;;
    publish)
        require_images
        for service in "${services[@]}"; do
            image="$REGISTRY/eventpass-$service:$IMAGE_TAG"
            docker build -t "$image" "./$service"
            docker push "$image"
        done
        ;;
    deploy)
        require_manager
        require_images
        nodes=$(db_nodes)
        [[ -n "$nodes" && "$nodes" != *$'\n'* ]] || die "Debe haber exactamente un nodo con la etiqueta eventpass.db=true para conservar los cuatro volúmenes locales."
        config_hash=$(sha256sum deploy/swarm/nginx.conf)
        export NGINX_CONFIG_VERSION="${config_hash:0:16}" STACK_NAME="$stack"
        manifests=(-c deploy/swarm/stack.yml)
        if [[ -n "${SWARM_OVERRIDE:-}" ]]; then manifests+=(-c "$SWARM_OVERRIDE"); fi
        docker stack config "${manifests[@]}" >/dev/null
        docker stack deploy --with-registry-auth "${manifests[@]}" "$stack"
        wait_for_services
        ;;
    scale)
        require_manager
        case "${2:-}" in usuarios|eventos|ordenes|tickets|gateway) ;; *) die "Servicio escalable: usuarios, eventos, ordenes, tickets o gateway." ;; esac
        [[ "${3:-}" =~ ^[1-9][0-9]*$ ]] || die "Proporciona un número entero positivo de réplicas."
        scale_args=()
        if [[ "$(docker service scale --help)" == *--detach* ]]; then
            scale_args+=(--detach=true)
        fi
        docker service scale "${scale_args[@]}" "${stack}_$2=$3"
        wait_for_services
        ;;
    smoke)
        gateway="${BASE_URL:-http://127.0.0.1:${GATEWAY_PORT:-8080}}"
        for entry in '200 /healthz' '401 /api/usuarios/me' '401 /api/eventos' '401 /api/ordenes' '401 /api/tickets' '404 /internal/ordenes/1/procesar' '404 /actuator/health'; do
            read -r expected route <<< "$entry"
            actual=$(curl --silent --show-error --output /dev/null --write-out '%{http_code}' --max-time 10 "${gateway%/}$route")
            [[ "$expected" == "$actual" ]] || die "$route devolvió $actual; se esperaba $expected."
            printf '%s %s\n' "$actual" "$route"
        done
        ;;
    *)
        die "Uso: bash scripts/swarm.sh local-secrets | init | join | secrets | publish | deploy | scale SERVICIO REPLICAS | smoke"
        ;;
esac
