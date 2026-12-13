# EventPass · Evaluación Final Transversal

El encargo grupal representa el **20%** de la EFT. Incluye el código fuente y el diagrama general. La presentación individual representa el **80%** y requiere un video de **5 a 15 minutos** con la voz del estudiante, en MP4 o un formato equivalente.

- [Imagen del diagrama para entregar](EventPass-Arquitectura.png).
- [Diagrama editable de Draw.io](EventPass-Arquitectura.drawio). La primera página representa el proyecto actual. La segunda conserva el diseño de la Parcial 1 recuperado del PNG del equipo.
- [Pasos para grabar la demostración](GUIA-GRABACION.md).
- [Verificación y evidencias](VERIFICACION.md).

La pauta indica copiar la imagen del diagrama y subir el video al AVA, y enviar copia al docente. Facilita también el acceso al código fuente. Cada integrante redacta sus justificaciones, conclusiones y reflexión individual. Declara el uso de IA en el informe y revisa el resultado frente a los requerimientos del equipo y las observaciones del docente. [Orientación de Duoc UC para citar IA](https://bibliotecas.duoc.cl/ia).

En esta actualización se usó ChatGPT/Codex para preparar el diagrama y apoyar la actualización de scripts, pruebas y documentación. El equipo debe validar los cambios y completar la declaración en su informe.

## Cobertura de los indicadores

| Indicadores | Ubicación o demostración |
|---|---|
| IE1–IE2 | Draw.io y PNG. Los flujos muestran los actores, HTTPS y los saltos privados, las cuatro bases y el procesamiento de una compra mediante SQS y Lambda. |
| IE3 | Los paquetes `controller`, `service`, `repository` y `model` de cada microservicio. `EventoController` recibe HTTP y delega en `EventoService`, que usa los repositorios JPA. |
| IE4–IE5 | CRUD y escenarios de compra, autenticación, validaciones y errores reproducibles en Postman o en las pruebas HTTP. |
| IE6–IE8 | Configuración JDBC y dependencias JPA/MySQL en los cuatro servicios. `Lote.tickets` y `Ticket.lote` muestran la relación bidireccional. `Reserva.evento` mantiene la relación con `Evento` en su propia base. Las IDs entre microservicios se intercambian por HTTP o SQS. |
| IE9 | Wrapper Maven y reactor del `pom.xml` raíz. Cuatro JAR ejecutables y un JAR para Lambda. |
| IE10 | Historial Git con `main`, `develop` y ramas `feature/…`. La revisión EFT se prepara en `feature/eft`. |
| IE11–IE12 | Dockerfiles en dos etapas con JRE 21 y usuario sin privilegios. `docker-compose.yml` levanta el entorno local. `deploy/swarm/stack.yml` define los servicios de Swarm. |
| IE13–IE15 | GitHub Actions valida Java, los manifiestos y Compose. El trabajo condicionado de AWS aplica Terraform, publica las imágenes por revisión y despliega mediante SSM. Para acreditar el criterio se requiere una ejecución cloud exitosa. |
| IE16–IE17 | Una EC2 manager y una worker en el manifiesto AWS. La guía incluye observación de tareas y carga autenticada antes, durante y después del escalado. |
| IE18 | Órdenes publica su ID en SQS. Lambda lo consume y llama al servicio de Órdenes por la red privada. `verify-release.sh` vincula el mensaje al mismo ID de compra en CloudWatch. |
| IE19–IE20 | Organiza la grabación en introducción, demostración y cierre personal, con voz clara y volumen estable. |

Las observaciones específicas del docente se pueden incorporar a la revisión cuando estén disponibles para el equipo.
