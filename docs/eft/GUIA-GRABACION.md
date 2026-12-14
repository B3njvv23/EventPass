# Grabación individual de la EFT

Duración orientativa de **11 minutos**, dentro del intervalo de 5 a 15. Graba clips cortos y conserva los momentos donde se ejecuta cada comando y aparece el resultado. Haz una prueba de micrófono y deja fuera de cuadro contraseñas, JWT y claves del Learner Lab.

| Tiempo | Pantalla y evidencia que debes mostrar |
|---|---|
| 0:00–1:15 | Abre el PNG de arquitectura. Señala al comprador y al staff, API Gateway, los cuatro servicios y sus bases. Sigue Órdenes → SQS → Lambda → Órdenes → Eventos y Tickets. |
| 1:15–2:35 | En el IDE abre `EventoController`, `EventoService`, `EventoRepository` y `Evento`. Muestra `Lote.tickets` y `Ticket.lote` con `@OneToMany` y `@ManyToOne`. Abre un `pom.xml`, `application.properties` y la configuración JDBC de Compose. |
| 2:35–4:25 | En Postman ejecuta CRUD de un evento sin reservas. Después usa otro evento para el flujo de compra. Muestra edición persistida, confirmación, ticket `USADO` y errores HTTP 400, 403 o 409. |
| 4:25–5:15 | Ejecuta Maven e identifica los JAR. Muestra `git branch -a` y `git log --oneline -6` para la trazabilidad. |
| 5:15–6:25 | Abre el Dockerfile de un servicio. Señala Maven, las capas del JAR, el JRE y `USER 10001`. Ejecuta Compose y muestra los nueve contenedores. |
| 6:25–7:45 | Muestra una ejecución de Actions con Java, Terraform, construcción de imágenes y el trabajo de AWS exitoso. Abre el endpoint público y verifica `/healthz`. |
| 7:45–9:10 | En el manager muestra el manager, el worker, los servicios, las tareas y el escalado con consultas activas. Compara ambas cargas mediante HTTP 200, errores y latencia P95. |
| 9:10–10:20 | Muestra SQS, el disparador de Lambda y el log de CloudWatch. Usa Postman con la URL pública y sigue el mismo ID de orden desde `PENDIENTE` hasta `CONFIRMADA` y el ticket emitido. |
| 10:20–11:00 | Cierra con tu reflexión personal y una observación propia sobre tus decisiones y tu aporte. |

## Comandos para los bloques locales

Abre PowerShell en la raíz de EventPass con JDK 21 y Docker Desktop en modo de contenedores Linux.

```powershell
.\usuarios\mvnw.cmd --batch-mode clean verify
Get-ChildItem usuarios,eventos,ordenes,tickets,lambda-procesador -Filter '*-1.0.0.jar' -Recurse | Select-Object FullName,Length
git branch -a
git log --oneline -6

if (-not (Get-Command docker.exe -ErrorAction SilentlyContinue)) {
    $env:Path = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:Path"
}
$env:GATEWAY_PORT = '18080'
$env:QUEUE_MODE = 'local'
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\swarm.ps1 local-secrets
docker compose --parallel 2 build
docker compose up -d --wait --wait-timeout 420
docker compose ps
```

## Peticiones de Postman

La URL local es `http://127.0.0.1:18080`. En los POST y PUT elige **Body → raw → JSON**. Inicia sesión en `POST /api/auth/login`, guarda el `accessToken` y ponlo en **Authorization → Bearer Token**. El usuario STAFF local es `admin@eventpass.local` y su clave está en `.secrets/eventpass_admin`. Prepara el token antes de grabar. Para la demostración en AWS usa las cuentas y tokens obtenidos del endpoint cloud.

| Orden | Petición | Qué mostrar |
|---|---|---|
| 1 | `GET /healthz` sin JWT | `200` y `ok`. |
| 2 | `POST /api/eventos` con STAFF | `201`. Copia el ID del evento de CRUD. |
| 3 | `GET /api/eventos/{id}` con STAFF | La lectura mantiene el nombre y aforo iniciales. |
| 4 | `PUT /api/eventos/{id}` con STAFF | Envía los mismos campos del POST con el nombre editado y `capacidad: 4`. |
| 5 | `GET /api/eventos/{id}` con STAFF | La lectura posterior devuelve el nombre editado y el nuevo aforo. |
| 6 | `DELETE /api/eventos/{id}` y `GET` con STAFF | `204` al borrar el evento sin reservas y `404` en la lectura siguiente. |
| 7 | `POST /api/auth/registro`, luego `POST /api/auth/login` | Registra otro correo local y guarda el JWT del comprador. |
| 8 | `POST /api/eventos` con STAFF | Crea un segundo evento, de tres cupos, para la compra. |
| 9 | `POST /api/ordenes` con comprador | Guarda el ID. Envía otra vez la misma clave de solicitud para ver el mismo ID. |
| 10 | `GET /api/ordenes/{id}`, `GET /api/eventos/{id}/disponibilidad`, `GET /api/tickets?page=0&size=20` con comprador | Orden `CONFIRMADA`, un cupo restante y dos tickets de la misma orden. |
| 11 | `POST /api/tickets/validaciones` | El comprador recibe `403`. Con STAFF el primer envío da `200` y el segundo `409`. |

