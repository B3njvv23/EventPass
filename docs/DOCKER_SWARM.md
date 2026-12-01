# EventPass con Docker Compose y Swarm

Compose permite probar en un equipo los mismos cuatro servicios Java 21, sus bases MySQL 8.4 y el gateway que se distribuyen en Swarm. El único puerto publicado por el despliegue base es el 8080 del gateway. Compose lo enlaza a 127.0.0.1. Para el ingreso público en AWS, el balanceador y las reglas de red se configuran en la infraestructura del proyecto.

| Ruta en el gateway | Destino interno |
|---|---|
| `/api/auth`, `/api/usuarios` y sus subrutas | usuarios:8081 |
| `/api/eventos` y sus subrutas | eventos:8082 |
| `/api/ordenes` y sus subrutas | ordenes:8083 |
| `/api/tickets` y sus subrutas | tickets:8084 |
| `/healthz` | Estado del proceso Nginx |
| `/internal/*`, `/actuator/*`, demás rutas | HTTP 404 |

Nginx elimina `X-Internal-Key` de las peticiones externas. Cada API sigue comprobando el JWT y los permisos de la operación. Su healthcheck interno consulta `/actuator/health/readiness` e incluye la base. Cada MySQL valida que su usuario de aplicación pueda ejecutar una consulta en su propia base. Las cinco redes separan el tráfico entre APIs del acceso de cada API a su base.

## Arranque local

Usar Docker con contenedores Linux, el complemento Compose y Git Bash (en Windows). En PowerShell, situarse en la raíz. Si Docker Desktop está instalado por usuario y `docker` no aparece en el PATH, ejecutar primero `$env:Path = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:Path"`.

```powershell
.\scripts\swarm.ps1 local-secrets
docker compose config -q
docker compose up --build -d --wait --wait-timeout 420
docker compose ps
.\scripts\swarm.ps1 smoke
pwsh -File .\scripts\verify-compose.ps1
```

En Linux, sustituir las invocaciones a `.\scripts\swarm.ps1` por `bash scripts/swarm.sh`. El script genera once valores aleatorios bajo `.secrets/`, los conserva al repetir la operación y los excluye de Git. Cada MySQL usa credenciales distintas para administración y aplicación. Las APIs reciben `DB_PASSWORD`, `JWT_SECRET` e `INTERNAL_KEY` como archivos en `/run/secrets`. Únicamente usuarios recibe `ADMIN_PASSWORD`. En Linux, el directorio padre tiene modo 0700 y los archivos son legibles para los usuarios sin privilegios dentro del contenedor.

El usuario STAFF inicial es `admin@eventpass.local`. Se puede establecer `ADMIN_EMAIL` antes del primer arranque. La clave se encuentra en `.secrets/eventpass_admin`. Para iniciar sesión en PowerShell sin mostrarla en la terminal ni imprimir el token:

```powershell
$puerto = if ($env:GATEWAY_PORT) { $env:GATEWAY_PORT } else { '8080' }
$correo = if ($env:ADMIN_EMAIL) { $env:ADMIN_EMAIL } else { 'admin@eventpass.local' }
$cuerpo = @{ email = $correo; password = (Get-Content -Raw .secrets/eventpass_admin).Trim() } | ConvertTo-Json
$sesion = Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$puerto/api/auth/login" -ContentType application/json -Body $cuerpo
Invoke-RestMethod -Uri "http://127.0.0.1:$puerto/api/usuarios/me" -Headers @{ Authorization = "Bearer $($sesion.accessToken)" }
```

`GATEWAY_PORT` cambia el puerto del host. Compose usa `QUEUE_MODE=local` por defecto para que órdenes procese los trabajos pendientes en segundo plano. `QUEUE_MODE=manual` permite procesar la compra desde `POST /api/ordenes/{id}/procesar`. Para `sqs`, configurar también `SQS_QUEUE_URL`, `AWS_REGION` y una identidad AWS con permisos. El despliegue AWS documenta el acceso privado de Lambda a órdenes.

`verify-compose.ps1` usa PowerShell 7 y recorre los cuatro servicios por el gateway. Crea un comprador y un evento de prueba, repite la orden para comprobar idempotencia, espera la confirmación asíncrona local y comprueba aforo, emisión e ingreso. Conserva esos registros en los volúmenes de Compose para inspección. El script `smoke` comprueba el enrutamiento y los códigos de acceso sin crear registros.

