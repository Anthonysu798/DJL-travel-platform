import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { after, before, describe, test } from 'node:test';
import { loadConfig } from '../../../services/api/src/config.mjs';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { retryAfterHeaders } from '../../../services/api/src/http/respond.mjs';
import { methodLabel, routeTemplate } from '../../../services/api/src/http/route-template.mjs';
import { createLogger } from '../../../services/api/src/observability/logger.mjs';
import { apiInstruments, createMetrics } from '../../../services/api/src/observability/metrics.mjs';
import { serviceBusy, tooManyRequests } from '../../../services/api/src/security/throttle.mjs';
import { close, listen, localEnv, logSink, send } from './support.mjs';

const fixedNow = new Date('2026-12-07T12:00:00Z');
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;

// A fake route table: each path picks a behaviour, so the boundary is tested without the database.
async function fakeRoute({ path, body, query }) {
  switch (path) {
    case '/ok': return { status: 200, body: { ok: true } };
    case '/echo': return { status: 201, body: { body, query } };
    case '/limited': throw tooManyRequests(7);
    case '/busy': throw serviceBusy(2);
    case '/forged': throw Object.assign(new ServiceError('RATE_LIMITED', 429, 'Slow down.'), { headers: { 'Retry-After': '7\r\nSet-Cookie: x=1' } });
    case '/bad-hint': throw Object.assign(new ServiceError('INVALID_DATES', 400, 'Enter dates.'), { headers: { 'Retry-After': '9' } });
    case '/crash': throw Object.assign(new Error('db password canary'), { headers: { 'Retry-After': '5' } });
    case '/field': throw new ServiceError('INVALID_DATES', 400, 'Enter valid local travel dates.', { field: 'pickupDate' });
    case '/bad-field': throw new ServiceError('INVALID_DATES', 400, 'Enter valid local travel dates.', { field: 'pickup date<script>' });
    case '/field-5xx': throw new ServiceError('KEY_UNAVAILABLE', 503, 'internal', { field: 'pickupDate' });
    case '/bare-limit': throw new ServiceError('RATE_LIMITED', 429, 'Slow down.');
    case '/bare-busy': throw new ServiceError('SERVICE_BUSY', 503, 'Busy.');
    case '/bare-locked': throw new ServiceError('TOO_MANY_ATTEMPTS', 429, 'Too many attempts.');
    case '/provider-limit': throw Object.assign(new ServiceError('RATE_LIMITED', 503, 'x'), { retryAfterSeconds: 30 });
    case '/plain-503': throw new ServiceError('PROVIDER_UNAVAILABLE', 503, 'x');
    case '/drop': return { dropResponse: true };
    case '/unserializable': return { status: 200, body: { amount: 1n } };
    default: if (path.startsWith('/v1/trips/')) return { status: 200, body: { ok: true } };
      throw new ServiceError('NOT_FOUND', 404, 'This record is unavailable.');
  }
}

function harness(config, { structured = true } = {}) {
  const sink = logSink();
  const legacy = [];
  const metrics = createMetrics();
  const instruments = apiInstruments(metrics);
  const log = structured ? createLogger({ service: 'api', build: 'test-build', write: sink.write, clock: () => fixedNow }) : undefined;
  const server = createServer(createRequestHandler({ route: fakeRoute, config: { now: () => fixedNow, ...config }, log, instruments,
    legacyLogger: { error: line => legacy.push(JSON.parse(line)) } }));
  return { server, sink, legacy, metrics };
}

