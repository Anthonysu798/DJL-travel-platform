import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { test } from 'node:test';
import { createRequestHandler } from '../../../services/api/src/http/handler.mjs';
import { composeRoutes } from '../../../services/api/src/http/router.mjs';
import { apiRoutes } from '../../../services/api/src/routes/index.mjs';
import * as security from '../../../services/api/src/security/index.mjs';
import { identityLimits } from '../../../services/api/src/security/throttle.mjs';
import { fakeDatabase, lookupKey, synthetic, withEnv } from './fake-database.mjs';
import { close, listen, send } from './http-harness.mjs';

// PM decision 36 (V11-SEC.1): the identity budgets, driven past their limits through the real HTTP handler, the real
// route table and the real security module, with an in-memory database and a fake clock. Each refused request is
// 429 RATE_LIMITED with a Retry-After header counting down (whole seconds, rounded up) to the moment the oldest
// accepted request leaves the one-minute window; the budget is usable again exactly then. Refused requests do no
// database work.

const t0 = Date.parse('2026-12-07T12:00:00Z');
const minute = 60_000;

async function harness(database) {
  let clock = t0;
  const config = { now: () => new Date(clock), environment: 'local', identity: { passwordAuth: true }, lookupKey };
  const deps = {
    database, config, security, services: {}, log: { warn() {} }, health: { expectedHead: null, providers: {}, advisory: {} },
    bookings: { providers: { travel: {}, payments: {} } }, servicing: {}, inbox: {},
  };
  const server = createServer(createRequestHandler({ route: composeRoutes(apiRoutes(deps)), config, legacyLogger: { error() {} } }));
  const port = await listen(server);
  return {
    at: ms => { clock = t0 + ms; },
    post: (path, body, headers = {}) => send(port, { method: 'POST', path, body, headers }),
    close: () => close(server),
  };
}

const limited = response => response.status === 429;
function assertRefused(response, seconds, label) {
  assert.equal(response.status, 429, label);
  assert.equal(response.headers['retry-after'], String(seconds), label + ': Retry-After');
  assert.deepEqual(response.json, { error: { code: 'RATE_LIMITED', message: `Too many requests. Try again in ${seconds} second${seconds === 1 ? '' : 's'}.` } }, label);
}

/**
 * Spends a budget at t0, then checks the refusal, its countdown, that refusals do no database work and are not
 * charged, and that the budget returns when the window has passed.
 * @param {{request: () => Promise<object>, allowed: (response: object) => void, max: number, database: object, h: object, label: string}} input
 */
async function exhaustAndRecover({ request, allowed, max, database, h, label }) {
  h.at(0);
  for (let attempt = 1; attempt <= max; attempt++) {
    const response = await request();
    assert.ok(!limited(response), `${label}: request ${attempt} of ${max} is within the budget`);
    allowed(response);
  }
  const statements = database.state.statements.length;
  assertRefused(await request(), 60, `${label}: request ${max + 1} at t0`);
  assert.equal(database.state.statements.length, statements, `${label}: a refused request does no database work`);
  h.at(30_000);
  assertRefused(await request(), 30, `${label}: half a window later`);
  // A part second rounds up (29.5 s left is 30), so a client that waits Retry-After is never refused for being early.
  h.at(30_500);
  assertRefused(await request(), 30, `${label}: 29.5 seconds left`);
  h.at(minute - 1);
  assertRefused(await request(), 1, `${label}: one millisecond before the window ends`);
  assert.equal(database.state.statements.length, statements, `${label}: still no database work while refused`);
  // Refusals were not charged, so the whole budget is back once the first requests leave the window.
  h.at(minute);
  for (let attempt = 1; attempt <= max; attempt++) {
    const response = await request();
    assert.ok(!limited(response), `${label}: after the window, request ${attempt} of ${max} is accepted again`);
    allowed(response);
  }
  assertRefused(await request(), 60, `${label}: the renewed budget is spent`);
}

