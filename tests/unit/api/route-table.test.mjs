import assert from 'node:assert/strict';
import { createHash, randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { after, before, describe, test } from 'node:test';
import { ServiceError } from '../../../services/api/src/errors.mjs';
import { bodyLimitFor, bodyMethods, maxBodyBytes, providerWebhookBodyBytes } from '../../../services/api/src/http/body.mjs';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';
import { apiRoutes, routeTable } from '../../../services/api/src/routes/index.mjs';
import * as security from '../../../services/api/src/security/index.mjs';
import { maxQueryKeys, maxQueryValue } from '../../../services/api/src/validation/query.mjs';
import { close, listen, send } from '../platform/support.mjs';

// PM decision 33 (V11-SPINE.2): every registered route, driven through the real HTTP handler, the real route modules
// and the real security module (identity, sign-up, staff), refuses an oversize query with 400 INVALID_QUERY and, when
// it reads a body, refuses an unknown field with 400 and an oversize body with 413. No database: an in-memory double
// answers the statements the identity and staff routes issue; bookings, servicing and the inbox are stubs.

const now = new Date('2026-12-07T12:00:00Z');
const openapi = JSON.parse(readFileSync(new URL('../../../packages/contracts/openapi.json', import.meta.url), 'utf8'));
const contractOperations = Object.entries(openapi.paths).flatMap(([path, item]) =>
  Object.keys(item).filter(method => ['get', 'post', 'put', 'patch', 'delete'].includes(method)).map(method => `${method.toUpperCase()} ${path}`));
const key = entry => `${entry.method} ${entry.path}`;

// Synthetic people, one bearer token each. The double maps a token digest to its person, as sec_sessions does.
const people = Object.fromEntries(['traveler', 'support', 'risk_analyst', 'finance', 'admin', 'auditor'].map((role, index) => [role, {
  alias: role === 'traveler' ? 'traveler_ROUTE2' : `staff_${role}`, person_id: `p${index}`, audience: role === 'traveler' ? 'traveler' : 'staff',
  role, org: 'north', team: 'coast', version: 1, active: true, step_at: null, token: randomBytes(32).toString('hex'),
}]));
const byDigest = new Map(Object.values(people).map(person => [createHash('sha256').update(person.token).digest('hex'), person]));
const staffFor = { workspace: 'support', cases: 'support', risk: 'risk_analyst', refunds: 'finance', access: 'admin', audit: 'auditor', support: 'support' };

function database() {
  const query = async (sql, params = []) => {
    const text = sql.replace(/\s+/g, ' ').trim();
    if (text.startsWith('UPDATE sec_sessions s SET last_seen=$2 FROM sec_people p')) {
      const person = byDigest.get(Buffer.from(params[0]).toString('hex'));
      const rows = person && (params[2] === null || params[2] === person.audience) ? [{ ...person }] : [];
      return { rows, rowCount: rows.length };
    }
    if (/^SELECT 1 FROM sec_people WHERE alias=\$1 AND version=\$2 AND active FOR (SHARE|UPDATE)$/.test(text)) return { rows: [{}], rowCount: 1 };
    if (text.startsWith('SELECT 1 FROM sec_people WHERE alias=$1 AND audience=')) return {rows:[{}],rowCount:1};
    if (text.startsWith('INSERT INTO sec_lookup_attempts')) return { rows: [{ attempts: 1 }], rowCount: 1 };
    if (text.startsWith('SELECT count(*)::int AS total')) return { rows: [{ total: 0 }], rowCount: 1 };
    return { rows: [], rowCount: 0 };
  };
  return { query, connect: async () => ({ query, release() {} }) };
}

const unmatched = async () => { throw new ServiceError('ROUTE_UNMATCHED', 404, 'No route matched.'); };

function stack() {
  const config = {
    platformEnabled:true, now: () => now, environment: 'local', identity: { passwordAuth: true }, lookupKey: Buffer.alloc(32, 7), webhookSecret: Buffer.alloc(32, 3),
  };
  const tripId = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';
  const deps = {
    database: database(), config, security, services: {}, log: { warn() {} },
    health: { expectedHead: null, providers: {}, advisory: {}, timeoutMs: 200 },
    bookings: {
      quote: async () => ({ id: tripId }), purchase: async () => ({ id: tripId }), list: async () => ({ items: [], nextCursor: null }),
      trip: async () => ({ id: tripId }),
      providers: { travel: { verifyWebhook: () => false }, payments: { verifyWebhook: () => false } },
    },
    servicing: { quote: async () => ({ id: tripId }), cancel: async () => ({ id: tripId }) },
    inbox: { acceptWebhook: async () => ({ accepted: false }) },
  };
  // The fallthrough is made visible: a request no module serves answers ROUTE_UNMATCHED instead of NOT_FOUND.
  const route = composeRoutes([...apiRoutes(deps), unmatched]);
  return createServer(createRequestHandler({ route, config, legacyLogger: { error() {} } }));
}

const uuid = '0f8fad5b-d9cb-469f-a165-70867728950e';
// Concrete paths for each table entry ({source} expands to both webhook sources).
function concrete(entry) {
  const id = entry.path.startsWith('/v1/offers/') ? 'hotel-refund' : uuid;
  return entry.path.includes('{source}') ? ['travel', 'payment'].map(source => entry.path.replace('{source}', source)) : [entry.path.replace('{domain}', 'travel').replace('{type}', 'destination').replace('{id}', id)];
}
function headersFor(entry) {
  if (entry.auth === 'none') return {};
  const group = /^\/v1\/staff(?:\/([a-z]+))?/.exec(entry.path)?.[1] ?? 'workspace';
  const role = entry.auth === 'staff' ? staffFor[entry.path.startsWith('/v1/staff') ? group : 'workspace'] : 'traveler';
  return { authorization: 'Bearer ' + people[role].token };
}

// A body each route accepts as far as field checks go, and the error the same body plus one unknown field gets.
const quoteId = '7a1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f71';
const staffCommand = { body: { action: 'add_note', version: 1 }, code: 'INVALID_COMMAND' };
const bodies = {
  'POST /v1/account/authenticator': {body:{action:'confirm',code:'000000'},code:'INVALID_DETAILS'},
  'POST /v1/guest-sessions': {body:{},code:'INVALID_REQUEST'},
  'PUT /v1/favorites/{domain}/{type}/{id}': {body:{},code:'INVALID_REQUEST'},
  'POST /v1/favorites/merge': {body:{"consent": true},code:'INVALID_REQUEST'},
  'PUT /v1/preferences': {body:{"syncHistory": true},code:'INVALID_REQUEST'},
  'POST /v1/search-history': {body:{"vertical": "flight", "place": "YYZ-YVR", "start": "2027-01-18"},code:'INVALID_REQUEST'},
  'PUT /v1/notifications/{id}/read': {body:{},code:'INVALID_REQUEST'},
  'POST /v1/notifications/read-all': {body:{},code:'INVALID_REQUEST'},
  'POST /v1/fare-watches': {body:{"origin": "YYZ", "destination": "YVR", "startDate": "2027-01-18", "guests": 1, "cabin": "economy"},code:'INVALID_REQUEST'},
  'POST /v1/session/challenge': { body: { purpose: 'sign_in', alias: 'staff_support' }, code: 'INVALID_COMMAND' },
  'POST /v1/session/enroll': { body: { challengeId: uuid, credentialId: 'AAAA', clientData: 'AAAA', attestationObject: 'AAAA' }, code: 'INVALID_COMMAND' },
  'POST /v1/session': { body: { alias: 'traveler_NOBODY', audience: 'traveler' }, code: 'INVALID_FIXTURE' },
  'POST /v1/session/step-up': { body: {}, code: 'INVALID_COMMAND' },
  'POST /v1/session/password': { body: { email: 'route.table@example.invalid', password: '' }, code: 'INVALID_DETAILS' },
  'POST /v1/travelers': { body: { email: 'route.table@example.invalid', password: 'short' }, code: 'INVALID_DETAILS' },
  'PUT /v1/account': { body: { saved: false }, code: 'INVALID_DETAILS' },
  'POST /v1/staff/cases/{id}': staffCommand,
  'POST /v1/staff/risk/{id}': staffCommand,
  'POST /v1/staff/refunds/{id}': staffCommand,
  'POST /v1/staff/access/{id}': staffCommand,
  'POST /v1/staff/support/{id}': staffCommand,
  'POST /v1/staff/access': { body: { action: 'invite_suspend_revoke', decision: 'invite', target: 'new_member', version: 0 }, code: 'INVALID_COMMAND' },
  'POST /internal/mock-webhooks/{source}': { body: { id: 'evt_route_table', bookingId: uuid, kind: 'order.accepted', occurredAt: now.toISOString() }, code: 'INVALID_REQUEST' },
  'POST /internal/provider-webhooks/{source}': { body: { id: 'evt_route_table', bookingId: uuid, kind: 'order.accepted', occurredAt: now.toISOString() }, code: 'INVALID_REQUEST' },
  'POST /v1/rental-quotes': {body:{rateKey:uuid},code:'INVALID_REQUEST'},
  'POST /v1/rentals': {body:{quoteId},code:'INVALID_REQUEST'},
  'POST /v1/rentals/{id}/cancel': {body:{},code:'INVALID_REQUEST'},
  'POST /v1/quotes': { body: { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08' }, code: 'INVALID_REQUEST' },
  'POST /v1/bookings': { body: { quoteId, acceptedTotalMinor: 15800, paymentToken: 'tok_mock_visa', passengerName: 'Synthetic Guest', contactEmail: 'guest@example.invalid' }, code: 'INVALID_REQUEST' },
  'POST /v1/trips/{id}/cancellation-quote': { body: {}, code: 'INVALID_REQUEST' },
  'POST /v1/trips/{id}/cancel': { body: { quoteId }, code: 'INVALID_REQUEST' },
  'POST /v1/support/cases': { body: { topic: 'refund', subject: 'Refund question', message: 'Where is my refund?' }, code: 'INVALID_REQUEST' },
  'POST /v1/support/cases/{id}/messages': { body: { message: 'More details' }, code: 'INVALID_REQUEST' },
  'POST /v1/support/cases/{id}/close': { body: {}, code: 'INVALID_REQUEST' },
  'POST /v1/support/assistant': { body: { messages: [{ role: 'user', text: 'Where is my refund?' }] }, code: 'INVALID_REQUEST' },
};

const query = pairs => '?' + pairs.map(([name, value]) => `${name}=${value}`).join('&');
const outcome = response => ({ status: response.status, code: response.json?.error?.code, message: response.json?.error?.message });

const saved = {};
describe('route table (decision 33)', () => {
  let server;
  let port;
  const call = (entry, path, options = {}) => send(port, { method: entry.method, path, headers: { ...headersFor(entry), ...options.headers }, body: options.body });
  before(async () => {
    for (const name of ['NODE_ENV', 'DJL_ENVIRONMENT', 'DJL_LOCAL_MODE']) saved[name] = process.env[name];
    process.env.NODE_ENV = 'test';
    delete process.env.DJL_ENVIRONMENT;
    process.env.DJL_LOCAL_MODE = 'synthetic';
    server = stack();
    port = await listen(server);
  });
  after(async () => {
    await close(server);
    for (const [name, value] of Object.entries(saved)) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  });

  test('the table lists the published contract plus the internal routes, each once', () => {
    const keys = routeTable.map(key);
    assert.equal(new Set(keys).size, keys.length, 'no duplicate entries');
    assert.deepEqual(routeTable.filter(entry => entry.contract).map(key).sort(), [...contractOperations].sort());
    assert.deepEqual(routeTable.filter(entry => !entry.contract).map(key).sort(), ['GET /healthz', 'POST /internal/mock-webhooks/{source}', 'POST /internal/provider-webhooks/{source}']);
    for (const entry of routeTable.filter(item => !item.contract)) assert.ok(entry.reason, key(entry) + ' says why it is outside the contract');
    for (const operation of contractOperations) {
      const [method, path] = operation.split(' ');
      const declared = Boolean(openapi.paths[path][method.toLowerCase()].requestBody);
      assert.equal(routeTable.find(entry => key(entry) === operation).body, declared, operation + ' body flag matches the contract');
    }
    assert.deepEqual(Object.keys(bodies).sort(), routeTable.filter(entry => entry.body).map(key).sort(), 'every body route has a test body');
  });

  test('every entry is served by apiRoutes(), and a path no module serves falls through', async () => {
    for (const entry of routeTable) {
      for (const path of concrete(entry)) {
        const response = await call(entry, path, entry.body ? { body: bodies[key(entry)].body } : {});
        assert.notEqual(response.json?.error?.code, 'ROUTE_UNMATCHED', `${entry.method} ${path} is served`);
      }
    }
    const control = await send(port, { path: '/v1/not-a-route' });
    assert.deepEqual(outcome(control), { status: 404, code: 'ROUTE_UNMATCHED', message: 'No route matched.' });
  });

  test('no other method on a registered path succeeds', async () => {
    const methods = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE'];
    const paths = [...new Set(routeTable.map(entry => entry.path))];
    let probed = 0;
    for (const template of paths) {
      const listed = routeTable.filter(entry => entry.path === template);
      for (const method of methods.filter(verb => !listed.some(entry => entry.method === verb))) {
        // Signed in as the path's audience, so the answer shows how the route treats the method, not authentication.
        const entry = { ...(listed.find(item => item.auth !== 'none') ?? listed[0]), method };
        for (const path of concrete(entry)) {
          const response = await call(entry, path, bodyMethods.includes(method) ? { body: {} } : {});
          probed += 1;
          assert.ok(response.status >= 400, `${method} ${path} answered ${response.status}`);
          assert.ok(['ROUTE_UNMATCHED', 'METHOD_UNAVAILABLE', 'UNAVAILABLE'].includes(response.json?.error?.code),
            `${method} ${path} answered ${response.json?.error?.code}`);
        }
      }
    }
    assert.ok(probed > 100);
  });

  test('every entry refuses an oversize query with 400 INVALID_QUERY before its route runs', async () => {
    const refused = {
      status: 400, code: 'INVALID_QUERY', message: 'This search has too many or too long values.',
    };
    const oversize = {
      'too many keys': query(Array.from({ length: maxQueryKeys + 1 }, (_, index) => ['k' + index, 'v'])),
      'repeated key past the count': query(Array.from({ length: maxQueryKeys + 1 }, () => ['limit', '1'])),
      'value too long': query([['q', 'x'.repeat(maxQueryValue + 1)]]),
      'encoded value too long after decoding': query([['q', '%41'.repeat(maxQueryValue + 1)]]),
      'key too long': query([['k'.repeat(maxQueryValue + 1), 'v']]),
    };
    for (const entry of routeTable) {
      for (const path of concrete(entry)) {
        for (const [label, search] of Object.entries(oversize)) {
          const response = await call(entry, path + search, entry.body ? { body: bodies[key(entry)].body } : {});
          assert.deepEqual(outcome(response), refused, `${entry.method} ${path}: ${label}`);
        }
        // Allowed: the bound itself (32 parameters of 200 characters) never trips INVALID_QUERY on any route.
        const atLimit = query(Array.from({ length: maxQueryKeys }, (_, index) => ['k' + String(index).padStart(2, '0'), 'x'.repeat(maxQueryValue)]));
        const allowed = await call(entry, path + atLimit, entry.body ? { body: bodies[key(entry)].body } : {});
        assert.notEqual(allowed.json?.error?.code, 'INVALID_QUERY', `${entry.method} ${path} at the bound`);
        assert.notEqual(allowed.json?.error?.code, 'ROUTE_UNMATCHED', `${entry.method} ${path} at the bound`);
      }
    }
  });

  test('every entry with a body refuses one unknown field with 400; the same body without it is not refused that way', async () => {
    for (const entry of routeTable.filter(item => item.body)) {
      const { body, code } = bodies[key(entry)];
      for (const path of concrete(entry)) {
        const accepted = outcome(await call(entry, path, { body }));
        const refused = outcome(await call(entry, path, { body: { ...body, unexpectedField: 'x' } }));
        assert.deepEqual([refused.status, refused.code], [400, code], `${entry.method} ${path} with an unknown field`);
        assert.notDeepEqual(accepted, refused, `${entry.method} ${path}: the base body is not refused as an unknown field (${JSON.stringify(accepted)})`);
      }
    }
  });

  test('every entry whose method carries a body refuses one over its limit with 413, before authentication or routing', async () => {
    let checked = 0;
    for (const entry of routeTable.filter(item => bodyMethods.includes(item.method))) {
      for (const path of concrete(entry)) {
        // 16 KiB everywhere except the provider webhook route (256 KiB, http/body.mjs).
        const expected = entry.path === '/internal/provider-webhooks/{source}' ? providerWebhookBodyBytes : maxBodyBytes;
        assert.equal(bodyLimitFor(path), expected, path);
        const big = JSON.stringify({ padding: 'x'.repeat(bodyLimitFor(path)) });
        const response = await send(port, { method: entry.method, path, body: big });
        checked += 1;
        assert.deepEqual(outcome(response), { status: 413, code: 'REQUEST_TOO_LARGE', message: 'This request is too large.' }, `${entry.method} ${path}`);
      }
    }
    assert.ok(checked >= 18);
    // Allowed: a body at the limit is parsed and reaches the route (here a refused field, not a size error).
    const atLimit = JSON.stringify({ padding: 'x'.repeat(maxBodyBytes - 20) });
    assert.ok(Buffer.byteLength(atLimit) <= maxBodyBytes);
    const entry = routeTable.find(item => key(item) === 'POST /v1/quotes');
    assert.deepEqual(outcome(await call(entry, '/v1/quotes', { body: atLimit })).code, 'INVALID_REQUEST');
    // A provider event over 16 KiB (a large Duffel order) is read and handed to the route, which then checks it.
    const event = JSON.stringify({ padding: 'x'.repeat(maxBodyBytes * 4) });
    for (const source of ['travel', 'payment']) {
      const response = await send(port, { method: 'POST', path: '/internal/provider-webhooks/' + source, body: event });
      assert.notEqual(outcome(response).status, 413, source);
    }
  });
});
