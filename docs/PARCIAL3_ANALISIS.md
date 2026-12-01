# Análisis de la Evaluación Parcial 3

Fuente: `EP3_JVY0101_Estudiante.pdf`, instrucciones y pauta de ocho páginas proporcionadas por el estudiante. Esta carpeta es una copia de EventPass destinada a la Parcial 3. La carpeta original se conserva intacta.

## Cambio respecto de la Parcial 2

La Parcial 3 evalúa **integración y despliegue**. Los endpoints CRUD y las capturas de Swagger de la evaluación anterior son antecedentes, pero no sustituyen las pruebas de Docker, Swarm, CI/CD, nube, cola, API Gateway y FaaS. MySQL es una base relacional válida: el documento no obliga a usar Oracle.

El código representa el 50% de la pauta y la presentación el otro 50%. Los cinco criterios de código IE1, IE4, IE5, IE7 e IE10 valen 10% cada uno. Entregar archivos no acredita por sí solo un despliegue exitoso: los criterios de presentación requieren evidencia de ejecución.

## Criterios que deben demostrarse

| Indicador | Peso | Evidencia requerida |
|---|---:|---|
| IE1 | 10% | Dockerfile optimizado, reproducible y con usuario no privilegiado por microservicio |
| IE4 | 10% | Pipeline automático con build, test y despliegue cloud |
| IE5 | 10% | Provisión y configuración cloud desde el pipeline |
| IE7 | 10% | Swarm con managers y workers, archivos y administración documentados |
| IE10 | 10% | Función Java serverless, configuración, integración y despliegue |
| IE2 | 5% | Construir e iniciar contenedores y consultar todos los microservicios |
| IE3 | 5% | Explicar Compose/stack y mostrar servicios desplegados en Swarm |
| IE6 | 5% | Push real, pipeline ejecutado y endpoint cloud funcional |
| IE8 | 5% | Escalar réplicas hacia arriba y abajo sin interrumpir las consultas |
| IE9 | 5% | Justificar escalabilidad, disponibilidad y mantenibilidad |
| IE11 | 6% | Cola cloud creada y propósito funcional |
| IE12 | 4% | API Gateway y protección efectiva del backend |
| IE13 | 5% | Ejecución de Lambda integrada con los microservicios |
| IE14 | 2% | Productor, cola y consumidor conectados de extremo a extremo |
| IE15 | 3% | Flujo distribuido completo y pruebas bajo distintas cargas |
| IE16 | 3% | Video ordenado, introducción, desarrollo y cierre técnico |
| IE17 | 2% | Audio claro, estable y sin ruido |

## Requisitos formales de entrega

- Video MP4 o similar de **3 a 8 minutos**, narrado con las voces de ambos estudiantes. No es obligatorio aparecer en cámara.
- Código de todos los componentes mediante enlaces GitHub. La pauta dice **varios enlaces a repositorios**: confirmar con el docente si acepta el monorepositorio; dividirlo o entregar varios repositorios si lo exige. No asumir que enlaces a carpetas cumplen ese requisito.
- Entrega en AVA y copia al correo del docente. Esta preparación no envía correos ni publica repositorios automáticamente.
- Los archivos MP4/PPTX copiados desde la Parcial 2 no son una presentación nueva de la Parcial 3.

## Condiciones del laboratorio

La infraestructura se prepara para AWS Academy Learner Lab, inicialmente en `us-east-1`. Verificar servicios y límites habilitados en la sesión propia. Utilizar los roles y perfiles preexistentes del laboratorio cuando estén disponibles y credenciales temporales que incluyan `AWS_SESSION_TOKEN`. No guardar claves en código, capturas, ZIP de entrega ni commits.

Las réplicas de los microservicios mejoran la disponibilidad de la aplicación. Un único manager y las bases alojadas en su disco siguen siendo puntos de fallo. Esa topología académica no debe presentarse como alta disponibilidad completa ni como una base MySQL distribuida. Para producción, evaluar tres managers y una base administrada con recuperación/alta disponibilidad.

## Verificaciones independientes

`scripts/verify.ps1 -EndToEnd` (o `bash scripts/verify.sh --e2e`) ejecuta Maven y una prueba HTTP con cuatro JAR reales y bases H2 aisladas. La prueba comprueba compra asíncrona local, permisos, idempotencia, cancelación y concurrencia de aforo e ingreso. **No equivale a probar SQS, Lambda, contenedores, Swarm o AWS**. Esas pruebas requieren sus entornos específicos y sus propios informes.

Los resultados de esta revisión se documentan en `docs/VERIFICACION_PARCIAL3.md` al finalizar. Las evidencias antiguas de `docs/evidencias` mantienen su fecha y alcance original.