`docker compose stop` detiene el entorno y `docker compose start` reanuda los mismos contenedores. `docker compose down` conserva los cuatro volúmenes de datos. Mantener los archivos de claves correspondientes a esos volúmenes. La imagen oficial de MySQL inicializa sus usuarios al crear cada directorio de datos.

## Crear el clúster

En un laboratorio usar al menos dos hosts Linux con Docker Engine instalado y conectividad entre sus IP privadas. Un manager coordina el estado deseado y un worker ejecuta tareas. Swarm también puede asignar tareas al manager. Para tolerar la pérdida de un manager en un entorno de alta disponibilidad se necesitan tres managers. La persistencia de las bases de este ejemplo depende del nodo de datos y de sus volúmenes.

Permitir TCP 2377, TCP y UDP 7946 y UDP 4789 entre los nodos. Restringir el puerto publicado del gateway a los clientes o al balanceador autorizados. El registro de imágenes debe ser accesible desde cada nodo.

En el manager, desde la raíz:

```bash
export MANAGER_ADDRESS=10.0.1.10
bash scripts/swarm.sh init
docker node ls
docker node ls --filter node.label=eventpass.db=true
```

`init` inicializa Swarm cuando el motor está inactivo y aplica la etiqueta `eventpass.db=true` al manager si el clúster aún no tiene nodo de datos. Sólo un nodo puede tener esa etiqueta en este despliegue. Los cuatro MySQL tienen una réplica, cada uno con un volumen propio en ese nodo. Si se pierde ese disco hay que restaurar desde copia de seguridad. Mover la etiqueta a una máquina con volúmenes vacíos iniciaría bases nuevas.

Obtener el token para worker en una terminal privada del manager con `docker swarm join-token -q worker` y transferirlo al operador por un canal privado. En el worker:

```bash
export MANAGER_ADDRESS=10.0.1.10
read -rsp 'Token de incorporación: ' SWARM_TOKEN; echo
export SWARM_TOKEN
bash scripts/swarm.sh join
unset SWARM_TOKEN
```

Para incorporar otro manager, obtener el token de rol `manager` y ejecutar la misma acción `join` en ese host. En el manager inicial, `docker node ls` debe mostrar los nodos esperados con estado `Ready` y disponibilidad `Active`.

## Publicar y desplegar la versión

En una máquina de construcción, autenticar el cliente con `docker login` en el registro elegido. Preparar los repositorios si el registro lo exige. `REGISTRY` representa el host y, en su caso, el namespace del registro. Usar etiquetas únicas por versión.

```bash
export REGISTRY=registry.example.org/equipo
export IMAGE_TAG="$(git rev-parse --short=12 HEAD)"
bash scripts/swarm.sh publish
```

Los cuatro Dockerfiles compilan con Maven y Java 21 y separan dependencias, cargador y aplicación en capas. El runtime usa Eclipse Temurin JRE 21 con UID 10001. La caché de BuildKit conserva dependencias de Maven y `.dockerignore` limita el contexto al POM y el código de producción. La compilación de imágenes empaqueta la aplicación. La ejecución de pruebas Java está en el flujo de CI del proyecto.

Desde el manager, usar los mismos `REGISTRY` e `IMAGE_TAG` que en el paso anterior:

```bash
export REGISTRY=registry.example.org/equipo
export IMAGE_TAG='reemplazar-por-la-etiqueta-publicada'
bash scripts/swarm.sh local-secrets
bash scripts/swarm.sh secrets
bash scripts/swarm.sh deploy
docker stack services eventpass
docker stack ps eventpass
bash scripts/swarm.sh smoke
```

Sustituir el marcador de la etiqueta en el comando anterior. Si un gestor externo ya creó los once secretos de Swarm, se puede pasar directamente a `deploy`. El script carga `deploy/swarm/stack.yml` en formato Compose v3.9, calcula la versión de la configuración Nginx por contenido, envía al clúster la autenticación del registro y espera que converjan los nueve servicios. `SWARM_OVERRIDE` admite un segundo manifiesto, por ejemplo el de conectividad privada AWS. `STACK_NAME` cambia el nombre del stack. Los nombres externos de los secretos siguen siendo `eventpass_*`.

