import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { writeFile } from 'node:fs/promises';
import { setTimeout as sleep } from 'node:timers/promises';

const { API_URL, ADMIN_EMAIL, ADMIN_PASSWORD, REVISION } = process.env;
assert(API_URL && ADMIN_EMAIL && ADMIN_PASSWORD, 'Configura API_URL, ADMIN_EMAIL y ADMIN_PASSWORD');
const base = new URL(API_URL);
assert(base.protocol === 'https:' || base.hostname === 'localhost' || base.hostname === '127.0.0.1',
  'Usa HTTPS para el endpoint público');

async function request(path, { method = 'GET', token, body, expected = [200] } = {}) {
  const headers = {};
  if (token) headers.Authorization = 'Bearer ' + token;
  if (body) headers['Content-Type'] = 'application/json';
  const response = await fetch(new URL(path, base), {
    method, headers, body: body ? JSON.stringify(body) : undefined, signal: AbortSignal.timeout(15000)
  });
  assert(expected.includes(response.status), method + ' ' + path + ' devolvió ' + response.status);
  if (!response.headers.get('content-type')?.includes('json')) return null;
  return response.json();
}

const start = Date.now();
const id = randomUUID();
let ready = false;
let readinessError;
for (let attempt = 0; attempt < 60; attempt++) {
  try {
    await request('/healthz');
    for (const route of ['/api/usuarios/me', '/api/eventos', '/api/ordenes', '/api/tickets']) {
      await request(route, { expected: [401, 403] });
    }
    ready = true;
    break;
  } catch (error) {
    readinessError = error;
    await sleep(5000);
  }
}
assert(ready, `El gateway y las cuatro APIs no estuvieron disponibles a tiempo: ${readinessError?.message ?? ''}`);
await request('/internal/ordenes/1/procesar', { method: 'POST', expected: [404] });
await request('/actuator/health', { expected: [404] });
const login = async (email, password) =>
  (await request('/api/auth/login', { method: 'POST', body: { email, password } })).accessToken;
const staff = await login(ADMIN_EMAIL, ADMIN_PASSWORD);
const staffProfile = await request('/api/usuarios/me', { token: staff });
assert.equal(staffProfile.rol, 'STAFF');
const fecha = new Date(Date.now() + 86400000 * 14).toISOString();
const eventData = { nombre: 'Prueba CI ' + id, lugar: 'EventPass Lab', capacidad: 2, precio: 1000, fecha };
await request('/api/eventos', {
  method: 'POST', token: staff, expected: [400], body: { ...eventData, capacidad: 0 }
});
const crud = await request('/api/eventos', {
  method: 'POST', token: staff, expected: [201], body: { ...eventData, nombre: 'CRUD ' + id }
});
const crudPath = '/api/eventos/' + crud.id;
const created = await request(crudPath, { token: staff });
assert.equal(created.nombre, crud.nombre);
const updated = await request(crudPath, {
  method: 'PUT', token: staff, body: { ...eventData, nombre: 'CRUD editado ' + id, capacidad: 4 }
});
const reloaded = await request(crudPath, { token: staff });
assert.equal(reloaded.nombre, updated.nombre);
assert.equal(reloaded.capacidad, 4);
await request(crudPath, { method: 'DELETE', token: staff, expected: [204] });
await request(crudPath, { token: staff, expected: [404] });

const event = await request('/api/eventos', {
  method: 'POST', token: staff, expected: [201],
  body: eventData
});
const email = 'ci-' + id + '@example.com';
const password = randomBytes(24).toString('hex');
const user = await request('/api/auth/registro', {
  method: 'POST', expected: [201], body: { nombre: 'Comprador CI', email, password }
});
const token = await login(email, password);
const profile = await request('/api/usuarios/me', { token });
assert.equal(profile.id, user.id);
const orderRequest = {
  method: 'POST', token, expected: [201],
  body: { eventoId: event.id, cantidad: 1, claveSolicitud: id }
};
const order = await request('/api/ordenes', orderRequest);
const retry = await request('/api/ordenes', orderRequest);
assert.equal(retry.id, order.id, 'Repetir la solicitud debe conservar el ID de la orden');
let observed;
for (let attempt = 0; attempt < 90; attempt++) {
  observed = await request('/api/ordenes/' + order.id, { token });
  if (observed.estado === 'CONFIRMADA') break;
  assert.equal(observed.estado, 'PENDIENTE');
  await sleep(3000);
}
assert.equal(observed.estado, 'CONFIRMADA', 'La compra asíncrona no se confirmó');
const tickets = await request('/api/tickets', { token });
const matching = tickets.content.filter(t => t.ordenId === order.id);
assert.equal(matching.length, 1);
assert.equal(matching[0].eventoId, event.id);
assert.equal(matching[0].usuarioId, user.id);
const disponibilidad = await request('/api/eventos/' + event.id + '/disponibilidad', { token });
assert.equal(disponibilidad.disponibles, 1);
const validation = { codigo: matching[0].codigo, eventoId: event.id };
await request('/api/tickets/validaciones', { method: 'POST', token, body: validation, expected: [403] });
const entry = await request('/api/tickets/validaciones', {
  method: 'POST', token: staff, body: validation
});
assert.equal(entry.id, matching[0].id);
assert.equal(entry.estado, 'USADO');
await request('/api/tickets/validaciones', { method: 'POST', token: staff, body: validation, expected: [409] });
const evidence = { revision: REVISION, api: base.origin, inicio: new Date(start).toISOString(),
  fin: new Date().toISOString(), evento: event.id, orden: order.id, estado: observed.estado,
  ticket: matching[0].id, estadoTicket: entry.estado, aforoDisponible: disponibilidad.disponibles,
  accesoInternoPublico: 404, segundoIngreso: 409,
  crudEvento: { id: crud.id, creacion: 201, lectura: 200, actualizacion: 200,
    capacidadPersistida: reloaded.capacidad, eliminacion: 204, lecturaTrasEliminar: 404 },
  validacionCapacidad: 400, reintentoMismaOrden: retry.id };
const json = JSON.stringify(evidence, null, 2) + '\n';
if (process.env.EVIDENCE_FILE) await writeFile(process.env.EVIDENCE_FILE, json);
process.stdout.write(json);
