# Evidencia de EventPass · EFT

Las verificaciones locales se realizaron el 12 de diciembre de 2026 en `feature/eft`. El ciclo AWS y la prueba de escalado se realizaron el 14 de diciembre de 2026 (hora de Santiago).

| Verificación | Resultado observado |
|---|---|
| Maven, JDK 21 | Cinco módulos empaquetados. 9 pruebas pasaron sin fallos ni errores. |
| HTTP con cuatro JAR y H2 | 39 comprobaciones. Incluye CRUD, relectura tras un `PUT`, eliminación `204` y consulta posterior `404`, permisos, concurrencia y compra. [Informe](evidencias/HTTP-JAR.md). |
| Compose y MySQL | El ciclo CRUD devolvió `201 → 200 → 200 → 204 → 404`. El GET posterior al cambio conservó cuatro cupos. El envío de una capacidad inválida devolvió `400`. La orden 5 se confirmó, el reintento conservó el ID y el segundo uso del ticket devolvió `409`. [Respuesta de la prueba](evidencias/mysql-http.json). |
| Persistencia en MySQL | SQL confirmó la orden 5 `CONFIRMADA`, el ticket 9 `USADO` y cero filas para el evento de CRUD eliminado. [Consulta registrada](evidencias/mysql-sql.json). |
| Carga local por el gateway | 59 respuestas `200` con 1 cliente y 1455 respuestas `200` con 6 clientes. Cero errores en las dos ejecuciones. [Carga base](evidencias/carga-base.json) y [carga concurrente](evidencias/carga-concurrente.json). |
| AWS Academy y Terraform | Sesión temporal autenticada con STS. El formato y la configuración de Terraform se validaron. El plan real de `us-east-1` registró 64 altas, sin cambios ni destrucciones. |
| Aprovisionamiento AWS | El 12 de diciembre se aplicó el plan de 64 recursos. Se crearon las dos EC2, el balanceador, el gateway, las colas y Lambda. SSM registró los nodos; ECR recibió las cuatro imágenes de la revisión `17c29b6`. |
| Despliegue en Swarm | El manager y el worker quedaron `Ready` y `Active` con Docker 25.0.18. Los nueve servicios llegaron a `1/1`. [API Gateway](https://rpjl44ggef.execute-api.us-east-1.amazonaws.com/healthz) devolvió `200`. Las cuatro APIs protegidas devolvieron `401` sin JWT. |
| Compra por API Gateway, SQS y Lambda | Orden 1 `CONFIRMADA`, ticket 1 `USADO`, segundo intento `409` y no se expuso la ruta interna. CloudWatch registró el ID de la orden junto con el ID del mensaje. [Compra](evidencias/aws-compra.json) y [registro de Lambda y SQS](evidencias/aws-sqs-lambda.json). |
| Escalado en AWS | Eventos pasó de `1/1` a `2/2` con una tarea en cada EC2, y volvió a `1/1`. La carga base devolvió 24 respuestas `200` con 1 cliente. Durante la carga con el escalado en curso hubo 879 respuestas `200` con 6 clientes. Ambas ejecuciones registraron cero errores. [Estado de Swarm](evidencias/aws-swarm.md), [carga base](evidencias/aws-carga-base.json) y [carga concurrente](evidencias/aws-carga-escalado.json). |

El despliegue AWS se ejecutó desde la terminal con los scripts del proyecto. La revisión EFT todavía requiere publicación y una ejecución cloud del workflow en GitHub Actions. [Guía para grabar el despliegue y el escalado](GUIA-GRABACION.md#grabación-de-aws-y-escalado).