test('POST /v1/travelers (sign-up): 10 per source per minute, then 429 with Retry-After, reset after the window', async () => {
  assert.deepEqual(identityLimits.signUpPerSource, { windowMs: minute, max: 10 });
  const database = fakeDatabase();
  const h = await harness(database);
  try {
    await exhaustAndRecover({
      database, h, label: 'sign-up', max: 10,
      // A refused password still spends the budget: it is charged before the body is read.
      request: () => h.post('/v1/travelers', { email: 'synthetic.signup@example.invalid', password: 'short' }),
      allowed: response => assert.deepEqual([response.status, response.json.error.code], [400, 'INVALID_DETAILS']),
    });
    // Each route has its own budget: password sign-in from the same source is still served.
    assert.equal((await h.post('/v1/session/password', { email: 'synthetic.signup@example.invalid', password: '' })).status, 401,
      'sign-up and password sign-in keep separate budgets');
  } finally {
    await h.close();
  }
});

test('POST /v1/session/password: 30 per source per minute, then 429 with Retry-After, reset after the window', async () => {
  assert.deepEqual(identityLimits.passwordPerSource, { windowMs: minute, max: 30 });
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_LIMIT2', email: 'limit.person@example.invalid', password: 'amber meadow transit lantern' });
  const h = await harness(database);
  try {
    await exhaustAndRecover({
      database, h, label: 'password sign-in', max: 30,
      request: () => h.post('/v1/session/password', { email: 'limit.person@example.invalid', password: 'amber meadow transit lantern' }),
      allowed: response => {
        assert.equal(response.status, 200);
        assert.match(response.json.token, /^[a-f0-9]{64}$/);
      },
    });
    assert.equal(database.state.sessions.length, 60, 'only accepted sign-ins opened sessions');
  } finally {
    await h.close();
  }
});

test('POST /v1/session: 60 per source per minute, then 429 with Retry-After, reset after the window', async () => {
  assert.deepEqual(identityLimits.sessionPerSource, { windowMs: minute, max: 60 });
  await withEnv(synthetic, async () => {
    const database = fakeDatabase();
    database.addFixtureTraveler('traveler_A');
    const h = await harness(database);
    try {
      await exhaustAndRecover({
        database, h, label: 'session', max: 60,
        request: () => h.post('/v1/session', { alias: 'traveler_A', audience: 'traveler' }),
        allowed: response => assert.deepEqual([response.status, response.json.alias], [200, 'traveler_A']),
      });
    } finally {
      await h.close();
    }
  });
});

test('POST /v1/session/step-up: 10 per session and 30 per source per minute, each 429 with Retry-After and reset', async () => {
  assert.deepEqual(identityLimits.stepUpPerSession, { windowMs: minute, max: 10 });
  assert.deepEqual(identityLimits.stepUpPerSource, { windowMs: minute, max: 30 });
  await withEnv(synthetic, async () => {
    const database = fakeDatabase({ authenticated: ({ audience }) => (audience === 'staff' ? [staff] : []) });
    const staff = database.addStaff('staff_support', 'support');
    const bearer = () => ({ authorization: 'Bearer ' + randomBytes(32).toString('hex') });
    // Within the budget the proof itself is judged: an empty assertion is refused with 403 and audited.
    const proofRefused = response => {
      assert.deepEqual([response.status, response.json.error.code], [403, 'STEP_UP_REQUIRED']);
      assert.deepEqual(database.state.audit.at(-1), { actor: 'staff_support', action: 'staff_step_up', reason: 'proof_rejected', outcome: 'deny' });
    };

    // Per session: one bearer token spends its own ten.
    let h = await harness(database);
    try {
      const session = bearer();
      await exhaustAndRecover({
        database, h, label: 'step-up per session', max: 10,
        request: () => h.post('/v1/session/step-up', {}, session),
        allowed: proofRefused,
      });
      // Another session from the same source still has its own allowance (10 of the source's 30 are in the window).
      proofRefused(await h.post('/v1/session/step-up', {}, bearer()));
    } finally {
      await h.close();
    }

    // Per source: thirty fresh sessions spend the source budget, so a new session is refused too.
    h = await harness(database);
    try {
      await exhaustAndRecover({
        database, h, label: 'step-up per source', max: 30,
        request: () => h.post('/v1/session/step-up', {}, bearer()),
        allowed: proofRefused,
      });
    } finally {
      await h.close();
    }
  });
});
