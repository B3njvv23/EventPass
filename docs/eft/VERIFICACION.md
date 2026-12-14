# Evidencia de EventPass · EFT

Las verificaciones locales se realizaron el 12 de diciembre de 2026 (hora de Santiago) en `feature/eft`.

| Verificación | Resultado observado |
|---|---|
| Maven, JDK 21 | Cinco módulos empaquetados. 9 pruebas pasaron sin fallos ni errores. |
| HTTP con cuatro JAR y H2 | 39 comprobaciones. Incluye CRUD, relectura tras un `PUT`, eliminación `204` y consulta posterior `404`, permisos, concurrencia y compra. [Informe](evidencias/HTTP-JAR.md). |
| Compose y MySQL | El ciclo CRUD devolvió `201 → 200 → 200 → 204 → 404`. El GET posterior al cambio conservó cuatro cupos. El envío de una capacidad inválida devolvió `400`. La orden 5 se confirmó, el reintento conservó el ID y el segundo uso del ticket devolvió `409`. [Respuesta de la prueba](evidencias/mysql-http.json). |
| Persistencia en MySQL | SQL confirmó la orden 5 `CONFIRMADA`, el ticket 9 `USADO` y cero filas para el evento de CRUD eliminado. [Consulta registrada](evidencias/mysql-sql.json). |
| Carga local por el gateway | 59 respuestas `200` con 1 cliente y 1455 respuestas `200` con 6 clientes. Cero errores en las dos ejecuciones. [Carga base](evidencias/carga-base.json) y [carga concurrente](evidencias/carga-concurrente.json). |
| AWS Academy y Terraform | Sesión temporal autenticada con STS. El formato y la configuración de Terraform se validaron. El plan real de `us-east-1` registró 64 altas, sin cambios ni destrucciones. |
| Aprovisionamiento AWS | El 12 de diciembre se aplicó el plan de 64 recursos. Se crearon las dos EC2, el balanceador, el gateway, las colas y Lambda. SSM registró los nodos; ECR recibió las cuatro imágenes de la revisión `17c29b6`. |
| Estado del despliegue | El Docker de la EC2 rechazó `docker stack deploy --detach=true`. El comando se corrigió y se validaron la sintaxis y el manifiesto local. Al revisar el 14 de diciembre, `/healthz` devolvió `502` en AWS. Quedan por confirmar los servicios distribuidos, las réplicas y el procesamiento real a través de SQS y Lambda. |

Las mediciones de carga corresponden a Compose en un equipo. Para acreditar el efecto de cambiar réplicas, durante la grabación realiza la prueba contra Swarm en el laboratorio. [Procedimiento](GUIA-GRABACION.md#grabación-de-aws-y-escalado).
