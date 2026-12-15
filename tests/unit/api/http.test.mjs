import assert from 'node:assert/strict';
import { test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import { maxBodyBytes, parseJsonObject, readBody } from '../../../services/api/src/http/body.mjs';
import { newCorrelationId } from '../../../services/api/src/http/correlation.mjs';
import { defaultAllowedHosts, hostPolicy, parseHost } from '../../../services/api/src/http/hosts.mjs';
import { errorResponse, securityHeaders, sendJson } from '../../../services/api/src/http/respond.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';

test('error envelope keeps client messages for 4xx, hides internals for 5xx and unexpected errors', () => {
  const dates = new ServiceError('INVALID_DATES', 400, 'Enter valid local travel dates.', { field: 'startDate' });
  assert.deepEqual(errorResponse(dates), {
    status: 400, body: { error: { code: 'INVALID_DATES', message: 'Enter valid local travel dates.' } }, logCode: null,
  });
  assert.deepEqual(errorResponse(dates, { includeField: true }).body,
    { error: { code: 'INVALID_DATES', message: 'Enter valid local travel dates.', field: 'startDate' } });
  assert.deepEqual(errorResponse(new ServiceError('ORIGIN_UNAVAILABLE', 403)).body, { error: { code: 'ORIGIN_UNAVAILABLE', message: 'This action is unavailable.' } });
  assert.deepEqual(errorResponse(new ServiceError('SUPPLIER_OUTCOME_UNKNOWN', 503, 'secret detail')), {
    status: 503, body: { error: { code: 'SUPPLIER_OUTCOME_UNKNOWN', message: 'The service is temporarily unavailable.' } }, logCode: 'SUPPLIER_OUTCOME_UNKNOWN',
  });
  for (const error of [new Error('db password in here'), { status: 200, code: 'OK_CODE' }, { status: 400, code: 'lower' }, undefined, 'x']) {
    assert.deepEqual(errorResponse(error), {
      status: 500, body: { error: { code: 'REQUEST_FAILED', message: 'The service is temporarily unavailable.' } }, logCode: 'REQUEST_FAILED',
    });
  }
  assert.equal(errorResponse(new ServiceError('BAD_THING', 400, 'm', { field: 'a b' }), { includeField: true }).body.error.field, undefined);
  assert.equal(errorResponse(new ServiceError('BAD_THING', 503, 'm', { field: 'x' }), { includeField: true }).body.error.field, undefined);
});

test('JSON responses carry the security headers and correlation id', () => {
  const written = {};
  const response = { writeHead: (status, headers) => Object.assign(written, { status, headers }), end: body => { written.body = body; } };
  sendJson(response, 201, { ok: true }, 'cid-1');
  assert.equal(written.status, 201);
  assert.equal(written.body, '{"ok":true}');
  assert.equal(written.headers['X-Correlation-ID'], 'cid-1');
  for (const [name, value] of Object.entries(securityHeaders)) assert.equal(written.headers[name], value);
  assert.match(newCorrelationId(), /^[0-9a-f-]{36}$/);
  assert.notEqual(newCorrelationId(), newCorrelationId());
});

test('bodies parse to plain objects only', () => {
  assert.deepEqual(parseJsonObject(Buffer.alloc(0)), {});
  assert.deepEqual(parseJsonObject(Buffer.from('{"a":1}')), { a: 1 });
  for (const raw of ['[]', 'null', '"x"', '3', '{bad', 'true']) {
    assert.throws(() => parseJsonObject(Buffer.from(raw)), { code: 'INVALID_REQUEST', status: 400 }, raw);
  }
});

function fakeRequest(chunks) {
  let resumed = false;
  return {
    resumed: () => resumed,
    resume() { resumed = true; },
    async *iterator() { for (const chunk of chunks) yield Buffer.from(chunk); },
  };
}

test('readBody returns raw bytes and rejects oversized bodies', async () => {
  const { raw, body } = await readBody(fakeRequest(['{"a":', '2}']));
  assert.equal(raw.toString(), '{"a":2}');
  assert.deepEqual(body, { a: 2 });
  const big = fakeRequest(['x'.repeat(maxBodyBytes), 'y']);
  await assert.rejects(readBody(big), { code: 'REQUEST_TOO_LARGE', status: 413 });
  assert.equal(big.resumed(), true);
  await assert.rejects(readBody(fakeRequest(['x'.repeat(11)]), { limit: 10 }), { code: 'REQUEST_TOO_LARGE' });
});

test('host policy: today\'s loopback names by default, exact Origin match, configurable list', () => {
  const guard = hostPolicy({});
  for (const host of ['127.0.0.1', 'localhost:4300', '[::1]:4300', '10.0.2.2:4300', 'localhost']) guard({ host });
  guard({ host: '127.0.0.1:4300', origin: 'http://127.0.0.1:4300' });
  for (const headers of [{ host: 'evil.test' }, { host: '' }, {}, { host: 'localhost.evil.test' }, { host: 'LOCALHOST' },
    { host: 'localhost:999999' }, { host: '127.0.0.1:4300', origin: 'http://evil.test' }, { host: '127.0.0.1:4300', origin: 'https://127.0.0.1:4300' }]) {
    assert.throws(() => guard(headers), { code: 'ORIGIN_UNAVAILABLE', status: 403 }, JSON.stringify(headers));
  }
  assert.deepEqual(defaultAllowedHosts, ['127.0.0.1', 'localhost', '[::1]', '10.0.2.2']);
  const production = hostPolicy({ environment: 'production', allowedHosts: ['api.example.test'] });
  production({ host: 'api.example.test', origin: 'https://api.example.test' });
  assert.throws(() => production({ host: 'api.example.test', origin: 'http://api.example.test' }), { code: 'ORIGIN_UNAVAILABLE' });
  assert.throws(() => production({ host: 'localhost' }), { code: 'ORIGIN_UNAVAILABLE' });
  // Config may list a host with a port; that entry admits only that port.
  const ported = hostPolicy({ environment: 'production', allowedHosts: ['api.example.test:8443', '[::1]:4300'] });
  ported({ host: 'api.example.test:8443', origin: 'https://api.example.test:8443' });
  ported({ host: '[::1]:4300' });
  for (const host of ['api.example.test', 'api.example.test:443', '[::1]', '[::1]:4301', 'api.example.test:8443x']) {
    assert.throws(() => ported({ host }), { code: 'ORIGIN_UNAVAILABLE' }, host);
  }
  for (const allowedHosts of [[], 'localhost', [''], [3]]) hostPolicy({ allowedHosts })({ host: 'localhost' });
  assert.deepEqual(parseHost('[::1]:80'), { name: '[::1]', port: '80' });
  assert.equal(parseHost('a b'), null);
  assert.equal(parseHost(undefined), null);
});

test('routes compose in order and unmatched requests are unavailable', async () => {
  const calls = [];
  const route = composeRoutes([
    async context => { calls.push('first'); return context.path === '/a' ? { status: 200, body: 'a' } : null; },
    async context => { calls.push('second'); return context.path === '/b' ? { status: 201, body: 'b' } : undefined; },
  ]);
  assert.deepEqual(await route({ path: '/a' }), { status: 200, body: 'a' });
  assert.deepEqual(await route({ path: '/b' }), { status: 201, body: 'b' });
  await assert.rejects(route({ path: '/c' }), { code: 'NOT_FOUND', status: 404 });
  assert.deepEqual(calls, ['first', 'first', 'second', 'first', 'second']);
});
