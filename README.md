# EventPass

La preparación de la [Evaluación Final Transversal](docs/eft/README.md) incluye el diagrama editable, su imagen para entregar y los pasos para grabar la demostración.

EventPass implementa la preventa de entradas, la reserva de aforo y el control de acceso a eventos. La entrega contiene cuatro microservicios Java 21 con Spring Boot, cuatro bases MySQL y una función AWS Lambda en Java. La [matriz de la pauta](docs/RUBRICA.md) separa los archivos que se entregan de las demostraciones que deben grabarse.

| Componente | Puerto de servicio | Función |
|---|---:|---|
| usuarios | 8081 | Registro, autenticación JWT, usuarios y roles |
| eventos | 8082 | Catálogo, disponibilidad y reservas |
| ordenes | 8083 | Compras, idempotencia y publicación de órdenes pendientes |
| tickets | 8084 | Emisión y control de ingreso |
| lambda-procesador | — | Recibe mensajes de SQS y solicita el procesamiento de la compra |

## Ejecutar en Windows

Instala JDK 21 para compilar o ejecutar las pruebas Maven. Para la ejecución en contenedores basta Docker Desktop con el motor Linux y el complemento Compose. Abre PowerShell en la carpeta raíz.

```powershell
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    $env:Path = "$env:LOCALAPPDATA\Programs\DockerDesktop\resources\bin;$env:Path"
}
.\scripts\swarm.ps1 local-secrets
docker compose config -q
docker compose up --build -d --wait --wait-timeout 420
docker compose ps
.\scripts\swarm.ps1 smoke
```

El gateway escucha en `http://127.0.0.1:8080`. Los puertos internos de las APIs y de MySQL quedan en las redes de Docker. El administrador inicial es `admin@eventpass.local` y su contraseña se genera en `.secrets/eventpass_admin`. Para registrar e iniciar sesión usa `POST /api/auth/registro` y `POST /api/auth/login`. Usa `Authorization: Bearer <token>` para las rutas protegidas. El modo `local` procesa automáticamente las órdenes en la demostración local.

```powershell
.\scripts\verify.ps1 -EndToEnd
```

Este comando ejecuta Maven y levanta los cuatro JAR con bases H2 en memoria. El informe resultante queda en `target/verification/RESULTADO.md`. En Bash, usa `bash scripts/verify.sh --e2e`. Para liberar recursos locales y conservar los volúmenes de MySQL, usa `docker compose down`.

## Swarm y AWS Academy

La arquitectura pública recibe HTTPS en API Gateway. Un VPC Link conecta con un balanceador interno y un gateway Nginx del clúster. Órdenes registra cada compra y publica su ID en SQS. Lambda consume el mensaje y llama al servicio de órdenes dentro de la VPC. La cola de errores conserva mensajes que agotan sus reintentos. El despliegue de laboratorio usa un manager, un worker y un disco EBS cifrado para las bases MySQL.

- [Docker y Swarm](docs/DOCKER_SWARM.md) documenta inicialización, incorporación de nodos, despliegue, escalado y recuperación.
- [AWS Learner Lab](docs/CLOUD.md) documenta permisos, región `us-east-1`, Terraform, secretos, pipeline y comprobación externa.
- [Guion de la Parcial 3](docs/GUION_VIDEO.md) organiza la grabación en 7:35 minutos.
- [Evidencia de verificación](docs/VERIFICACION_PARCIAL3.md) indica qué se ha ejecutado y qué queda por comprobar.
- [Ejecución de la Parcial 2](docs/PARCIAL2_EJECUCION.md) conserva la guía anterior para usar los servicios con Laragon y Swagger.

El inicio de sesión del laboratorio usa credenciales temporales. Los tres valores, incluido `AWS_SESSION_TOKEN`, deben configurarse localmente o en los secretos del entorno `aws-lab` de GitHub. Las imágenes de despliegue se identifican por revisión y el estado remoto se guarda en un bucket privado de S3.

El código y el video se entregan según la pauta del curso. El video final debe durar entre 3 y 8 minutos e incluir las voces de ambos integrantes. Los archivos multimedia existentes corresponden a la Parcial 2.
