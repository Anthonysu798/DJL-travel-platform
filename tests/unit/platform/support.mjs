// Shared helpers for platform composition tests. Synthetic values only; no database, no network beyond
// loopback listeners on ephemeral ports.
import { randomBytes } from 'node:crypto';
import { request as httpRequest } from 'node:http';

export const MOCK_KEY = randomBytes(32).toString('hex');

/** A complete local synthetic environment, as infra/local/stack.py passes it (database never opened). */
export const localEnv = (overrides = {}) => ({
  DJL_LOCAL_MODE: 'synthetic', DATABASE_URL: 'postgresql://djl_local:synthetic@127.0.0.1:55439/djl_mock', DJL_MOCK_KEY: MOCK_KEY, ...overrides,
});

/** Collects structured log lines written by createLogger. */
export function logSink() {
  const lines = [];
  return { lines, write: line => lines.push(JSON.parse(line)), raw: () => lines.map(line => JSON.stringify(line)).join('\n') };
}

/** Listens on an ephemeral loopback port and resolves with the base port. */
export function listen(server) {
  return new Promise(resolve => server.listen(0, '127.0.0.1', () => resolve(server.address().port)));
}

export function close(server) {
  return new Promise(resolve => {
    if (!server.listening) return resolve();
    server.close(() => resolve());
    server.closeAllConnections?.();
  });
}

/** Raw HTTP request so the Host header can be set explicitly (fetch forbids it). */
export function send(port, { method = 'GET', path = '/', headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const payload = body === undefined ? undefined : Buffer.from(typeof body === 'string' ? body : JSON.stringify(body));
    const req = httpRequest({ host: '127.0.0.1', port, method, path, agent: false,
      headers: { host: '127.0.0.1:' + port, ...(payload ? { 'content-type': 'application/json', 'content-length': payload.length } : {}), ...headers } },
    res => {
      const chunks = [];
      res.on('data', chunk => chunks.push(chunk));
      res.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        let json;
        try { json = JSON.parse(text); } catch { json = undefined; }
        resolve({ status: res.statusCode, headers: res.headers, text, json });
      });
    });
    req.on('error', reject);
    if (payload) req.write(payload);
    req.end();
  });
}

/** Resolves after the predicate holds, polling briefly; rejects after timeoutMs. */
export async function until(predicate, timeoutMs = 2_000) {
  const started = Date.now();
  while (!predicate()) {
    if (Date.now() - started > timeoutMs) throw new Error('condition not reached');
    await new Promise(resolve => setTimeout(resolve, 5));
  }
}
