# Verificación de Docker de la Parcial 3

Prueba realizada el 30 de noviembre de 2026 sobre la copia `EventPass_Parcial3`, con Docker Engine 29.9.3 y Docker Compose v5.7.0, usando contenedores Linux. La ejecución local quedó disponible en `http://127.0.0.1:18080/healthz`.

## Construcción y ejecución

| Servicio Java | Imagen construida | Usuario efectivo configurado |
|---|---|---|
| Usuarios | `eventpasslocal/eventpass-usuarios:dev` | `10001:10001` |
| Eventos | `eventpasslocal/eventpass-eventos:dev` | `10001:10001` |
| Órdenes | `eventpasslocal/eventpass-ordenes:dev` | `10001:10001` |
| Tickets | `eventpasslocal/eventpass-tickets:dev` | `10001:10001` |

`docker compose up --no-build --wait` terminó correctamente. `docker compose ps` mostró las cuatro APIs, las cuatro bases MySQL 8.4 y Nginx con estado `healthy`. El gateway publicó `127.0.0.1:18080`, conectado a su puerto interno `8080`.

## Flujo verificado por el gateway

| Etapa | Resultado observado |
|---|---|
| Estado de Nginx | `/healthz` devolvió 200 |
| Acceso sin JWT a las cuatro API | 401 |
| Acceso público a rutas internas y a Actuator | 404 |
| Cuenta STAFF y perfil | 200, rol `STAFF` |
| Registro y autenticación de comprador | 201 y 200 |
| Evento de prueba | Evento 1 creado con 3 cupos |
| Compra y reintento con la misma clave | 201 en ambos casos, misma orden 1 |
| Procesamiento en segundo plano | Orden `CONFIRMADA`, total 2400 |
| Reserva de aforo | Quedó 1 cupo disponible |
| Emisión | 2 tickets de la orden en estado `EMITIDO` |
| Validación como comprador | 403 |
| Validación como STAFF | 200, ticket pasó a `USADO` |
| Segundo uso del mismo ticket | 409 |

La prueba usó `QUEUE_MODE=local`. Los registros generados para la evidencia permanecen en los volúmenes de Compose. El procesador de AWS y la continuidad durante escalado corresponden a un despliegue distribuido aparte.

## Repetir la comprobación en esta máquina

Desde la raíz del proyecto, con PowerShell 7:

```powershell
$env:GATEWAY_PORT = '18080'
docker compose ps
.\scripts\swarm.ps1 smoke
.\scripts\verify-compose.ps1
```

Para iniciar desde contenedores detenidos o construir de nuevo, usar los pasos del [runbook de Docker y Swarm](DOCKER_SWARM.md). Compose usa 8080 cuando `GATEWAY_PORT` no está definido.

## Validación de manifiestos

`docker compose config -q` y `docker stack config` terminaron correctamente. La combinación de `deploy/swarm/stack.yml` con `infra/aws/lambda-private.yml` también se validó en modo `sqs`. En la configuración base, el gateway es el único servicio con puerto publicado. La configuración AWS añade el puerto 8083 para el acceso privado de Lambda, restringido por la infraestructura de red. En esta prueba local se validaron los manifiestos de Swarm. El motor de Docker Desktop permaneció con Swarm inactivo.
