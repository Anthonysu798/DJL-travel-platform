import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { after, before, test } from 'node:test';
import { bookingApi } from '../../services/api/src/server.mjs';
import { mockConfig } from '../../services/api/src/config.mjs';
import { getOffer } from '../../services/api/src/integrations/travel/mock.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { provisionStaff } from '../security/staff-authenticator.mjs';

const config = mockConfig();
const name = new URL(config.databaseUrl).pathname;
assert.match(name, /^\/djl_mock_reviewer_[a-f0-9]{12}$/);
let clock = new Date('2026-12-04T07:00:00Z');
config.now = () => clock;
const roles = {
  support: ['cases'], manager: ['cases'], risk_analyst: ['risk'],
  finance: ['refunds'], admin_A: ['access'], admin_B: ['access'], auditor: ['audit'],
  support_peer: ['cases'], support_other: ['cases'], risk_peer: ['risk'], reviewer_risk_unassigned: ['risk'],
};
const groups = ['cases', 'risk', 'refunds', 'access', 'audit'];
const auth = {};
const diagnostics = [];
const canaries = ['Review Canary Name', 'review-canary@example.invalid', 'Independent canary note'];
let database, server, origin, worker, traveler, foreign, primary, other, held;

async function request(path, { token, body, method = body ? 'POST' : 'GET', headers = {} } = {}) {
  const res = await fetch(origin + path, {
    method, headers: { ...headers, ...(token ? { Authorization: 'Bearer ' + token } : {}), 'Content-Type': 'application/json' },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  return { status: res.status, data: await res.json(), cache: res.headers.get('cache-control') };
}
async function checked(status, path, options, message = path) {
  const result = await request(path, options);
  assert.equal(result.status, status, message + ' · ' + (result.data.error?.code ?? result.status));
  assert.match(result.cache ?? '', /no-store/);
  return result.data;
}
const staff = (alias, path = '', body, code = 200) =>
  checked(code, '/v1/staff' + path, { token: auth[alias].token, body }, alias + ' · ' + path.split('/')[1]);
const advance = (millis) => { clock = new Date(+clock + millis); };
async function drain() {
  for (let count = 0; count < 35 && await worker.runOnce(clock); count++);
}
async function buy(token, offerId, includeContact = false) {
  // POST /v1/quotes requires travel dates (hotels also an end date); take them from the offer's details.
  const { startDate, endDate } = getOffer(offerId, {}, { now: clock }).details;
  const q = await checked(201, '/v1/quotes', { token, body: { offerId, startDate, ...(endDate ? { endDate } : {}) } });
  const trip = await checked(202, '/v1/bookings', {
    token, headers: { 'Idempotency-Key': randomUUID() },
    body: {
      quoteId: q.id, acceptedTotalMinor: q.totalMinor, paymentToken: 'tok_mock_success',
      ...(includeContact ? { passengerName: canaries[0], contactEmail: canaries[1] } : {}),
    },
  });
  return trip.id;
}
async function fresh(alias) {
  assert.equal((await auth[alias].key.stepUp(auth[alias].token)).status, 200);
}
function noCanaries(value) {
  const rendered = JSON.stringify(value);
  for (const canary of canaries) assert.equal(rendered.includes(canary), false, 'returned a raw synthetic canary');
}

before(async () => {
  database = openDatabase(config.databaseUrl);
  await migrate(database);
  await database.query(`INSERT INTO sec_people(alias,person_id,audience,role,org,team)
    VALUES ('reviewer_risk_unassigned','reviewer_risk_unassigned','staff','risk_analyst','north','coast')`);
  const logger = {
    error: (value) => diagnostics.push(value),
    warn: (value) => diagnostics.push(value),
  };
  server = bookingApi(database, config, logger);
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  origin = 'http://127.0.0.1:' + server.address().port;
  worker = orderWorker(database, security, { logger, config });
  for (const alias of Object.keys(roles)) {
    const key = await provisionStaff(request, database, alias);
    const session = await key.signIn();
    assert.equal(session.status, 200, alias);
    auth[alias] = { key, token: session.data.token };
  }
  traveler = (await checked(200, '/v1/session', { body: { alias: 'traveler_A', audience: 'traveler' } })).token;
  foreign = (await checked(200, '/v1/session', { body: { alias: 'traveler_B', audience: 'traveler' } })).token;
  primary = await buy(traveler, 'hotel-refund', true);
  other = await buy(foreign, 'hotel-refund');
  held = await buy(traveler, 'flight-risk');
  await drain();
});
after(async () => {
  await new Promise(resolve => server?.close(resolve) ?? resolve());
  await database?.end();
});

test('mock live-config isolation and audience boundary', async () => {
  for (const override of [
    { NODE_ENV: 'production' }, { DJL_TRAVEL_MODE: 'live' }, { DJL_PAYMENT_MODE: 'live' },
    { DATABASE_URL: 'postgresql://example.invalid/djl_mock' },
  ]) assert.throws(() => mockConfig({ ...process.env, ...override }));
  await checked(401, '/v1/staff', { token: traveler });
  await checked(401, '/v1/staff', {});
  await checked(401, '/v1/trips', { token: auth.support.token });
  await checked(401, '/v1/session', { body: { alias: 'support', audience: 'staff' } });
});

test('workspace/list matrix: each role receives only its expected module and scoped records', async () => {
  for (const [role, allowed] of Object.entries(roles)) {
    const workspace = await staff(role);
    assert.deepEqual(Object.keys(workspace.counts), allowed);
    for (const group of groups) {
      const status = allowed.includes(group) ? 200 : 404;
      const result = await staff(role, '/' + group + '?limit=2', undefined, status);
      if (status === 200) assert.ok(result.items.length <= 2);
      noCanaries(result);
    }
  }
  assert.equal((await staff('support_peer')).counts.cases, 0);
  assert.equal((await staff('support_other')).counts.cases, 1);
  assert.equal((await staff('reviewer_risk_unassigned')).counts.risk, 0);
  assert.equal((await staff('risk_peer')).counts.risk, 1);
  assert.equal((await staff('risk_analyst')).counts.risk, 1);
  assert.ok((await staff('support_other','/cases?q=' + primary)).items.length === 0);
  const foreignResult = await staff('support','/cases/' + other, undefined, 404);
  assert.deepEqual(foreignResult, await staff('support','/cases/' + randomUUID(), undefined, 404));
  const foreignTrip = await checked(404, '/v1/trips/' + primary + '/receipt', { token: foreign });
  assert.deepEqual(foreignTrip,
    await checked(404, '/v1/trips/' + randomUUID() + '/receipt', { token: foreign }));
  const own = await checked(200, '/v1/trips/' + primary + '/receipt', { token: traveler });
  assert.equal(own.details.passengerName === canaries[0], true, 'owner receipt shows the passenger name');
  assert.equal(JSON.stringify(own).includes(canaries[1]), false, 'owner receipt excludes contact email');
});

test('case actions preserve masked defaults, step-up and assignment scope', async () => {
  const path = '/cases/' + primary;
  for (const role of Object.keys(roles)) {
    const permitted = ['support', 'manager'].includes(role);
    const result = await staff(role, path, undefined, permitted ? 200 : 404);
    if (permitted) assert.equal(result.fields.contact, 'Masked');
    noCanaries(result);
  }
  let row = await staff('support', path);
  const action = (name, props = {}) => ({ action: name, version: row.version, ...props });
  await staff('support', path, action('assign', { target: 'support_peer' }), 403);
  await staff('manager', path, action('assign', { target: 'support_other' }), 404);
  await staff('manager', path, action('reveal_contact', { reason: 'contact_followup' }), 403);
  await staff('support', path, action('reveal_contact', { reason: 'contact_followup' }), 403);
  await fresh('support');
  const revealed = await staff('support', path, action('reveal_contact', { reason: 'contact_followup' }));
  assert.equal(revealed.fields.contact === canaries[1], true);
  assert.equal(new Date(revealed.fields.revealExpiresAt).getTime() - clock.getTime(), 15_000);
  advance(15_001);
  assert.equal((await staff('support', path)).fields.contact, 'Masked');
  for (const role of ['support', 'manager']) {
    row = await staff(role, path, action('add_note', { reason: canaries[2] }));
    noCanaries(row);
  }
  row = await staff('manager', path, action('assign', { target: 'support_peer' }));
  await staff('support', path, action('add_note', { reason: 'former assignee' }), 404);
  row = await staff('manager', path, action('assign', { target: 'support' }));
  assert.equal(row.fields.assignee, 'support');
});

test('risk, refund and access mutations require the expected principals', async () => {
  const risk = '/risk/' + held;
  let row = await staff('risk_analyst', risk);
  const release = { action: 'hold_release_or_decline', version: row.version, decision: 'release', reason: 'reviewed' };
  await staff('manager', risk, release, 404);
  await staff('reviewer_risk_unassigned', risk, release, 404);
  await fresh('risk_analyst');
  await staff('risk_analyst', risk, release);
  await drain();
  assert.equal((await checked(200, '/v1/trips/' + held, { token: traveler })).status, 'ticketed');

  const casePath = '/cases/' + primary;
  row = await staff('support', casePath);
  await staff('support', casePath, {
    action: 'request_refund', version: row.version, amountMinor: 1100, currency: 'USD', reason: 'service adjustment',
  });
  const [refund] = (await staff('finance', '/refunds')).items;
  assert.ok(refund);
  const refundPath = '/refunds/' + refund.id;
  const approve = { action: 'approve_or_reject', version: refund.version, decision: 'approve' };
  await staff('support', refundPath, approve, 404);
  await fresh('finance');
  await staff('finance', refundPath, { ...approve, amountMinor: 1101 }, 409);
  await staff('finance', refundPath, approve);
  await staff('finance', refundPath, approve, 403);
  await drain();
  assert.equal((await checked(200, '/v1/trips/' + primary, { token: traveler })).refundedMinor, 1100);
  assert.equal((await staff('finance', refundPath)).status, 'settled');

  await fresh('admin_A');
  await fresh('admin_B');
  const path = '/access/invitee';
  const target = await staff('admin_A', path);
  row = await staff('admin_A', path, {
    action: 'request_or_approve_grant', decision: 'request', version: target.version, role: 'support',
  });
  const grant = { action: 'request_or_approve_grant', decision: 'approve', version: row.version };
  await staff('admin_A', '/access/' + row.id, grant, 403);
  await staff('admin_B', '/access/' + row.id, grant);
  const key = await provisionStaff(request, database, 'invitee');
  const session = await key.signIn();
  assert.equal(session.status, 200);
  await checked(200, '/v1/staff/cases', { token: session.data.token });
  const member = await staff('admin_A', path);
  await staff('admin_A', path, {
    action: 'invite_suspend_revoke', decision: 'suspend', version: member.version,
  });
  await checked(401, '/v1/staff/cases', { token: session.data.token });
  await staff('auditor', casePath, { action: 'add_note', version: 1, reason: 'forbidden' }, 404);
});

test('synthetic canaries stay out of normal staff/client responses, persisted envelopes, audit and diagnostics', async () => {
  noCanaries(await staff('support', '/cases/' + primary));
  noCanaries(await staff('auditor', '/audit?limit=100'));
  for (const table of ['travel_bookings', 'sec_notes', 'sec_audit']) {
    noCanaries((await database.query('SELECT row_to_json(r) FROM ' + table + ' r')).rows);
  }
  noCanaries(diagnostics);
  advance(15 * 60_000 + 1);
  await checked(401, '/v1/staff', { token: auth.support.token });
});
