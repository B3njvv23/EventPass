# Verificacion HTTP aislada de Parcial 3

Fecha UTC: 2026-11-30T13:30:36.427063300Z

Cuatro JAR Java reales, cuatro bases H2 en memoria, procesamiento asincrono local. No ejecuta Docker, Swarm, SQS ni AWS. No modifica bases MySQL.

| Caso | Resultado |
|---|---|
| Autenticacion staff@e2e.invalid (HTTP 200) | OK |
| Registro comprador (HTTP 201) | OK |
| Autenticacion buyer@e2e.invalid (HTTP 200) | OK |
| JWT requerido (HTTP 401) | OK |
| Comprador no administra usuarios (HTTP 403) | OK |
| Comprador no crea eventos (HTTP 403) | OK |
| Datos invalidos (HTTP 400) | OK |
| Crear evento (HTTP 201) | OK |
| Actualizar evento (HTTP 200) | OK |
| Crear orden (HTTP 201) | OK |
| Reintento idempotente (HTTP 201) | OK |
| Reintento conserva ID | OK |
| Clave incompatible (HTTP 409) | OK |
| Orden 1 confirmada por consumidor local asincrono | OK |
| Total de dos entradas | OK |
| Disponibilidad tras compra (HTTP 200) | OK |
| Reserva de dos cupos | OK |
| Consultar tickets del comprador (HTTP 200) | OK |
| Dos tickets sin duplicados | OK |
| Editar titular (HTTP 200) | OK |
| Comprador no valida ingresos (HTTP 403) | OK |
| Ticket de otro evento (HTTP 409) | OK |
| Ingreso concurrente: exactamente un 200 y un 409 | OK |
| Orden con ingreso no se cancela (HTTP 409) | OK |
| Segunda orden cancelable (HTTP 201) | OK |
| Orden 2 confirmada por consumidor local asincrono | OK |
| Cancelar orden sin uso (HTTP 204) | OK |
| Cancelacion libera aforo | OK |
| Evento para concurrencia de aforo (HTTP 201) | OK |
| Reserva concurrente evita sobreventa | OK |
| Evento inexistente (HTTP 404) | OK |

Total: **31 comprobaciones correctas**.
