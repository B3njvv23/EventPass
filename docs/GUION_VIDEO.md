# Guion EventPass · Parcial 3

Duración objetivo **7:35**. Cada integrante narra su parte con audio propio. Graben la evidencia y corten las esperas de compilación o aprovisionamiento. Mantengan visibles los códigos HTTP, la revisión de Git y los identificadores de la compra. Oculten el JWT y cualquier secreto.

| Tiempo | Quién | Qué mostrar y explicar |
|---|---|---|
| 0:00–0:30 | Integrante 1 | Presentar EventPass y el recorrido. «Creamos una orden pendiente y reservamos aforo y emitimos el ticket de manera asíncrona». |
| 0:30–1:25 | Integrante 1 | Mostrar un Dockerfile con etapas de construcción y ejecución, y su usuario sin privilegios. Ejecutar `docker compose up --build -d --wait` y mostrar el estado de los nueve contenedores y consultas a las cuatro APIs. |
| 1:25–2:25 | Integrante 1 | Abrir el stack y explicar imágenes, redes, secretos y volúmenes. En el manager mostrar `docker node ls`, `docker stack services eventpass` y la distribución de tareas. |
| 2:25–3:10 | Integrante 1 | Aumentar una réplica de eventos y volver al valor anterior. Mantener consultas al gateway durante el cambio. Explicar por qué el manager y la base del laboratorio requieren recuperación si se pierde el nodo de datos. |
| 3:10–4:05 | Integrante 2 | Mostrar el push real y la misma revisión en Actions. Recorrer build, pruebas, aprovisionamiento Terraform, publicación ECR y despliegue SSM. Abrir `/healthz` en el endpoint cloud. |
| 4:05–4:55 | Integrante 2 | Mostrar las rutas del API Gateway, el VPC Link, el balanceador interno y una petición sin JWT que devuelve 401. Mostrar que una ruta `/internal/` queda fuera de la API pública. |
| 4:55–5:50 | Integrante 2 | Mostrar la cola SQS, el disparador Lambda y la DLQ. Explicar el reintento y cómo se evita emitir tickets duplicados. |
| 5:50–7:10 | Integrante 2 | Hacer una compra por HTTPS. Mostrar orden pendiente, confirmación automática, log de Lambda con el mismo ID, aforo y ticket emitido. Validar el ingreso con STAFF y mostrar el rechazo a un segundo intento. |
| 7:10–7:35 | Ambos | Recapitular qué demuestran el resultado de la compra, el escalado y los controles de acceso. Mencionar los enlaces entregados y cerrar. |

Para el escalado, muestra tanto la cantidad de réplicas como las respuestas exitosas durante el cambio. Usa pruebas de la versión desplegada para las secciones AWS. Las capturas del parcial anterior sirven como contexto.
