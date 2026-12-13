import assert from 'node:assert/strict';
import { writeFile } from 'node:fs/promises';
import { performance } from 'node:perf_hooks';
import { setTimeout as sleep } from 'node:timers/promises';

const { API_URL, AUTH_TOKEN, ADMIN_EMAIL, ADMIN_PASSWORD, EVIDENCE_FILE, FASE = 'catalogo' } = process.env;
const concurrency = Number(process.env.CLIENTS ?? 1);
const duration = Number(process.env.DURATION_SECONDS ?? 15);
const pause = Number(process.env.PAUSE_MS ?? 0);
assert(API_URL, 'Configura API_URL');
assert(Number.isInteger(concurrency) && concurrency >= 1 && concurrency <= 16, 'CLIENTS debe estar entre 1 y 16');
assert(Number.isInteger(duration) && duration >= 2 && duration <= 90, 'DURATION_SECONDS debe estar entre 2 y 90');
assert(Number.isInteger(pause) && pause >= 0 && pause <= 1000, 'PAUSE_MS debe estar entre 0 y 1000');
const base = new URL(API_URL);
assert(base.protocol === 'https:' || (base.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(base.hostname)),
  'Usa el gateway local o el endpoint HTTPS del laboratorio');

async function login() {
  if (AUTH_TOKEN) return AUTH_TOKEN;
  assert(ADMIN_EMAIL && ADMIN_PASSWORD, 'Configura AUTH_TOKEN o el correo y la clave de la cuenta de prueba');
  const result = await fetch(new URL('/api/auth/login', base), {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ email: ADMIN_EMAIL, password: ADMIN_PASSWORD }),
    signal: AbortSignal.timeout(10000)
  });
  assert.equal(result.status, 200, 'Falló la autenticación de la cuenta de prueba');
  return (await result.json()).accessToken;
}

const token = await login();
const path = '/api/eventos?page=0&size=5';
const target = new URL(path, base);
const headers = { Authorization: `Bearer ${token}` };
const statusCounts = {};
const latencies = [];
const inicio = new Date().toISOString();
const started = performance.now();
const deadline = started + duration * 1000;

async function worker() {
  while (performance.now() < deadline) {
    const before = performance.now();
    let status = 'red';
    try {
      const response = await fetch(target, { headers, signal: AbortSignal.timeout(6000) });
      if (response.status === 200) {
        status = Array.isArray((await response.json()).content) ? '200' : 'respuesta-invalida';
      } else {
        await response.arrayBuffer();
        status = String(response.status);
      }
    } catch (error) {
      status = error.name === 'TimeoutError' ? 'timeout' : 'red';
    }
    latencies.push(performance.now() - before);
    statusCounts[status] = (statusCounts[status] ?? 0) + 1;
    if (pause > 0) await sleep(Math.min(pause, Math.max(0, deadline - performance.now())));
  }
}

await Promise.all(Array.from({ length: concurrency }, () => worker()));
const elapsed = (performance.now() - started) / 1000;
latencies.sort((a, b) => a - b);
const successes = statusCounts['200'] ?? 0;
const result = {
  fase: FASE, inicio, api: base.origin, ruta: path, concurrencia: concurrency,
  pausaEntrePeticionesMs: pause,
  segundos: Number(elapsed.toFixed(2)), peticiones: latencies.length, respuestas: statusCounts,
  peticionesPorSegundo: Number((latencies.length / elapsed).toFixed(2)),
  latenciaP95Ms: Math.round(latencies[Math.ceil(latencies.length * .95) - 1]),
  errores: latencies.length - successes
};
const output = JSON.stringify(result, null, 2) + '\n';
if (EVIDENCE_FILE) await writeFile(EVIDENCE_FILE, output);
process.stdout.write(output);
assert(successes > 0 && result.errores === 0, 'La prueba de carga registró errores');
