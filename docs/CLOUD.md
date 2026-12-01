# EventPass en AWS Academy Learner Lab

**Región de referencia: us-east-1 (Norte de Virginia).** El pipeline reutiliza `LabInstanceProfile` en EC2 y `LabRole` en Lambda. El laboratorio asigna los permisos y la duración de la sesión. Antes de desplegar, comprueba en **AWS Details** las restricciones particulares del curso, la región habilitada y el saldo disponible. La preparación de los archivos y la validación de Terraform se realizan sin crear recursos AWS.

## Recorrido de una compra

```mermaid
flowchart LR
    cliente[Cliente HTTPS] --> api[API Gateway HTTP API]
    api --> enlace[VPC Link]
    enlace --> alb[ALB interno]
    alb --> gw[Gateway Nginx del Swarm]
    gw --> usuarios
    gw --> eventos
    gw --> ordenes
    gw --> tickets
    ordenes --> sqs[SQS compras]
    sqs --> lambda[Lambda Java 21]
    sqs -. tras cinco intentos .-> dlq[DLQ]
    lambda -->|IP privada y X-Internal-Key| ordenes
    ordenes -->|reservar aforo| eventos
    ordenes -->|emitir entradas| tickets
    usuarios --> db1[(MySQL usuarios)]
    eventos --> db2[(MySQL eventos)]
    ordenes --> db3[(MySQL ordenes)]
    tickets --> db4[(MySQL tickets)]
```