El gateway y las cuatro APIs solicitan dos réplicas cada uno por defecto. Para un laboratorio pequeño se puede exportar `USUARIOS_REPLICAS=1 EVENTOS_REPLICAS=1 ORDENES_REPLICAS=1 TICKETS_REPLICAS=1 GATEWAY_REPLICAS=1` antes de desplegar. Cada API y cada base tiene un límite de 600 MiB en el stack. Las reservas de memoria de las APIs son de 256 MiB. `docker service ps` permite ver las tareas que todavía esperan recursos.

## Escalado y recuperación

En el manager:

```bash
docker service ps eventpass_eventos
bash scripts/swarm.sh scale eventos 3
docker service ls --filter name=eventpass_eventos
docker service ps eventpass_eventos --filter desired-state=running
bash scripts/swarm.sh smoke
bash scripts/swarm.sh scale eventos 2
```

La columna `NODE` permite comprobar la distribución real. Verificar que el número de tareas activas coincide con el objetivo y que el gateway devuelve los códigos esperados mientras cambia la cantidad de réplicas. La acción `scale` acepta los cuatro servicios Java o el gateway. En el siguiente despliegue se vuelven a aplicar los valores del manifiesto y las variables `*_REPLICAS`.

Para registrar la continuidad durante la subida y la bajada, iniciar sesión como comprador de prueba en la misma instalación. En una terminal Bash, introducir su JWT mediante `read` sin mostrarlo. El ensayo hace una consulta autenticada cada segundo y agrupa los códigos observados en las tres fases. Requiere las herramientas `curl`, `awk` y `sort`.

```bash
(
    set -euo pipefail
    umask 077
    auth=$(mktemp)
    evidence=$(mktemp)
    trap 'rm -f "$auth" "$evidence"' EXIT
    read -rsp 'JWT del comprador: ' jwt; echo
    printf 'Authorization: Bearer %s\n' "$jwt" > "$auth"
    unset jwt
    gateway="${BASE_URL:-http://127.0.0.1:${GATEWAY_PORT:-8080}}"

    probe() {
        status=$(curl -s --max-time 5 -o /dev/null -w '%{http_code}' \
            -H "@$auth" "${gateway%/}/api/eventos?page=0&size=5") || status=000
        printf '%s %s %s\n' "$1" "$2" "$status" >> "$evidence"
    }

    for replicas in 3 2; do
        for _ in {1..5}; do probe "$replicas" antes; sleep 1; done
        bash scripts/swarm.sh scale eventos "$replicas" &
        scale_pid=$!
        probe "$replicas" durante
        while kill -0 "$scale_pid" 2>/dev/null; do
            sleep 1
            probe "$replicas" durante
        done
        wait "$scale_pid"
        for _ in {1..5}; do probe "$replicas" despues; sleep 1; done
    done
    echo 'Réplicas objetivo, fase, código HTTP y cantidad:'
    sort "$evidence" | uniq -c
    awk '$3 != "200" {bad=1} END {exit bad}' "$evidence"
)
```

La evidencia de IE8 combina el conteo de HTTP 200 con `docker service ps eventpass_eventos` para cada objetivo. Si aparecen `000`, `401` o `5xx`, revisar conectividad, vigencia del token y estado de las tareas respectivamente antes de grabar la demostración.

Para actualizar, publicar las cuatro imágenes con una nueva `IMAGE_TAG` y ejecutar `deploy` con ella. El stack actualiza una tarea de API por vez, inicia primero la nueva y aplica rollback automático si falla durante la ventana de supervisión. Para inspeccionar el resultado:

```bash
docker service inspect eventpass_eventos --format '{{json .UpdateStatus}}'
docker service ps --no-trunc eventpass_eventos
docker service logs --tail 80 eventpass_eventos
```

Una actualización de MySQL se aplica con parada previa y pausa ante error para proteger el volumen. Antes de actualizar una base o el esquema, conservar una copia de seguridad verificable. Para la evaluación, registrar la salida propia de `docker node ls`, el listado de tareas por nodo antes y después del escalado, el resultado de `smoke` y la etiqueta utilizada.

El formato de stack y el alcance de secretos y actualizaciones se describen en la [guía de despliegue de Docker](https://docs.docker.com/engine/swarm/stack-deploy/), la [documentación de Docker Secrets](https://docs.docker.com/engine/swarm/secrets/) y la [especificación de despliegue](https://docs.docker.com/reference/compose-file/deploy/). La organización de las imágenes sigue la [guía de Dockerfiles de Spring Boot](https://docs.spring.io/spring-boot/reference/packaging/container-images/dockerfiles.html).
