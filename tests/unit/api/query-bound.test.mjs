import assert from 'node:assert/strict';
import { createServer } from 'node:http';
import { after, before, describe, test } from 'node:test';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { catalogQuery, tripsQuery } from '../../../services/api/src/validation/requests.mjs';
import { assertBoundedQuery, boundedQueryObject, maxQueryKeys, maxQueryValue } from '../../../services/api/src/validation/query.mjs';
import { close, listen, send } from '../platform/support.mjs';

// PM decision 33: one global query bound in the HTTP handler, applied before routing and before the body is read.
const now = new Date('2026-12-07T12:00:00Z');
const refused = { code: 'INVALID_QUERY', status: 400, message: 'This search has too many or too long values.' };

test('the bound: at most 32 parameters (repeats count) of at most 200 characters, keys included', () => {
  const pairs = count => Array.from({ length: count }, (_, index) => ['k' + index, 'v']);
  assert.doesNotThrow(() => assertBoundedQuery(pairs(maxQueryKeys)));
  assert.doesNotThrow(() => assertBoundedQuery([['q', 'x'.repeat(maxQueryValue)], ['k'.repeat(maxQueryValue), '']]));
  assert.doesNotThrow(() => assertBoundedQuery([]));
  assert.throws(() => assertBoundedQuery(pairs(maxQueryKeys + 1)), refused);
  assert.throws(() => assertBoundedQuery(new URLSearchParams('a=1&'.repeat(maxQueryKeys + 1))), refused, 'a repeated key counts each time');
  assert.throws(() => assertBoundedQuery([['q', 'x'.repeat(maxQueryValue + 1)]]), refused);
  assert.throws(() => assertBoundedQuery([['k'.repeat(maxQueryValue + 1), 'v']]), refused);
  assert.throws(() => assertBoundedQuery([['q', 5]]), refused, 'a parsed value that is not a string');
  assert.throws(() => assertBoundedQuery([['q', ['a', 'b']]]), refused);
  // The refusal names no field and echoes nothing.
  assert.throws(() => assertBoundedQuery([['secret-key-canary', 'x'.repeat(201)]]), error => error.details === undefined && !error.message.includes('canary'));
  assert.deepEqual(boundedQueryObject(new URLSearchParams('a=1&b=2&a=3')), { a: '3', b: '2' }, 'the last repeat wins, as before');
  assert.deepEqual(boundedQueryObject(new URLSearchParams('q=%41%20b+c')), { q: 'A b c' }, 'values are measured and passed decoded');
});

test('route parsers keep the same bound for callers that skip the handler', () => {
  assert.throws(() => catalogQuery('hotel', { ['k'.repeat(201)]: 'v' }, now), refused);
  assert.throws(() => tripsQuery({ cursor: 'x'.repeat(201) }), refused);
  assert.deepEqual(tripsQuery({ unknown: 'tolerated' }), { cursor: undefined, limit: undefined });
  assert.equal(catalogQuery('hotel', { unknownKey: 'tolerated', anotherOne: 'x'.repeat(200) }, now).unknownKey, 'tolerated',
    'unknown catalog keys stay tolerated (documented in routes/catalog.mjs)');
});

describe('the handler bounds every query before routing', () => {
  const calls = [];
  const server = createServer(createRequestHandler({
    route: async ({ method, path, query, body }) => { calls.push({ method, path }); return { status: 200, body: { query, body } }; },
    config: { now: () => now }, legacyLogger: { error() {} },
  }));
  let port;
  before(async () => { port = await listen(server); });
  after(() => close(server));

  test('a bounded query reaches the route unchanged; an oversize one is refused and the route never runs', async () => {
    const allowed = await send(port, { path: '/v1/trips/0f8fad5b-d9cb-469f-a165-70867728950e?a=1&b=x%20y&a=2' });
    assert.equal(allowed.status, 200);
    assert.deepEqual(allowed.json.query, { a: '2', b: 'x y' });
    calls.length = 0;
    for (const path of ['/v1/trips/0f8fad5b-d9cb-469f-a165-70867728950e?q=' + 'x'.repeat(201), '/readyz?' + 'a=1&'.repeat(33),
      '/v1/session?' + 'k'.repeat(201) + '=1', '/healthz?q=' + '%41'.repeat(201)]) {
      const response = await send(port, { path });
      assert.equal(response.status, 400, path.slice(0, 40));
      assert.deepEqual(response.json, { error: { code: 'INVALID_QUERY', message: 'This search has too many or too long values.' } });
      assert.equal(response.headers['retry-after'], undefined);
    }
    assert.deepEqual(calls, [], 'no route ran for a refused query');
  });

  test('the query is checked before the body is read: an oversize query with an oversize body is 400, not 413', async () => {
    calls.length = 0;
    const response = await send(port, { method: 'POST', path: '/v1/quotes?q=' + 'x'.repeat(201), body: { padding: 'x'.repeat(20_000) } });
    assert.deepEqual([response.status, response.json.error.code], [400, 'INVALID_QUERY']);
    const body = await send(port, { method: 'POST', path: '/v1/quotes?q=ok', body: { padding: 'x'.repeat(20_000) } });
    assert.deepEqual([body.status, body.json.error.code], [413, 'REQUEST_TOO_LARGE']);
    const both = await send(port, { method: 'POST', path: '/v1/quotes?q=ok', body: { a: 1 } });
    assert.deepEqual(both.json, { query: { q: 'ok' }, body: { a: 1 } });
    assert.deepEqual(calls, [{ method: 'POST', path: '/v1/quotes' }]);
  });
});