API Gateway acepta `GET /healthz` y `/api/{proxy+}`. Nginx admite únicamente las cinco familias públicas del contrato y elimina `X-Internal-Key` enviado por el cliente. Spring verifica los JWT y roles. El ALB interno recibe tráfico del grupo de seguridad del VPC Link y los nodos reciben 8080 del ALB. El puerto 8083 publicado por el *routing mesh* admite tráfico desde el grupo de Lambda. Los puertos de Swarm quedan restringidos al grupo de los nodos. La aplicación pública usa HTTPS. Los saltos privados de este laboratorio usan HTTP. [Integración privada de API Gateway](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-private-integration.html) · [Zonas compatibles con VPC Link](https://docs.aws.amazon.com/apigateway/latest/developerguide/apigateway-vpc-links-v2.html)

Dos EC2 Amazon Linux 2023 en zonas distintas alojan un manager y un worker. Cada nodo tiene IPv4 pública para salida a SSM, ECR, SQS, Secrets Manager y los registros de imágenes. Los grupos de seguridad bloquean la entrada desde Internet y la administración usa SSM. Los contenedores obtienen credenciales temporales del perfil EC2 con IMDSv2 y límite de dos saltos. Lambda utiliza ENI privadas para llamar al servicio de órdenes. AWS gestiona el sondeo de SQS y el servicio de logs. [IMDSv2 en contenedores](https://docs.aws.amazon.com/AWSEC2/latest/UserGuide/instancedata-data-retrieval.html) · [Lambda y SQS](https://docs.aws.amazon.com/lambda/latest/dg/with-sqs.html)

Cada MySQL tiene red, credenciales y volumen propios. Los cuatro volúmenes se fijan al manager con `eventpass.db=true` y se almacenan en un EBS gp3 cifrado de 32 GiB. El montaje se verifica por ID físico del volumen antes de arrancar Docker. Se usa una réplica por servicio en el Lab. La pérdida del manager detiene las bases y la administración de Swarm. La demostración de escalado se hace sobre las APIs con `scripts/swarm.sh scale` y capacidad disponible. Un EBS pertenece a una zona. Para recuperación entre zonas se necesita una instantánea/restauración.

El publicador de órdenes envía a SQS el ID decimal. Lambda procesa un mensaje por invocación y comunica fallos por registro. La cola tiene visibilidad de 210 segundos, Lambda tiene un límite de 30 segundos y después de cinco recepciones fallidas el mensaje va a la DLQ. CloudWatch conserva 14 días de logs de Lambda y acceso a la API. [Configuración del disparador SQS](https://docs.aws.amazon.com/lambda/latest/dg/services-sqs-configure.html)

## Preparar el laboratorio una vez

1. Abre el Learner Lab del curso, pulsa **Start Lab**, espera el indicador verde y abre la consola AWS. La consola debe mostrar la cuenta temporal del curso. Usa **N. Virginia** en este ejemplo.
2. Abre CloudShell con la sesión del Lab. Desde **Actions → Upload file**, sube `scripts/cloud/bootstrap.sh`. Si CloudShell está restringido, ejecuta el script desde Bash con AWS CLI v2 autenticado con las tres credenciales temporales del Lab. El script prepara un bucket S3 privado, cifrado y versionado para el estado y los artefactos. El nombre incorpora cuenta y región. Anota el valor de `ARTIFACT_BUCKET` mostrado al terminar.

   ```bash
   aws sts get-caller-identity --query Account --output text
   AWS_REGION=us-east-1 bash bootstrap.sh
   ```

3. En el **repositorio que contendrá esta copia**, configura **Settings → Environments → New environment → aws-lab**. Limita sus despliegues a la rama `main`. Crea los tres **Environment secrets** llamados `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` y `AWS_SESSION_TOKEN` con los valores de **AWS Details → AWS CLI → Show**. Introduce cada valor por separado directamente en GitHub. La sesión del Lab debe permanecer activa durante la ejecución. Al caducar, renueva los tres valores desde una sesión iniciada.
4. En **Settings → Secrets and variables → Actions → Variables** crea **variables de repositorio** según la tabla. Activa el despliegue cuando quieras consumir saldo y el código ya esté en el repositorio. Un push a `main` o **Actions → EventPass CI y despliegue AWS → Run workflow → main** inicia la cadena completa.

| Variable de repositorio | Valor |
|---|---|
| `ARTIFACT_BUCKET` | Nombre que imprimió `bootstrap.sh` |
| `AWS_DEPLOY_ENABLED` | `true` habilita CD en main. Con otro valor solo corre CI |
| `AWS_REGION` | Opcional, `us-east-1` de forma predeterminada |
| `AWS_ACCOUNT_ID` | Opcional. ID de 12 dígitos de la cuenta del Lab. Protege contra despliegues dirigidos a otra cuenta |
| `EC2_INSTANCE_PROFILE`, `LAMBDA_ROLE` | Opcionales. Nombres existentes, por defecto `LabInstanceProfile`, `LabRole` |
| `EC2_NODE_TYPE` | Opcional. Por defecto `t3.medium` en ambos nodos. El montaje automático usa instancias Nitro con EBS NVMe |
| `ADMIN_EMAIL` | Opcional. Por defecto `admin@eventpass.local`. Conservarlo entre despliegues |
| `AWS_ROLE_ARN` | Dejar sin configurar en Learner Lab. Para otra cuenta, ARN del rol de despliegue OIDC ya autorizado |

En PowerShell, con una sesión AWS temporal configurada localmente, puedes revisar
qué crearía un entorno nuevo antes de preparar el bucket de estado.

```powershell
.\scripts\cloud\plan-lab.ps1 -Region us-east-1
```

Si Terraform está fuera de `PATH`, proporciona su ruta mediante `-Terraform`.
Si los proveedores bloqueados ya están en un directorio local, se puede usar
`-ProviderDirectory` para reutilizarlos cuando el registro no esté accesible.
El plan consulta STS, las zonas disponibles y el parámetro público de AMI.
Terraform muestra en consola una vista previa con un bucket y una versión
de JAR de referencia. El despliegue usa el estado versionado de S3 y un JAR
publicado.

### Acceso necesario

La identidad del pipeline necesita crear, leer, actualizar y retirar los recursos definidos en `infra/aws`, pasar los roles existentes a EC2 y Lambda, publicar/descargar en ECR y S3, leer el secreto de la aplicación para la prueba, consultar logs y ejecutar los comandos SSM en los dos nodos. El backend S3 necesita acceso al estado y a su archivo `.tflock`. El estado contiene valores sensibles. Mantén el bucket privado y restringe acceso, copias y versiones históricas a las identidades de administración del laboratorio. [Estado y bloqueo S3 de Terraform](https://developer.hashicorp.com/terraform/language/backend/s3)

El perfil de EC2 necesita registro SSM y mensajería de Session Manager, leer los objetos `eventpass/releases/*` del bucket, descargar imágenes ECR y enviar a la cola de compras. El manager lee el secreto `eventpass-ep3/app-*` y escribe el SecureString `/eventpass-ep3/swarm-worker`; el worker lee ese parámetro. El rol de Lambda necesita recibir y eliminar mensajes, consultar atributos de la cola, administrar ENI en la VPC y escribir en su grupo de logs. El proveedor de EC2 también consulta el parámetro público de la AMI de Amazon Linux. Los permisos exactos en Academy dependen de las políticas vigentes del curso.

En una cuenta propia puede configurarse un proveedor OIDC de GitHub y un rol de despliegue que confíe en la audiencia `sts.amazonaws.com` y el sujeto exacto de este repositorio y del entorno `aws-lab`. Restringe ese entorno a `main`. Crea por separado un perfil EC2 y un rol Lambda con las facultades anteriores. El pipeline selecciona OIDC cuando existe la variable `AWS_ROLE_ARN`. [Guía de OIDC de GitHub para AWS](https://docs.github.com/en/actions/how-tos/secure-your-work/security-harden-deployments/oidc-in-aws)

## Leer una ejecución y presentar evidencia

| Etapa en Actions | Señal de éxito |
|---|---|
| Java 21 y compra entre microservicios | Maven `verify`, pruebas JUnit y recorrido HTTP entre procesos. Artefactos con informe y JAR Lambda |
| Validar Terraform y manifiestos | Formato y esquema contra los proveedores bloqueados, parsing de shell y configuración del stack combinado |
| Construir imágenes y probar MySQL con Compose | Arranque saludable y compra local confirmada con un ticket, en runner Linux |
| Aprovisionar | Terraform aplica un plan con bloqueo del estado remoto y publica el JAR Lambda versionado en S3 |
| Publicar imágenes por SHA | ECR almacena las cuatro imágenes con la etiqueta inmutable del commit |
| Configurar y desplegar Swarm | SSM configura manager y worker y despliega las imágenes del mismo SHA |
| Verificar compra AWS | Compra real de prueba por HTTPS, sin paso manual de procesamiento. La prueba consulta orden y ticket y correlaciona el ID de orden y el ID SQS del registro de Lambda |

En el job de despliegue aparecen el SHA del commit, los digests de ECR y los identificadores de comando SSM. En **Summary** aparecen el endpoint y el ID de compra. Descarga `evidencia-aws-<SHA>-<intento>` para obtener `compra.json`, `lambda.json`, `trigger.json` y `dlq.json`. El contador de SQS es aproximado. La prueba crea un comprador, un evento, una orden y un ticket de demostración en MySQL. Un job omitido, cancelado o fallido precisa otra ejecución satisfactoria para acreditar el despliegue.

Para acceder como STAFF en la demostración, usa el correo configurado y el campo `admin` del secreto `eventpass-ep3/app-…` en la consola de Secrets Manager. Mantén las credenciales, el JWT y las demás claves fuera de la grabación. Los secretos se generan una vez por entorno. Si una rotación cambia el secreto de AWS, también hay que coordinar los secretos inmutables de Swarm, los consumidores y las contraseñas dentro de MySQL.

## Diagnóstico y cierre

- **ExpiredToken**. Reinicia la sesión del Lab, renueva los tres secrets, comprueba que las EC2 estén en ejecución y relanza el workflow. **AccessDenied** identifica la operación y el recurso que limita la cuenta. Revisa las instrucciones del curso con ese detalle. La política del Lab es administrada por AWS Academy.
- **SSM no disponible**. Comprueba que ambas EC2 estén `running`, con perfil adjunto, ruta de salida e IPv4, y que aparezcan en Systems Manager → Fleet Manager. Un `Stopped` del Lab requiere reanudar ambos nodos. Si se reconstruye el manager, conserva su EBS, revisa la pertenencia del worker al Swarm antes de reincorporarlo y verifica las cuatro bases.
- **Stack sin converger**. Abre el comando fallido en Systems Manager → Run Command. Revisa `docker node ls`, `docker stack ps eventpass --no-trunc` y el espacio en disco. Un redeploy de la misma revisión renueva la autorización ECR de Swarm y reutiliza sus imágenes inmutables. Después de caducar el token ECR, una descarga nueva puede requerir ese redeploy. [Autenticación ECR](https://docs.aws.amazon.com/AmazonECR/latest/userguide/registry_auth.html)
- **Compra pendiente**. Revisa el modo `sqs` de órdenes, el envío de la cola, los permisos del perfil EC2, el estado de la asignación Lambda, la DLQ y el log de la función. Un error de conexión al puerto 8083 requiere comprobar el grupo Lambda, el mesh y la salud de órdenes. Los endpoints de operación interna se alcanzan dentro de la VPC.
- **Costos**. Se ejecutan dos EC2, dos IPv4 públicas, dos discos raíz gp3 de 32 GiB, un gp3 de datos de 32 GiB y un ALB interno. También consumen saldo los servicios según su uso, el almacenamiento de imágenes, artefactos, logs, snapshots y secretos. Verifica saldo en Academy y estima precio y duración para tu región. `End Lab` controla la sesión según el curso. Revisa qué recursos persisten. [AWS Pricing Calculator](https://calculator.aws/)
- **Retirada definitiva**. Desactiva `AWS_DEPLOY_ENABLED`, conserva los informes y respalda las bases que necesites. Desde una sesión autorizada con este mismo backend configura las variables del release (región, bucket, clave y versión del JAR), ejecuta `terraform -chdir=infra/aws plan -destroy -out=retirada.tfplan`, revisa el plan y aplícalo únicamente para la retirada deseada. ECR protege sus repositorios con imágenes y requiere vaciarlos antes. EBS crea una instantánea final que conserva costo y datos. El bucket de estado/versiones y el SecureString de incorporación de Swarm se gestionan fuera del estado; revísalos al cierre. Los secretos de aplicación pasan al periodo de recuperación de Secrets Manager.