describe('HTTP boundary composition', () => {
  const local = harness(loadConfig(localEnv()));
  let port;
  before(async () => { port = await listen(local.server); });
  after(() => close(local.server));

  test('a route body that cannot be serialized becomes the generic 500 envelope instead of an unhandled rejection', async () => {
    const result = await send(port, { path: '/unserializable' });
    assert.equal(result.status, 500);
    assert.deepEqual(result.json, { error: { code: 'REQUEST_FAILED', message: 'The service is temporarily unavailable.' } });
    assert.match(result.headers['x-correlation-id'], UUID);
    assert.equal((await send(port, { path: '/ok' })).status, 200);
  });

  test('Host allowlist comes from config.allowedHosts and keeps 10.0.2.2 for the Android emulator', async () => {
    for (const host of ['127.0.0.1:4300', 'localhost:4300', '[::1]:4300', '10.0.2.2:4300', 'localhost']) {
      assert.equal((await send(port, { path: '/ok', headers: { host } })).status, 200, host);
    }
    for (const host of ['evil.test', 'localhost.evil.test', '10.0.2.3:4300', 'LOCALHOST']) {
      const denied = await send(port, { path: '/ok', headers: { host } });
      assert.equal(denied.status, 403, host);
      assert.deepEqual(denied.json, { error: { code: 'ORIGIN_UNAVAILABLE', message: 'This action is unavailable.' } });
    }
    const crossOrigin = await send(port, { path: '/ok', headers: { origin: 'http://evil.test' } });
    assert.equal(crossOrigin.status, 403);
  });

  test('a production allowlist admits only its own hosts, with https origins', async () => {
    const production = harness({ environment: 'production', allowedHosts: ['api.example.test', '127.0.0.1:4300'] });
    const productionPort = await listen(production.server);
    try {
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: 'api.example.test' } })).status, 200);
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: '127.0.0.1:4300' } })).status, 200);
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: 'localhost' } })).status, 403);
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: '10.0.2.2' } })).status, 403);
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: 'api.example.test', origin: 'http://api.example.test' } })).status, 403);
      assert.equal((await send(productionPort, { path: '/ok', headers: { host: 'api.example.test', origin: 'https://api.example.test' } })).status, 200);
    } finally {
      await close(production.server);
    }
  });

  test('Retry-After passes through for 429 and 503 errors only, and only as whole seconds', async () => {
    const limited = await send(port, { path: '/limited' });
    assert.equal(limited.status, 429);
    assert.equal(limited.headers['retry-after'], '7');
    assert.deepEqual(limited.json, { error: { code: 'RATE_LIMITED', message: 'Too many requests. Try again in 7 seconds.' } });
    const busy = await send(port, { path: '/busy' });
    assert.equal(busy.status, 503);
    assert.equal(busy.headers['retry-after'], '2');
    assert.deepEqual(busy.json, { error: { code: 'SERVICE_BUSY', message: 'The service is temporarily unavailable.' } });
    for (const path of ['/bad-hint', '/crash', '/ok', '/plain-503', '/field']) {
      const response = await send(port, { path });
      assert.equal(response.headers['retry-after'], undefined, path);
      assert.equal(response.headers['set-cookie'], undefined, path);
    }
    // A forged hint never reaches the response; RATE_LIMITED still carries the documented default.
    const forged = await send(port, { path: '/forged' });
    assert.deepEqual([forged.status, forged.headers['retry-after'], forged.headers['set-cookie']], [429, '60', undefined]);
    assert.deepEqual(retryAfterHeaders({ headers: { 'Retry-After': '120' } }, 503), { 'Retry-After': '120' });
    assert.deepEqual(retryAfterHeaders({ headers: { 'Retry-After': '123456' } }, 429), {});
    // A five-digit header hint above the one-day cap is refused like an oversized retryAfterSeconds.
    assert.deepEqual(retryAfterHeaders({ headers: { 'Retry-After': '99999' } }, 429), {});
    assert.deepEqual(retryAfterHeaders({ code: 'RATE_LIMITED', headers: { 'Retry-After': '86401' } }, 429), { 'Retry-After': '60' });
    assert.deepEqual(retryAfterHeaders({ headers: { 'Retry-After': '86400' } }, 429), { 'Retry-After': '86400' });
    assert.deepEqual(retryAfterHeaders({ headers: { 'Retry-After': 7 } }, 429), {});
    assert.deepEqual(retryAfterHeaders(undefined, 429), {});
    assert.deepEqual(retryAfterHeaders({ code: 'RATE_LIMITED', headers: { 'Retry-After': '0' } }, 429), { 'Retry-After': '60' });
    assert.deepEqual(retryAfterHeaders({ code: 'RATE_LIMITED', retryAfterSeconds: 86_401 }, 429), { 'Retry-After': '60' });
    assert.deepEqual(retryAfterHeaders({ code: 'RATE_LIMITED', retryAfterSeconds: 1.5 }, 429), { 'Retry-After': '60' });
    assert.deepEqual(retryAfterHeaders({ code: 'SERVICE_BUSY' }, 400), {}, 'only 429 and 503 carry it');
  });

  test('RATE_LIMITED, SERVICE_BUSY and TOO_MANY_ATTEMPTS always carry Retry-After, even without a hint', async () => {
    const expected = { '/bare-limit': [429, '60'], '/bare-busy': [503, '1'], '/bare-locked': [429, '900'], '/provider-limit': [503, '30'] };
    for (const [path, [status, retryAfter]] of Object.entries(expected)) {
      const response = await send(port, { path });
      assert.deepEqual([response.status, response.headers['retry-after']], [status, retryAfter], path);
    }
  });

  test('validation errors name their request field in Error.error.field; 5xx and unsafe fields never do', async () => {
    const named = await send(port, { path: '/field' });
    assert.equal(named.status, 400);
    assert.deepEqual(named.json, { error: { code: 'INVALID_DATES', message: 'Enter valid local travel dates.', field: 'pickupDate' } });
    const unsafe = await send(port, { path: '/bad-field' });
    assert.deepEqual(unsafe.json, { error: { code: 'INVALID_DATES', message: 'Enter valid local travel dates.' } });
    const internal = await send(port, { path: '/field-5xx' });
    assert.deepEqual(internal.json, { error: { code: 'KEY_UNAVAILABLE', message: 'The service is temporarily unavailable.' } });
  });

  test('a forwarded X-Correlation-ID is reused when well formed and echoed; anything else is replaced', async () => {
    const forwarded = 'gw-0123456789abcdef';
    const reused = await send(port, { path: '/ok', headers: { 'x-correlation-id': forwarded } });
    assert.equal(reused.headers['x-correlation-id'], forwarded);
    for (const value of ['short', 'has space 123456', 'a'.repeat(65), '-leading-dash-123', 'semi;colon;12345']) {
      const replaced = await send(port, { path: '/ok', headers: { 'x-correlation-id': value } });
      assert.match(replaced.headers['x-correlation-id'], UUID, value);
    }
    const minted = await send(port, { path: '/limited' });
    assert.match(minted.headers['x-correlation-id'], UUID);
    const line = local.sink.lines.findLast(entry => entry.route === '/:id');
    assert.equal(line.correlationId, minted.headers['x-correlation-id']);
  });

  test('every request emits exactly one structured line with route template, method, status and duration', async () => {
    local.sink.lines.length = 0;
    await send(port, { path: '/v1/trips/0f8fad5b-d9cb-469f-a165-70867728950e/cancel?email=guest@example.com' });
    await send(port, { method: 'POST', path: '/echo', body: { passengerName: 'Synthetic Guest' } });
    await send(port, { path: '/crash' });
    assert.equal(local.sink.lines.length, 3);
    const [trip, echo, crash] = local.sink.lines;
    for (const line of local.sink.lines) {
      assert.equal(line.code, 'HTTP_REQUEST');
      assert.equal(line.service, 'api');
      assert.equal(line.build, 'test-build');
      assert.equal(typeof line.durationMs, 'number');
      assert.ok(line.durationMs >= 0);
      assert.match(line.correlationId, UUID);
      assert.deepEqual(Object.keys(line).sort(), ['build', 'code', 'correlationId', 'durationMs', 'level', 'method', 'route', 'service', 'status', 'ts',
        ...(line.status >= 500 ? ['error'] : [])].sort());
    }
    assert.deepEqual([trip.route, trip.method, trip.status, trip.level], ['/v1/trips/:id/cancel', 'GET', 200, 'info']);
    assert.deepEqual([echo.route, echo.method, echo.status], ['/:id', 'POST', 201]);
    assert.deepEqual([crash.status, crash.level, crash.error], [500, 'error', 'REQUEST_FAILED']);
    const raw = local.sink.raw();
    for (const canary of ['guest@example.com', 'Synthetic Guest', '0f8fad5b', 'db password canary', 'email=']) assert.ok(!raw.includes(canary), canary);
  });

  test('requests are counted by route template and status class', async () => {
    await send(port, { path: '/v1/trips/abc' });
    const text = local.metrics.render();
    assert.match(text, /djl_http_requests_total\{route="\/v1\/trips\/:id",method="GET",status="2xx"\} \d+/);
    assert.match(text, /djl_http_request_duration_seconds_count\{route="\/v1\/trips\/:id",method="GET"\} \d+/);
    assert.ok(!text.includes('abc'));
  });

  test('a dropped response is logged once with status 0 and outcome dropped', async () => {
    local.sink.lines.length = 0;
    await assert.rejects(send(port, { path: '/drop' }));
    assert.equal(local.sink.lines.length, 1);
    assert.equal(local.sink.lines[0].status, 0);
    assert.equal(local.sink.lines[0].outcome, 'dropped');
  });

  test('without a structured logger only 5xx codes reach the legacy sink, as before', async () => {
    const legacy = harness({}, { structured: false });
    const legacyPort = await listen(legacy.server);
    try {
      await send(legacyPort, { path: '/ok' });
      await send(legacyPort, { path: '/limited' });
      const crash = await send(legacyPort, { path: '/crash' });
      assert.deepEqual(legacy.legacy, [{ code: 'REQUEST_FAILED', correlationId: crash.headers['x-correlation-id'] }]);
    } finally {
      await close(legacy.server);
    }
  });
});

test('route templates keep only known static segments and are bounded', () => {
  assert.equal(routeTemplate('/v1/staff/cases/4b8e2c0a-1111-4222-8333-944445555666'), '/v1/staff/cases/:id');
  assert.equal(routeTemplate('/v1/offers/hotel-refund'), '/v1/offers/:id');
  assert.equal(routeTemplate('/v1/trips/x/cancellation-quote'), '/v1/trips/:id/cancellation-quote');
  assert.equal(routeTemplate('/internal/mock-webhooks/travel'), '/internal/mock-webhooks/travel');
  assert.equal(routeTemplate('/readyz'), '/readyz');
  assert.equal(routeTemplate('/'), '/');
  assert.equal(routeTemplate('/a/b/c/d/e/f/g/h'), '/:id/:id/:id/:id/:id/:id/:more');
  assert.equal(routeTemplate('relative'), '/:invalid');
  assert.equal(methodLabel('GET'), 'GET');
  assert.equal(methodLabel('BREW'), 'OTHER');
});
