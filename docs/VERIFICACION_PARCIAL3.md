# Verificación de EventPass · Parcial 3

Proyecto verificado en la copia `EventPass_Parcial3`. Las evidencias de la Parcial 2 están en `docs/evidencias` y no se usan para acreditar la infraestructura de esta entrega.

| Comprobación | Resultado registrado |
|---|---|
| JDK 21 y empaquetado | Los cinco módulos compilaron. Los cuatro servicios Spring Boot y Lambda generaron sus JAR. |
| Pruebas de servicios | Pasaron 9 pruebas Maven. Seis cubren los microservicios y tres cubren Lambda. |
| Procesador Lambda | Las tres pruebas usaron un servidor HTTP local y verificaron el procesamiento y el reporte por mensaje de SQS. |
| Compra de extremo a extremo con JAR | Pasaron 31 comprobaciones HTTP de los cuatro servicios con bases H2 aisladas. [Informe](evidencias/PARCIAL3_HTTP_JAR.md). |
| Contenedores | Se construyeron cuatro imágenes y los nueve contenedores quedaron saludables. La compra completa pasó con MySQL y Nginx en `http://127.0.0.1:18080`, incluido el rechazo de una segunda validación. [Informe](VERIFICACION_DOCKER.md). |
| Manifiesto Swarm | `docker stack config` aceptó el manifiesto base y su variante AWS. El estado de nodos y el escalado requieren ejecución en un clúster. |
| Infraestructura | `terraform validate` aprobó el esquema con los proveedores bloqueados. También se comprobó la sintaxis de los scripts. |
| AWS Academy | El laboratorio mostró estado Ready en `us-east-1`. Pendiente autenticar la sesión temporal desde la CLI y comprobar el despliegue. |
| GitHub Actions | Flujo incluido en la copia. Su ejecución y el despliegue automático requieren cargar esta revisión y configurar el entorno del repositorio. |

## Repetir las verificaciones

- `scripts/verify.ps1 -EndToEnd` ejecuta las pruebas Maven, empaqueta los artefactos y genera `target/verification/RESULTADO.md` a partir de las llamadas HTTP.
- `scripts/verify-compose.ps1` prueba una compra por el gateway con los contenedores en ejecución. Sigue [la guía Docker](DOCKER_SWARM.md) para iniciar el entorno.
- `scripts/cloud/plan-lab.ps1` genera una vista previa con una sesión AWS válida. [La guía AWS](CLOUD.md) describe el despliegue y los archivos de evidencia de SQS, Lambda y API Gateway.