Body de ejemplo para crear un evento. Elige una fecha futura.

```json
{"nombre":"Concierto EFT","lugar":"Sala Demo","fecha":"2027-12-20T19:00:00-03:00","capacidad":3,"precio":1200}
```

Registro, inicio de sesión, compra y validación, respectivamente. Pega cada línea como cuerpo de su propia petición. Usa el ID del evento que devuelve tu POST y el código del listado de tickets.

```json
{"nombre":"Comprador EFT","email":"eft.video.01@eventpass.local","password":"DemoEventPass2027!"}
{"email":"eft.video.01@eventpass.local","password":"DemoEventPass2027!"}
{"eventoId":12,"cantidad":2,"claveSolicitud":"eft-video-001"}
{"eventoId":12,"codigo":"PEGA_EL_CODIGO_DEL_TICKET"}
```

Si ya registraste ese correo, usa uno nuevo en el registro y el login. Un nuevo pedido requiere otra `claveSolicitud`. Para mostrar un error de datos en Eventos, envía un POST como STAFF con `capacidad: 0` y muestra el `400`.

## Comprobación de MySQL en pantalla

En PowerShell ingresa el ID de la orden de la grabación. La consulta utiliza la clave ya montada dentro del contenedor.

```powershell
$id = [int](Read-Host 'ID de la orden que acabas de probar')
$mysql = 'MYSQL_PWD="$(cat /run/secrets/DB_PASSWORD)" mysql --protocol=TCP -h 127.0.0.1 -u eventpass "$MYSQL_DATABASE" --table -e "$1"'
docker compose exec -T db-ordenes sh -c $mysql sh "SELECT id, estado, cantidad, total FROM ordenes WHERE id = $id;"
docker compose exec -T db-tickets sh -c $mysql sh "SELECT id, orden_id, estado FROM ticket WHERE orden_id = $id ORDER BY id;"
```

## Grabación de AWS y escalado

1. Abre el Learner Lab y comprueba que las dos EC2 estén en ejecución. Cuando reanudes una sesión, revisa en Lambda que el disparador de SQS de `eventpass-ep3-procesador` figure habilitado. Si el mismo disparador aparece deshabilitado, habilítalo y espera a que quede activo antes de probar una compra. Usa la [guía de AWS](../CLOUD.md) para configurar el entorno `aws-lab` de GitHub. Abre Actions y conserva el enlace de la ejecución que muestre el despliegue exitoso. En el resumen, identifica el endpoint HTTPS y prueba `/healthz`.
2. Abre una sesión de Systems Manager al **manager** de Swarm y ejecuta `sudo docker node ls`, `sudo docker stack services eventpass` y `sudo docker service ps eventpass_eventos`. Anota el número inicial de réplicas. En el laboratorio recién desplegado suele ser 1.
3. En una segunda terminal PowerShell carga el JWT del comprador en memoria y ejecuta la carga base. Usa tu endpoint público en `$env:API_URL`.

   ```powershell
   $env:API_URL = Read-Host 'URL HTTPS del gateway desplegado'
   $env:AUTH_TOKEN = Read-Host 'JWT de un comprador de prueba' -MaskInput
   New-Item -ItemType Directory -Force target | Out-Null
   $env:CLIENTS = '1'
   $env:PAUSE_MS = '200'
   $env:DURATION_SECONDS = '10'
   $env:FASE = 'base-swarm'
   $env:EVIDENCE_FILE = 'target/carga-base-swarm.json'
   node scripts/verification/carga.mjs
   ```

4. En la misma terminal inicia la carga alta. La pausa de 200 ms por cliente reduce la probabilidad de alcanzar el límite de 50 peticiones por segundo de API Gateway. Durante los 45 segundos vuelve a la sesión del manager, ejecuta `sudo docker service scale eventpass_eventos=2` y observa las tareas con `sudo docker service ps eventpass_eventos`. Después devuelve el servicio a su número inicial con `sudo docker service scale eventpass_eventos=1` si empezó en 1. Captura el resultado JSON de la segunda terminal y compáralo con la carga base. Usa [la guía de Swarm](../DOCKER_SWARM.md#escalado-y-recuperación) para observar peticiones durante todos los cambios.

   ```powershell
   $env:CLIENTS = '6'
   $env:DURATION_SECONDS = '45'
   $env:FASE = 'durante-escalado-swarm'
   $env:EVIDENCE_FILE = 'target/carga-escalado-swarm.json'
   node scripts/verification/carga.mjs
   Remove-Item Env:AUTH_TOKEN
   ```

5. Abre el artefacto de evidencia AWS o los logs de Lambda. Busca `ordenProcesada=` con el mismo ID que viste en Postman y `mensajeSqs=`. Muestra en SQS la cola de compras y su cola de errores, y en Lambda el disparador habilitado.

Al editar, corta las esperas y conserva los resultados legibles. Graba tu narración personal, comprueba el volumen y exporta MP4 en 1080p. La imagen del diagrama se entrega aparte.
