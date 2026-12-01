# Evaluación Parcial 3 · Matriz de entrega

La evaluación se divide en un encargo de código y una presentación, cada uno por el 50%. La pauta completa y sus condiciones formales se resumen en [el análisis](PARCIAL3_ANALISIS.md). Los resultados comprobados en este equipo constan en [el informe](VERIFICACION_PARCIAL3.md).

| Indicador | Peso | Dónde revisar | Evidencia para el video |
|---|---:|---|---|
| IE1 | 10% | Dockerfiles de usuarios, eventos, órdenes y tickets | Construcción y arranque, con runtime Java 21 y usuario sin privilegios |
| IE4 | 10% | [.github/workflows/compilar.yml](../.github/workflows/compilar.yml) | Pipeline asociado a una revisión |
| IE5 | 10% | [Terraform AWS](../infra/aws), [release](../scripts/cloud/release.sh) | Plan aplicado y recursos resultantes |
| IE7 | 10% | [Stack Swarm](../deploy/swarm/stack.yml), [administración](DOCKER_SWARM.md) | Manager y worker listos, servicios distribuidos |
| IE10 | 10% | [Lambda Java](../lambda-procesador), [cola y disparador](../infra/aws/queue.tf) | Handler ejecutado, orden asociada al mensaje |
| IE2 | 5% | [Docker Compose](../docker-compose.yml), [prueba](../scripts/verify-compose.ps1) | Contenedores saludables y consultas a las cuatro APIs |
| IE3 | 5% | [Servicios y redes del stack](../deploy/swarm/stack.yml) | Explicar el archivo y mostrar `docker stack services` |
| IE6 | 5% | [Guía del pipeline](CLOUD.md) | Push, ejecución exitosa, misma revisión en ECR y endpoint accesible |
| IE8 | 5% | [Escalado en Swarm](DOCKER_SWARM.md#escalado-y-recuperación) | Réplicas antes y después y respuestas durante el cambio |
| IE9 | 5% | [Decisiones de clúster](DOCKER_SWARM.md) | Redes, actualizaciones, datos, capacidad y recuperación |
| IE11 | 6% | [Definiciones SQS](../infra/aws/queue.tf) | Cola, visibilidad, reintentos y DLQ en la cuenta |
| IE12 | 4% | [API Gateway y VPC Link](../infra/aws/network.tf), [rutas Nginx](../deploy/swarm/nginx.conf) | HTTPS funcional, ruta interna 404 y petición sin JWT 401 |
| IE13 | 5% | [Lambda y conectividad](../infra/aws/queue.tf) | Trigger y registro de ejecución |
| IE14 | 2% | [Publicador de órdenes](../ordenes/src/main/java/com/preventa/ordenes/service/CompraDispatcher.java), [comprobación de AWS](../scripts/cloud/verify-release.sh) | ID de compra, mensaje SQS y registro Lambda correlacionados |
| IE15 | 3% | [Prueba local](../scripts/verification/EndToEnd.java), [prueba cloud](../scripts/cloud/smoke.mjs) | Compra y validación por API Gateway, junto con prueba durante escalado |
| IE16 | 3% | [Guion de 7:35](GUION_VIDEO.md) | Introducción, desarrollo técnico y cierre |
| IE17 | 2% | [Guion y reparto de voces](GUION_VIDEO.md) | Voces de los dos integrantes, volumen estable y sin ruido |

Los archivos audiovisuales que acompañaban al proyecto son de la Parcial 2. Para la Parcial 3 corresponde grabar un video de 3 a 8 minutos. La pauta pide compartir en AVA y con el docente el video y los enlaces a los repositorios.
