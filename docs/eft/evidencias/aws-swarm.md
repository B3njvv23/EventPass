# Nodos y escalado de EventPass en AWS

Verificación realizada el 14 de diciembre de 2026 en el Learner Lab, región `us-east-1`. Systems Manager ejecutó las consultas Docker en el manager. El identificador de la imagen de la aplicación en ECR empieza por `17c29b6`.

| Nodo | Estado observado | Disponibilidad | Docker |
|---|---|---|---|
| Manager líder | Ready | Active | 25.0.18 |
| Worker | Ready | Active | 25.0.18 |

Los nueve servicios del stack se observaron en `1/1`. Al subir `eventpass_eventos` a dos réplicas, `docker service ls` devolvió `2/2` y `docker service ps` mostró una tarea `Running` en cada nodo. Al restaurar el valor original, una consulta independiente volvió a mostrar `1/1`.

| Prueba | Clientes | Respuestas 200 | Errores | Latencia P95 |
|---|---:|---:|---:|---:|
| Carga base | 1 | 24 | 0 | 298 ms |
| Carga concurrente durante el escalado | 6 | 879 | 0 | 200 ms |

El catálogo se consultó mediante el endpoint HTTPS de API Gateway con un JWT de prueba y una pausa de 200 ms entre peticiones por cliente.
