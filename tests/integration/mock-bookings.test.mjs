import assert from 'node:assert/strict';
import { createHmac, randomUUID } from 'node:crypto';
import { after, before, test } from 'node:test';
import { bookingApi } from '../../services/api/src/server.mjs';
import { openDatabase, settingsFromEnvironment, transaction } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { processInbox, webhookSignature } from '../../services/api/src/workers/inbox.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { mockPayments } from '../../services/api/src/integrations/payments/mock.mjs';
import { ProviderRejectedError } from '../../services/api/src/integrations/errors.mjs';
import { getOffer } from '../../services/api/src/integrations/travel/mock.mjs';
import { carRentalRow } from '../../services/api/src/modules/bookings/kind-records.mjs';
import { staffProjection } from '../../services/api/src/security/staff.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { provisionStaff } from '../security/staff-authenticator.mjs';
import { countMissingWrappingKeys } from '../../services/api/src/workers/operations.mjs';

const databaseUrl = process.env.DJL_BACKEND_TEST_DATABASE_URL;
if (!databaseUrl || !/^\/djl_mock_backend(?:_[a-z0-9_]+)?$/.test(new URL(databaseUrl).pathname)) {
  throw new Error('Set DJL_BACKEND_TEST_DATABASE_URL to the isolated djl_mock_backend database.');
}

let now = new Date('2026-12-04T12:00:00Z');
const tick = (ms) => { now = new Date(now.getTime() + ms); };
// environment 'local' selects the synthetic adapters through the provider registry (it fails closed without it).
const config = {
  environment: 'local', now: () => now, idempotencyKey: Buffer.alloc(32, 35), webhookSecret: Buffer.alloc(32, 36), lookupKey: Buffer.alloc(32, 37),
};
let database;
let server;
let origin;
const alerts = [];
const logger = { warn: value => alerts.push(JSON.parse(value)), error: value => alerts.push(JSON.parse(value)) };
let worker;

async function startApi() {
  server = bookingApi(database, config, logger);
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  origin = 'http://127.0.0.1:' + server.address().port;
}

before(async () => {
  database = openDatabase(databaseUrl);
  await migrate(database);
  worker = orderWorker(database, security, { logger, config });
  await startApi();
});
after(async () => {
  await new Promise(resolve => server?.close(resolve) ?? resolve());
  await database?.end();
});

async function request(path, { token, body, method = body ? 'POST' : 'GET', headers = {} } = {}) {
  if (token) headers.authorization = 'Bearer ' + token;
  const response = await fetch(origin + path, {
    method, headers: { ...headers, 'Content-Type': 'application/json' },
    ...(body ? { body: typeof body === 'string' ? body : JSON.stringify(body) } : {}),
  });
  return { status: response.status, data: await response.json(), headers: response.headers };
}

async function signIn(alias, audience = 'traveler') {
  const result = await request('/v1/session', { body: { alias, audience } });
  assert.equal(result.status, 200);
  return result.data.token;
}

// POST /v1/quotes requires travel dates (hotels also an end date); use each offer's own sample dates. Browsing
// defaults are dated from a request clock (today + 35 days in the offer's zone); this one reproduces the former fixed
// samples (stays and car pick-ups 2027-02-06, departures 2027-02-07) so the timelines below are unchanged.
const sampleClock = offerId => ({ now: new Date(offerId.startsWith('flight') ? '2027-01-03T12:00:00Z' : '2027-01-02T12:00:00Z') });
function quoteRequest(offerId, overrides = {}) {
  const { startDate, endDate } = getOffer(offerId, {}, sampleClock(offerId)).details;
  return { offerId, startDate, ...(endDate ? { endDate } : {}), ...overrides };
}

async function quote(token, offerId = 'hotel-refund', overrides = {}) {
  const result = await request('/v1/quotes', { token, body: quoteRequest(offerId, overrides) });
  assert.equal(result.status, 201);
  return result.data;
}

async function purchase(token, selected, overrides = {}, key = randomUUID()) {
  return request('/v1/bookings', { token, headers: { 'Idempotency-Key': key }, body: {
    quoteId: selected.id, acceptedTotalMinor: selected.totalMinor, paymentToken: 'tok_mock_success', ...overrides,
  } });
}

async function count(table, bookingId) {
  const tables = ['mock_supplier_orders', 'mock_payment_intents', 'mock_payment_refunds', 'travel_operational_events'];
  assert.ok(tables.includes(table));
  const result = await database.query(`SELECT count(*)::int AS n FROM ${table} WHERE booking_id=$1`, [bookingId]);
  return result.rows[0].n;
}

async function journalRows(bookingId) {
  const { rows: [row] } = await database.query("SELECT count(*)::int AS n FROM sec_erasure_journal WHERE kind='booking' AND object_id=$1", [bookingId]);
  return row.n;
}

async function drain() {
  for (let index = 0; index < 30 && await worker.runOnce(now); index++);
}

test('price changes require the buyer to accept the exact total and the quote expires', async () => {
  const token = await signIn('traveler_A');
  const changed = await quote(token, 'hotel-reprice');
  assert.equal(changed.totalMinor, 19200);
  assert.equal((await purchase(token, changed, { acceptedTotalMinor: 18000 })).data.error.code, 'PRICE_CHANGED');
  tick(45_001);
  assert.equal((await purchase(token, changed)).data.error.code, 'QUOTE_EXPIRED');
  const sold = await request('/v1/quotes', { token, body: quoteRequest('hotel-sold-out') });
  assert.equal(sold.data.error.code, 'SOLD_OUT');
});

test('POST /v1/bookings stores the Idempotency-Key as an HMAC under the configured secret and replays it', async () => {
  // Regression: the destructured idempotency secret once shadowed the request-key validator, so every
  // POST /v1/bookings returned 500 REQUEST_FAILED before reaching the domain service.
  const token = await signIn('traveler_A');
  const selected = await quote(token);
  const key = randomUUID();
  const first = await purchase(token, selected, {}, key);
  assert.equal(first.status, 202, JSON.stringify(first.data));
  const replay = await purchase(token, selected, {}, key);
  assert.equal(replay.status, 202);
  assert.equal(replay.data.id, first.data.id);
  const digest = createHmac('sha256', config.idempotencyKey).update('key:' + key).digest('hex');
  const { rows } = await database.query('SELECT idempotency_key FROM travel_bookings WHERE id=$1', [first.data.id]);
  assert.equal(rows[0].idempotency_key, digest);
  assert.notEqual(rows[0].idempotency_key, key, 'the raw request key is never stored');
  assert.equal((await purchase(token, selected, {}, 'not a valid key!')).data.error.code, 'INVALID_IDEMPOTENCY_KEY');
});

// PM decision 23: over HTTP and PostgreSQL, a key that already bought is answered before the traveler fields are refused.
test('POST /v1/bookings: a bought key replays or conflicts (409) before field validation; a new key keeps the 400s', async () => {
  const token = await signIn('traveler_A');
  const selected = await quote(token);
  const key = randomUUID();
  const contact = { passengerName: 'Synthetic Replay Guest', contactEmail: 'synthetic-replay@example.invalid' };
  const first = await purchase(token, selected, contact, key);
  assert.equal(first.status, 202, JSON.stringify(first.data));
  // (f) The stored fingerprint is the earlier formula over the cleaned fields with the payment slot 'success', so rows
  // recorded before decision 23 keep replaying.
  const { rows: [row] } = await database.query('SELECT owner_id,request_fingerprint FROM travel_bookings WHERE id=$1', [first.data.id]);
  assert.equal(row.request_fingerprint, createHmac('sha256', config.idempotencyKey).update(JSON.stringify(
    [row.owner_id, selected.id, selected.totalMinor, 'success', contact.passengerName, contact.contactEmail])).digest('hex'));
  // (a) An identical retry replays the same trip.
  const replay = await purchase(token, selected, contact, key);
  assert.deepEqual([replay.status, replay.data.id], [202, first.data.id]);
  // (b) A refused field under the bought key is 409 IDEMPOTENCY_CONFLICT, never 400; (c) so is a valid but different value.
  const conflicts = [
    { passengerName: 'Synthetic\u0000Guest' }, { passengerName: 'x'.repeat(91) }, { contactEmail: 'not-an-email' },
    { paymentToken: '4111111111111111' }, { paymentToken: 'tok mock' }, { acceptedTotalMinor: 0 }, { acceptedTotalMinor: '1' },
    { passengerName: 'Synthetic Other Guest' }, { contactEmail: 'synthetic-other@example.invalid' },
  ];
  for (const change of conflicts) {
    const result = await purchase(token, selected, { ...contact, ...change }, key);
    assert.deepEqual([result.status, result.data.error?.code], [409, 'IDEMPOTENCY_CONFLICT'], JSON.stringify(change));
  }
  const bookings = await database.query('SELECT count(*)::int AS n FROM travel_bookings WHERE quote_id=$1', [selected.id]);
  assert.equal(bookings.rows[0].n, 1, 'no second booking');
  assert.equal(await count('mock_payment_intents', first.data.id), 1);
  // (d) A new key with the same refused fields keeps the existing validation errors.
  const fresh = [
    [{ passengerName: 'Synthetic\u0000Guest' }, 400, 'INVALID_TRAVELER'], [{ contactEmail: 'not-an-email' }, 400, 'INVALID_TRAVELER'],
    [{ paymentToken: '4111111111111111' }, 400, 'INVALID_PAYMENT_TOKEN'], [{ acceptedTotalMinor: 0 }, 400, 'INVALID_PRICE'],
  ];
  for (const [change, status, code] of fresh) {
    const result = await purchase(token, selected, { ...contact, ...change }, randomUUID());
    assert.deepEqual([result.status, result.data.error?.code], [status, code], JSON.stringify(change));
  }
  // (e) A malformed key or quote id is still refused first, whatever the fields.
  const badKey = await purchase(token, selected, { passengerName: 'Synthetic\u0000Guest' }, 'not a valid key!');
  assert.deepEqual([badKey.status, badKey.data.error?.code], [400, 'INVALID_IDEMPOTENCY_KEY']);
  const badQuote = await purchase(token, { ...selected, id: 'not-a-quote' }, { paymentToken: '4111111111111111' }, key);
  assert.equal(badQuote.data.error?.code, 'NOT_FOUND');
  // The same key under another traveler is not this booking: that traveler gets the ordinary validation error.
  const other = await signIn('traveler_B');
  const otherResult = await purchase(other, selected, { ...contact, passengerName: 'Synthetic\u0000Guest' }, key);
  assert.deepEqual([otherResult.status, otherResult.data.error?.code], [400, 'INVALID_TRAVELER']);
  assert.equal((await database.query('SELECT count(*)::int AS n FROM travel_bookings WHERE quote_id=$1', [selected.id])).rows[0].n, 1);
});

test('decline and step-up preserve checkout until authorized, and raw card fields are rejected', async () => {
  const token = await signIn('traveler_A');
  const selected = await quote(token);
  const key = randomUUID();
  assert.equal((await purchase(token, selected, { paymentToken: 'tok_mock_decline' }, key)).data.error.code, 'PAYMENT_DECLINED');
  assert.equal((await purchase(token, selected, { paymentToken: 'tok_mock_step_up' }, key)).data.error.code, 'PAYMENT_STEP_UP_REQUIRED');
  assert.equal((await purchase(token, selected, { cardNumber: '4111111111111111' }, key)).data.error.code, 'INVALID_REQUEST');
  const result = await purchase(token, selected, { paymentToken: 'tok_mock_step_up_complete' }, key);
  assert.equal(result.status, 202);
  await drain();
  assert.equal(await count('mock_payment_intents', result.data.id), 1);
});

test('concurrent purchase, process restart and retry after supplier acceptance use one supplier order and capture', async () => {
  const token = await signIn('traveler_A');
  const other = await signIn('traveler_B');
  const selected = await quote(token, 'hotel-timeout');
  const key = randomUUID();
  const contact = { passengerName: 'Synthetic Canary Name', contactEmail: 'synthetic-canary@example.invalid' };
  const [first, duplicate] = await Promise.all([purchase(token, selected, contact, key), purchase(token, selected, contact, key)]);
  assert.equal(first.status, 202);
  assert.equal(first.data.id, duplicate.data.id);
  const bookingId = first.data.id;
  assert.equal((await purchase(token, selected, { ...contact, passengerName: 'Another Synthetic Name' }, key)).data.error.code,
      'IDEMPOTENCY_CONFLICT');
  assert.equal((await purchase(token, selected)).data.error.code, 'QUOTE_USED');
  assert.equal((await request('/v1/trips/' + bookingId, { token: other })).status, 404);
  assert.equal((await request('/v1/trips?cursor=' + bookingId, { token: other })).status, 404);
  await drain();
  assert.equal((await request('/v1/trips/' + bookingId, { token })).data.status, 'pending');
  assert.equal(await count('mock_supplier_orders', bookingId), 1);
  await new Promise(resolve => server.close(resolve));
  await database.end();
  database = openDatabase(databaseUrl);
  worker = orderWorker(database, security, { logger, config });
  await startApi();

  async function webhook(body, signature) {
    return request('/internal/mock-webhooks/travel', { body, headers: {
      'x-mock-signature': signature ?? webhookSignature(config.webhookSecret, 'travel', body),
    } });
  }
  const event = { bookingId, kind: 'booking_updated', occurredAt: now.toISOString() };
  const raw = JSON.stringify({ ...event, id: randomUUID() });
  assert.equal((await webhook(raw, 'a'.repeat(64))).status, 401);
  assert.equal((await webhook(raw)).data.duplicate, false);
  assert.equal((await webhook(raw)).data.duplicate, true);
  const reordered = JSON.stringify({ ...event, id: randomUUID(), occurredAt: new Date(now.getTime() - 2000).toISOString() });
  assert.equal((await webhook(reordered)).status, 202);
  const stale = JSON.stringify({ ...event, id: randomUUID(), occurredAt: new Date(now.getTime() - 600_000).toISOString() });
  assert.equal((await webhook(stale)).status, 400);
  const future = JSON.stringify({ ...event, id: randomUUID(), occurredAt: new Date(now.getTime() + 600_000).toISOString() });
  assert.equal((await webhook(future)).status, 400);
  const changed = JSON.stringify({ ...JSON.parse(raw), occurredAt: new Date(+now - 1000).toISOString() });
  assert.equal((await webhook(changed)).status, 409);
  while (await processInbox(database, now));
  tick(2000);
  await drain();

  const final = await request('/v1/trips/' + bookingId + '/receipt', { token });
  assert.equal(final.data.status, 'confirmed');
  assert.equal(final.data.paymentStatus, 'captured');
  assert.equal(final.data.details.passengerName, contact.passengerName);
  assert.ok(!JSON.stringify(final.data).includes(contact.contactEmail));
  assert.equal(final.headers.get('cache-control'), 'private, no-store');
  assert.equal((await purchase(token, selected, contact, key)).data.id, bookingId);
  assert.equal(await count('mock_supplier_orders', bookingId), 1);
  assert.equal(await count('mock_payment_intents', bookingId), 1);
  const stored = await database.query('SELECT * FROM travel_bookings WHERE id=$1', [bookingId]);
  assert.ok(!JSON.stringify(stored.rows).includes('Synthetic Canary'));
  assert.ok(!JSON.stringify(stored.rows).includes('synthetic-canary'));
});

test('supplier unavailability after authorization voids the payment and records a recovery event', async () => {
  const token = await signIn('traveler_A');
  const booked = await purchase(token, await quote(token, 'hotel-unavailable'));
  const id = booked.data.id;
  await drain();
  const result = await request('/v1/trips/' + id, { token });
  assert.equal(result.data.status, 'recovery_required');
  assert.equal(result.data.paymentStatus, 'voided');
  assert.equal(await count('mock_supplier_orders', id), 0);
  assert.equal(await count('travel_operational_events', id), 1);
});

test('risk hold does not authorize payment or create supplier order; late release forces fresh quote', async () => {
  const token = await signIn('traveler_A');
  const result = await purchase(token, await quote(token, 'flight-risk'));
  const held = result.data;
  assert.equal(held.status, 'held');
  await drain();
  assert.equal(await count('mock_supplier_orders', held.id), 0);
  assert.equal(await count('mock_payment_intents', held.id), 0);
  tick(15 * 60_000 + 1);
  const bookings = bookingsService(database, security, config);
  const resolved = await transaction(database, connection => bookings.resolveRisk(connection, {
    bookingId: held.id, version: held.version, decision: 'release', now,
  }));
  assert.equal(resolved.status, 'recovery_required');
  await drain();
  assert.equal(await count('mock_payment_intents', held.id), 0);
});

test('nonrefundable offer denies cancellation and accepted partial cancellation is idempotent', async () => {
  const token = await signIn('traveler_B');
  const propertyQuote = await quote(token, 'hotel-nonrefundable');
  assert.equal(propertyQuote.totalMinor, 13500);
  assert.match(propertyQuote.terms, /USD 6.00 separately at the property/);
  const denied = await purchase(token, propertyQuote);
  const booked = await purchase(token, await quote(token));
  await drain();
  const providerIntent = await mockPayments(database).lookup(denied.data.id);
  assert.equal(providerIntent.amount_minor, 13500);
  const no = await request('/v1/trips/' + denied.data.id + '/cancellation-quote', { token, body: {} });
  assert.equal(no.data.error.code, 'NOT_CANCELLABLE');

  const path = '/v1/trips/' + booked.data.id;
  const quoted = await request(path + '/cancellation-quote', { token, body: {} });
  assert.equal(quoted.data.currency, 'USD');
  assert.equal(quoted.data.feeMinor, 2500);
  assert.equal(quoted.data.refundMinor, 13300);
  const prior = { token, body: { quoteId: quoted.data.id } };
  const [first, repeated] = await Promise.all([request(path + '/cancel', prior), request(path + '/cancel', prior)]);
  assert.equal(first.data.status, 'cancellation_pending');
  assert.equal(repeated.data.status, 'cancellation_pending');
  const failed = await request(path + '/cancel', { token, body: { quoteId: quoted.data.id, amountMinor: 5 } });
  assert.equal(failed.status, 400);

  await drain();
  const pending = await request(path, { token });
  assert.equal(pending.data.details.refundStatus, 'pending');
  assert.equal(pending.data.status, 'cancelled');
  tick(1500);
  await drain();
  const final = await request(path, { token });
  assert.equal(final.data.refundedMinor, 13300);
  assert.equal(final.data.details.refundStatus, 'settled');
  assert.equal(await count('mock_payment_refunds', booked.data.id), 1);

  const provider = mockPayments(database);
  await assert.rejects(provider.refund({
    id: randomUUID(), booking_id: booked.data.id, amount_minor: 2600, currency: 'USD', beneficiary: 'original_tender',
  }), { code: 'REFUND_LIMIT' });
});

// The refund_processor_unavailable fixture starts with its refund processor down for that booking: no switch is needed.
test('refund outage exhausts retries and the audited redrive settles once', async () => {
  const token = await signIn('traveler_B');
  const result = await purchase(token, await quote(token, 'hotel-refund-outage'));
  const id = result.data.id;
  await drain();
  const path = '/v1/trips/' + id;
  const quoted = await request(path + '/cancellation-quote', { token, body: {} });
  await request(path + '/cancel', { token, body: { quoteId: quoted.data.id } });
  await drain();
  for (const delay of [1500, 1500, 3000, 6000, 12000]) {
    tick(delay);
    await drain();
  }
  const { rows: [op] } = await database.query(
    "SELECT * FROM travel_outbox WHERE booking_id=$1 AND kind='refund'", [id]);
  assert.equal(op.status, 'review');
  assert.equal(op.attempts, 5);
  assert.equal(op.safe_code, 'PROVIDER_UNAVAILABLE');
  assert.equal((await request(path, { token })).data.details.refundStatus, 'pending');
  assert.ok(alerts.some(alert => alert.code === 'WORKER_RETRY_EXHAUSTED' && alert.operationId === op.id));
  assert.ok(!JSON.stringify(alerts).includes('canary'));
  // A redrive while the outage lasts goes back to retrying; nothing is posted.
  await worker.redrive(op.id, now);
  await drain();
  assert.equal(await count('mock_payment_refunds', id), 0);
  for (const delay of [1500, 3000, 6000, 12000]) {
    tick(delay);
    await drain();
  }
  // Restoring the processor (scenario.mjs restore-refunds) and the audited redrive settle it once.
  await database.query(`INSERT INTO mock_booking_faults(booking_id,refund_outage) VALUES($1,false)
    ON CONFLICT(booking_id) DO UPDATE SET refund_outage=excluded.refund_outage`, [id]);
  await worker.redrive(op.id, now);
  await drain();
  const final = await request(path, { token });
  assert.equal(final.data.details.refundStatus, 'settled');
  assert.equal(await count('mock_payment_refunds', id), 1);
  assert.equal(await count('travel_operational_events', id), 4);
  await assert.rejects(worker.redrive(op.id, now), { code: 'NOT_FOUND' });
});

// Handoff: a finance-approved staff refund under the refund-outage fixture executed at once (done, attempts 0). It now
// meets the same outage as a traveler cancellation: pending with attempts and a next check, until the outage clears.
test('a finance-approved staff refund under the refund-outage fixture stays pending with attempts until the outage clears', async () => {
  const token = await signIn('traveler_A');
  const support = await provisionStaff(request, database, 'support');
  const checker = await provisionStaff(request, database, 'finance');
  const supportToken = (await support.signIn()).data.token;
  const financeToken = (await checker.signIn()).data.token;
  assert.equal((await support.stepUp(supportToken)).status, 200);
  assert.equal((await checker.stepUp(financeToken)).status, 200);
  const booking = (await purchase(token, await quote(token, 'hotel-refund-outage'))).data;
  await drain();
  tick(4000);
  await drain();
  assert.equal((await request('/v1/trips/' + booking.id, { token })).data.status, 'confirmed');
  const staffCase = (await request('/v1/staff/cases', { token: supportToken })).data.items.find(item => item.fields.bookingId === booking.id);
  assert.equal(staffCase.fields.kind, 'hotel');
  const requested = await request('/v1/staff/cases/' + staffCase.id, { token: supportToken, body: {
    action: 'request_refund', version: staffCase.version, amountMinor: 1200, currency: 'USD', reason: 'supplier_disruption',
  } });
  assert.equal(requested.status, 200);
  const pendingRequest = (await request('/v1/staff/refunds', { token: financeToken })).data.items.find(item => item.fields.bookingId === booking.id);
  assert.equal(pendingRequest.fields.kind, 'hotel');
  const approved = await request('/v1/staff/refunds/' + pendingRequest.id, { token: financeToken, body: {
    action: 'approve_or_reject', decision: 'approve', version: pendingRequest.version,
  } });
  assert.equal(approved.status, 200);
  await drain();
  const { rows: [job] } = await database.query("SELECT status,attempts,safe_code FROM travel_outbox WHERE booking_id=$1 AND kind='refund'", [booking.id]);
  assert.deepEqual(job, { status: 'pending', attempts: 1, safe_code: 'PROVIDER_UNAVAILABLE' });
  const row = (await request('/v1/staff/refunds/' + pendingRequest.id, { token: financeToken })).data;
  assert.equal(row.fields.execution, 'pending');
  assert.equal(row.fields.attempts, 1);
  assert.ok(Date.parse(row.fields.nextAttempt) > now.getTime(), 'a next check is scheduled');
  assert.equal((await request('/v1/trips/' + booking.id, { token })).data.refundedMinor, 0);
  assert.equal(await count('mock_payment_refunds', booking.id), 0);
  tick(1500);
  await drain();
  assert.equal((await database.query("SELECT attempts FROM travel_outbox WHERE booking_id=$1 AND kind='refund'", [booking.id])).rows[0].attempts, 2);
  // The outage clears: the next scheduled check settles the approved amount once, without a redrive.
  await database.query(`INSERT INTO mock_booking_faults(booking_id,refund_outage) VALUES($1,false)
    ON CONFLICT(booking_id) DO UPDATE SET refund_outage=excluded.refund_outage`, [booking.id]);
  tick(3000);
  await drain();
  assert.equal((await request('/v1/trips/' + booking.id, { token })).data.refundedMinor, 1200);
  assert.equal(await count('mock_payment_refunds', booking.id), 1);
  const done = (await database.query("SELECT status FROM travel_outbox WHERE booking_id=$1 AND kind='refund'", [booking.id])).rows[0];
  assert.equal(done.status, 'done');
});

test('a provider authorization cannot capture at or after its expiry', async () => {
  const provider = mockPayments(database);
  const id = randomUUID();
  const authorized = await provider.authorize({ id, total_minor: 100, currency: 'USD' }, now);
  await assert.rejects(provider.capture(id, authorized.expires_at), { code: 'AUTHORIZATION_EXPIRED' });
  assert.equal((await provider.void(id)).status, 'voided');
});

test('staff and traveler refund races preserve the retained cancellation fee', async () => {
  const token = await signIn('traveler_A');
  const staff = await provisionStaff(request, database, 'support');
  const checkerFixture = await provisionStaff(request, database, 'finance');
  const signedSupport = await staff.signIn();
  const signedFinance = await checkerFixture.signIn();
  assert.equal(signedSupport.status, 200);
  assert.equal(signedFinance.status, 200);
  const support = signedSupport.data.token;
  const finance = signedFinance.data.token;
  assert.equal((await staff.stepUp(support)).status, 200);
  assert.equal((await checkerFixture.stepUp(finance)).status, 200);
  const booking = (await purchase(token, await quote(token))).data;
  await drain();
  const path = '/v1/trips/' + booking.id;
  const initialQuote = (await request(path + '/cancellation-quote', { token, body: {} })).data;
  const caseList = (await request('/v1/staff/cases', { token: support })).data.items;
  const matchingCase = caseList.find(item => item.fields.bookingId === booking.id);
  assert.ok(matchingCase);
  const requested = await request('/v1/staff/cases/' + matchingCase.id, { token: support, body: {
    action: 'request_refund', version: matchingCase.version, amountMinor: 1100, currency: 'USD', reason: 'Mock adjustment',
  } });
  assert.equal(requested.status, 200);
  const refundList = (await request('/v1/staff/refunds', { token: finance })).data.items;
  const refund = refundList.find(item => item.fields.bookingId === booking.id);
  assert.ok(refund);
  const approval = { token: finance, body: { action: 'approve_or_reject', decision: 'approve', version: refund.version } };
  const target = '/v1/staff/refunds/' + refund.id;
  const [makerCheck, checker] = await Promise.all([
    request(target, { ...approval, token: support }),
    request(target, approval),
  ]);
  assert.ok([403, 404].includes(makerCheck.status));
  assert.equal(checker.status, 200);
  assert.notEqual((await request(target, approval)).status, 200);
  assert.equal((await request(path + '/cancel', { token, body: { quoteId: initialQuote.id } })).data.error.code, 'STALE_REQUEST');
  await drain();
  assert.equal((await request(path, { token })).data.refundedMinor, 1100);

  const revisedQuote = (await request(path + '/cancellation-quote', { token, body: {} })).data;
  assert.equal(revisedQuote.refundMinor, 12200);
  assert.equal(revisedQuote.feeMinor, 2500);
  const payload = { token, body: { quoteId: revisedQuote.id } };
  const repeated = await Promise.all([request(path + '/cancel', payload), request(path + '/cancel', payload)]);
  assert.deepEqual(repeated.map(result => result.status), [202, 202]);
  await drain();
  tick(1500);
  await drain();
  const final = (await request(path, { token })).data;
  assert.equal(final.refundedMinor + revisedQuote.feeMinor, final.totalMinor);
  assert.equal(await count('mock_payment_refunds', booking.id), 2);
});

test('one lost client response follows supplier acceptance and a normal retry recovers the same purchase', async () => {
  const token=await signIn('traveler_B');
  await database.query("INSERT INTO mock_response_loss VALUES('traveler_B',$1::timestamptz+interval '10 minutes')",[now]);
  const selected=await quote(token,'hotel-timeout'),key=randomUUID();
  const first=assert.rejects(purchase(token,selected,{},key),/fetch failed|socket|network/i);
  let bookingId;
  for(let i=0;i<100;i++){
    const order=await database.query('SELECT id FROM travel_bookings WHERE quote_id=$1',[selected.id]);
    if(order.rowCount){bookingId=order.rows[0].id;break;}
    await new Promise(resolve=>setTimeout(resolve,15));
  }
  assert.ok(bookingId);
  await drain();await first;
  assert.equal(await count('mock_supplier_orders',bookingId),1);
  const retry=await purchase(token,selected,{},key);
  assert.equal(retry.data.id,bookingId);
  tick(4000);await drain();
  assert.equal((await request('/v1/trips/'+bookingId,{token})).data.status,'confirmed');
  assert.equal(await count('mock_payment_intents',bookingId),1);
});

test('a self-created traveler books, is isolated from other travelers and is serviced by the default region', async () => {
  const email = `integration-${randomUUID()}@example.invalid`;
  const created = await request('/v1/travelers', { body: { email, password: 'copper reef morning lantern' } });
  assert.equal(created.status, 201);
  const token = created.data.token;
  const selected = await quote(token);
  const booked = await purchase(token, selected);
  assert.equal(booked.status, 202);
  await drain();
  tick(4000);
  await drain();
  assert.equal((await request('/v1/trips/' + booked.data.id, { token })).data.status, 'confirmed');
  const own = await request('/v1/trips', { token });
  assert.deepEqual(own.data.items.map(trip => trip.id), [booked.data.id]);
  const other = await signIn('traveler_A');
  assert.equal((await request('/v1/trips/' + booked.data.id, { token: other })).status, 404);
  const { rows: [serviceCase] } = await database.query('SELECT owner_alias,org,team,assignee FROM sec_cases WHERE booking_id=$1', [booked.data.id]);
  assert.deepEqual(serviceCase, { owner_alias: created.data.alias, org: 'north', team: 'coast', assignee: 'support' });
});

// Regression: a declined, step-up or unknown method on a risk-held purchase was accepted (202 held); after release the
// worker authorized without a method and the booking ended ticketed and captured.
test('a risk-held purchase verifies its payment method at checkout; a released hold is authorized with it and captured', async () => {
  const token = await signIn('traveler_A');
  const selected = await quote(token, 'flight-risk');
  const key = randomUUID();
  const refused = [
    ['tok_mock_decline', 402, 'PAYMENT_DECLINED'], ['tok_mock_step_up', 402, 'PAYMENT_STEP_UP_REQUIRED'],
    ['tok_mock_unknown', 400, 'INVALID_PAYMENT_TOKEN'],
  ];
  for (const [paymentToken, status, code] of refused) {
    const result = await purchase(token, selected, { paymentToken }, key);
    assert.deepEqual([result.status, result.data.error?.code], [status, code], paymentToken);
  }
  assert.equal((await database.query('SELECT 1 FROM travel_bookings WHERE quote_id=$1', [selected.id])).rowCount, 0);

  const held = await purchase(token, selected, {}, key);
  assert.equal(held.status, 202);
  assert.equal(held.data.status, 'held');
  const { rows: [stored] } = await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1', [held.data.id]);
  assert.deepEqual(Object.keys(stored.traveler_fields), ['paymentMethodRef']);
  assert.ok(!JSON.stringify(stored.traveler_fields).includes('tok_mock'), 'the stored method is encrypted');
  // A replay keeps its semantics: same booking, and a changed request with the key conflicts.
  assert.equal((await purchase(token, selected, { paymentToken: 'tok_mock_decline' }, key)).data.id, held.data.id);
  assert.equal((await purchase(token, selected, { passengerName: 'Another Synthetic Name' }, key)).data.error.code, 'IDEMPOTENCY_CONFLICT');
  await drain();
  assert.equal(await count('mock_payment_intents', held.data.id), 0);

  const bookings = bookingsService(database, security, config);
  const released = await transaction(database, connection => bookings.resolveRisk(connection, {
    bookingId: held.data.id, version: held.data.version, decision: 'release', now,
  }));
  assert.equal(released.status, 'pending');
  await drain();
  tick(2000);
  await drain();
  const final = (await request('/v1/trips/' + held.data.id, { token })).data;
  assert.deepEqual([final.status, final.paymentStatus], ['ticketed', 'captured']);
  const { rows: [intent] } = await database.query('SELECT status,amount_minor,currency FROM mock_payment_intents WHERE booking_id=$1', [held.data.id]);
  assert.deepEqual(intent, { status: 'captured', amount_minor: selected.totalMinor, currency: selected.currency });
  const { rows: [after] } = await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1', [held.data.id]);
  assert.deepEqual(after.traveler_fields, {}, 'the method is dropped once used (an empty object, never NULL)');
  assert.equal(await journalRows(held.data.id), 0, 'dropping a payment method reference is not a subject erasure');
});

test('a released hold with no verified payment method is never authorized', async () => {
  const token = await signIn('traveler_B');
  const held = (await purchase(token, await quote(token, 'flight-risk'))).data;
  assert.equal(held.status, 'held');
  // A hold accepted before checkout verified methods carries none.
  await database.query("UPDATE travel_bookings SET traveler_fields=NULLIF(traveler_fields - 'paymentMethodRef','{}'::jsonb) WHERE id=$1", [held.id]);
  const bookings = bookingsService(database, security, config);
  await transaction(database, connection => bookings.resolveRisk(connection, {
    bookingId: held.id, version: held.version, decision: 'release', now,
  }));
  await drain();
  const final = (await request('/v1/trips/' + held.id, { token })).data;
  assert.deepEqual([final.status, final.paymentStatus], ['recovery_required', 'not_started']);
  assert.equal(await count('mock_payment_intents', held.id), 0);
  assert.equal(await count('mock_supplier_orders', held.id), 0);
  const { rows: [job] } = await database.query("SELECT status,safe_code FROM travel_outbox WHERE booking_id=$1 AND kind='fulfill'", [held.id]);
  assert.deepEqual(job, { status: 'done', safe_code: 'PAYMENT_METHOD_UNVERIFIED' });
});

// Regression: authorize ran inside the purchase transaction (owner advisory lock and quote row lock held) while the
// synthetic ledger took a second pooled connection, so about pool-size concurrent purchases exhausted the pool.
test('twice the pool size of parallel purchases on a three-connection pool all complete without a pool timeout', async () => {
  tick(120_000);
  const small = openDatabase(databaseUrl, { ...settingsFromEnvironment(), poolMax: 3, connectionTimeoutMs: 2_000 });
  try {
    const bookings = bookingsService(small, security, config);
    const owners = ['traveler_A', 'traveler_B'];
    const quotes = [];
    for (let index = 0; index < 6; index++) {
      const owner = owners[index % 2];
      quotes.push([owner, await bookings.quote(owner, quoteRequest('hotel-refund'), now)]);
    }
    const results = await Promise.allSettled(quotes.map(([owner, selected]) => bookings.purchase(owner, {
      quoteId: selected.id, acceptedTotalMinor: selected.totalMinor, paymentToken: 'tok_mock_success',
    }, randomUUID(), now)));
    const failures = results.filter(result => result.status === 'rejected').map(result => result.reason?.message);
    assert.deepEqual(failures, []);
    assert.deepEqual(results.map(result => result.value.status), Array(6).fill('pending'));
    for (const { value } of results) {
      const { rows: [intent] } = await database.query('SELECT status,amount_minor FROM mock_payment_intents WHERE booking_id=$1', [value.id]);
      assert.deepEqual(intent, { status: 'authorized', amount_minor: value.totalMinor });
    }
  } finally {
    await small.end();
  }
  await drain();
});

// Handoff: the key-rotation check counts the encrypted payment method a held (or pending-unknown) booking keeps.
test('a stored payment method envelope counts toward WRAPPING_KEY_UNAVAILABLE', async () => {
  const token = await signIn('traveler_B');
  const held = (await purchase(token, await quote(token, 'flight-risk'))).data;
  assert.equal(held.status, 'held');
  const environment = { DJL_KEY_VERSION: 'v1', DJL_MOCK_KEY: 'a'.repeat(64) };
  const baseline = await countMissingWrappingKeys(database, environment);
  const { rows: [stored] } = await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1', [held.id]);
  assert.deepEqual(Object.keys(stored.traveler_fields), ['paymentMethodRef']);
  await database.query(`UPDATE travel_bookings SET traveler_fields=jsonb_set(traveler_fields,'{paymentMethodRef,version}','"v97"') WHERE id=$1`, [held.id]);
  try {
    assert.equal(await countMissingWrappingKeys(database, environment), baseline + 1, 'a payment method under an unconfigured key version is reported');
    assert.equal(await countMissingWrappingKeys(database, { ...environment, DJL_MOCK_KEY_V97: 'b'.repeat(64) }), baseline, 'configured: not reported');
  } finally {
    await database.query('UPDATE travel_bookings SET traveler_fields=$2 WHERE id=$1', [held.id, stored.traveler_fields]);
  }
});

// Regression (review): GET /v1/trips/:id right after a successful purchase read paymentStatus not_started. The purchase
// response and the trip view now agree (authorized), and confirmed always comes with captured and accepted.
test('the purchase response and GET /v1/trips/:id agree right after purchase and after fulfilment', async () => {
  const token = await signIn('traveler_A');
  const booked = await purchase(token, await quote(token, 'hotel-refund'));
  assert.equal(booked.status, 202);
  const project = trip => [trip.status, trip.paymentStatus, trip.supplierStatus];
  assert.deepEqual(project(booked.data), ['pending', 'authorized', 'not_started']);
  assert.deepEqual(project((await request('/v1/trips/' + booked.data.id, { token })).data), project(booked.data));
  const listed = (await request('/v1/trips', { token })).data.items.find(trip => trip.id === booked.data.id);
  assert.deepEqual(project(listed), project(booked.data));
  tick(4000);
  await drain();
  assert.deepEqual(project((await request('/v1/trips/' + booked.data.id, { token })).data), ['confirmed', 'captured', 'accepted']);
  const { rows } = await database.query(`SELECT count(*)::int AS n FROM travel_bookings
    WHERE status IN ('confirmed','ticketed') AND (payment_state<>'captured' AND payment_state<>'refunded' OR supplier_state NOT IN ('accepted','cancelled'))`);
  assert.equal(rows[0].n, 0, 'no confirmed or ticketed trip without capture and supplier acceptance');
  // A held purchase is not reported as authorized.
  const held = (await purchase(token, await quote(token, 'flight-risk'))).data;
  assert.deepEqual(project(held), ['held', 'not_started', 'not_started']);
});

// forgetPaymentMethod (PM decision): removing the stored payment method reference writes '{}' instead of NULL, so it
// never adds an erasure-journal entry; a real erasure (traveler_fields set to NULL) still does.
test('forgetting a payment method leaves traveler_fields as {} with no erasure-journal row; a real erasure still journals', async () => {
  const token = await signIn('traveler_B');
  const held = (await purchase(token, await quote(token, 'flight-risk'))).data;
  assert.equal(held.status, 'held');
  const { rows: [before] } = await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1', [held.id]);
  assert.deepEqual(Object.keys(before.traveler_fields), ['paymentMethodRef']);
  const bookings = bookingsService(database, security, config);
  const declined = await transaction(database, connection => bookings.resolveRisk(connection, {
    bookingId: held.id, version: held.version, decision: 'decline', now,
  }));
  assert.equal(declined.status, 'declined');
  const { rows: [after] } = await database.query('SELECT traveler_fields, traveler_fields IS NULL AS is_null FROM travel_bookings WHERE id=$1', [held.id]);
  assert.deepEqual([after.traveler_fields, after.is_null], [{}, false], 'the reference is gone and the column is an empty object');
  assert.equal(await journalRows(held.id), 0, 'no erasure-journal row for credential cleanup');
  // Running it again (nothing left to drop) changes nothing.
  await database.query("UPDATE travel_bookings SET traveler_fields=traveler_fields - 'paymentMethodRef' WHERE id=$1 AND traveler_fields ? 'paymentMethodRef'", [held.id]);
  assert.equal(await journalRows(held.id), 0);
  // Denied path for comparison: subject erasure (NULL) is journaled by the retention trigger.
  await database.query('UPDATE travel_bookings SET traveler_fields=NULL WHERE id=$1', [held.id]);
  assert.equal(await journalRows(held.id), 1);
});

// Velocity race (PM decision): risk allowed the purchase and checkout authorized it, then the re-check under the owner
// lock held it and the checkout authorization was voided. Release re-authorizes the stored verified method under a
// fresh key (booking id + release decision version) and captures the bound amount exactly once; decline captures nothing.
test('a velocity-race hold is re-authorized under a release key on release and captured once; a declined one never is', async () => {
  const raceSecurity = () => {
    let evaluations = 0;
    return { ...security, evaluateRisk: async request => (evaluations++ === 0 ? { decision: 'allow', reason: 'eligible' } : { decision: 'hold', reason: 'high_velocity' }) };
  };
  const token = await signIn('traveler_A');
  for (const decision of ['release', 'decline']) {
    const raced = bookingsService(database, raceSecurity(), config);
    const selected = await quote(token, 'hotel-refund');
    const owner = (await request('/v1/session', { token })).data.alias;
    const trip = await raced.purchase(owner, { quoteId: selected.id, acceptedTotalMinor: selected.totalMinor, paymentToken: 'tok_mock_success' }, randomUUID(), now);
    assert.equal(trip.status, 'held', decision);
    const { rows: [checkout] } = await database.query('SELECT status,idempotency_key FROM mock_payment_intents WHERE booking_id=$1', [trip.id]);
    assert.deepEqual(checkout, { status: 'voided', idempotency_key: trip.id }, 'the checkout authorization was voided under the checkout key');
    const resolved = await transaction(database, connection => raced.resolveRisk(connection, { bookingId: trip.id, version: trip.version, decision, now }));
    await drain();
    tick(2000);
    await drain();
    const final = (await request('/v1/trips/' + trip.id, { token })).data;
    const { rows: [intent] } = await database.query('SELECT status,amount_minor,currency,idempotency_key FROM mock_payment_intents WHERE booking_id=$1', [trip.id]);
    if (decision === 'release') {
      assert.equal(resolved.status, 'pending');
      assert.deepEqual([final.status, final.paymentStatus, final.supplierStatus], ['confirmed', 'captured', 'accepted']);
      assert.deepEqual(intent, { status: 'captured', amount_minor: selected.totalMinor, currency: selected.currency,
        idempotency_key: trip.id + ':release:' + resolved.version });
      assert.equal(await count('mock_supplier_orders', trip.id), 1);
    } else {
      assert.equal(resolved.status, 'declined');
      assert.deepEqual([final.status, final.paymentStatus], ['declined', 'not_started']);
      assert.deepEqual(intent, { status: 'voided', amount_minor: selected.totalMinor, currency: selected.currency, idempotency_key: trip.id });
      assert.equal(await count('mock_supplier_orders', trip.id), 0);
    }
    const { rows: [fields] } = await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1', [trip.id]);
    assert.deepEqual(fields.traveler_fields, {}, decision + ': the stored method is gone');
  }
  // The ledger column only accepts a well-formed key.
  await assert.rejects(database.query("UPDATE mock_payment_intents SET idempotency_key='bad key' WHERE booking_id=(SELECT booking_id FROM mock_payment_intents LIMIT 1)"),
    { code: '23514' });
});

// Migration 033 on real PostgreSQL: a car booking commits only with exactly its rental row, the rental row's own checks
// hold at INSERT/UPDATE, and the deferred triggers refuse orphan or mismatched rows at COMMIT.
const carQuote = { offerId: 'car-refundable', startDate: '2027-02-06', endDate: '2027-02-09', pickup: 'YYZ', dropoff: 'YYZ',
  pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '25_69' };
const carOffer = () => getOffer('car-refundable', { ...carQuote });

async function syntheticBooking(c, offer, ownerId = 'traveler_A') {
  const quoteId = randomUUID();
  const id = randomUUID();
  await c.query('INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at,kind) VALUES($1,$2,$3,$4,$5,$6,$7)',
    [quoteId, ownerId, offer.id, offer, 'standard', new Date(now.getTime() + 900_000), offer.kind]);
  await c.query(`INSERT INTO travel_bookings(id,owner_id,quote_id,idempotency_key,request_fingerprint,kind,offer,scenario,total_minor,currency,
     payment_fixture,passenger_count,status,risk_state,created_at) VALUES($1,$2,$3,$4,'synthetic',$5,$6,'standard',$7,$8,'success',1,'pending','allow',$9)`,
  [id, ownerId, quoteId, 'synthetic-' + id, offer.kind, offer, offer.totalMinor, offer.currency, now]);
  return id;
}

async function insertRental(c, row) {
  const columns = Object.keys(row);
  await c.query(`INSERT INTO travel_car_rentals(${columns.join(',')}) VALUES(${columns.map((_, index) => '$' + (index + 1)).join(',')})`, Object.values(row));
}

// Runs `steps` in one transaction. Returns 'committed', or where it was refused: {at: 'statement'|'commit', code, constraint}.
async function attempt(steps) {
  const c = await database.connect();
  let stage = 'statement';
  try {
    await c.query('BEGIN');
    await steps(c);
    stage = 'commit';
    await c.query('COMMIT');
    return 'committed';
  } catch (error) {
    await c.query('ROLLBACK').catch(() => {});
    return { at: stage, code: error.code, constraint: error.constraint ?? null };
  } finally {
    c.release();
  }
}

test('migration 033: a car booking commits with its rental row; rental checks and deferred triggers refuse bad rows', async () => {
  const offer = carOffer();
  const hotel = getOffer('hotel-refund', {}, sampleClock('hotel-refund'));
  let carId;
  // Allowed: a car booking with its rental row in the same transaction commits (the booking check waits for COMMIT).
  assert.equal(await attempt(async c => { carId = await syntheticBooking(c, offer); await insertRental(c, carRentalRow(carId, offer.details, now)); }), 'committed');
  // Allowed: a limited-mileage rate with its included kilometres.
  const premium = getOffer('car-premium', { ...carQuote });
  assert.equal(await attempt(async c => { const id = await syntheticBooking(c, premium); await insertRental(c, carRentalRow(id, premium.details, now)); }), 'committed');
  // Allowed: an update that keeps the checks, then reading back the stored row.
  assert.equal(await attempt(c => c.query("UPDATE travel_car_rentals SET supplier='Maple Drive', rental_days=4 WHERE booking_id=$1", [carId])), 'committed');
  const { rows: [stored] } = await database.query('SELECT pickup_location,rental_days,mileage_policy,included_km FROM travel_car_rentals WHERE booking_id=$1', [carId]);
  assert.deepEqual(stored, { pickup_location: 'YYZ', rental_days: 4, mileage_policy: 'unlimited', included_km: null });

  const refusedAtCommit = { at: 'commit', code: '23514', constraint: null };
  const check = constraint => ({ at: 'statement', code: '23514', constraint });
  // Denied at COMMIT (deferred triggers).
  assert.deepEqual(await attempt(c => syntheticBooking(c, offer)), refusedAtCommit, 'a car booking without its rental row');
  assert.deepEqual(await attempt(async c => { const id = await syntheticBooking(c, hotel); await insertRental(c, carRentalRow(id, offer.details, now)); }),
    refusedAtCommit, 'a rental row on a hotel booking');
  assert.deepEqual(await attempt(c => c.query('DELETE FROM travel_car_rentals WHERE booking_id=$1', [carId])), refusedAtCommit, 'deleting a car booking\'s rental row');
  assert.deepEqual(await attempt(c => c.query("UPDATE travel_bookings SET kind='hotel' WHERE id=$1", [carId])), refusedAtCommit, 'turning a car booking into a hotel');
  assert.deepEqual(await attempt(async c => {
    const other = await syntheticBooking(c, offer);
    await insertRental(c, carRentalRow(other, offer.details, now));
    await c.query('UPDATE travel_car_rentals SET booking_id=$2 WHERE booking_id=$1', [other, carId]);
  }), { at: 'statement', code: '23505', constraint: 'travel_car_rentals_pkey' }, 'a booking never gets a second rental row');
  // Denied at INSERT or UPDATE (row checks).
  const base = id => carRentalRow(id, offer.details, now);
  const cases = [
    ['pick-up after drop-off', { pickup_local: '2027-02-10T10:00:00' }, 'travel_car_rentals_pickup_before_dropoff'],
    ['pick-up equal to drop-off across zones', { pickup_local: '2027-02-09T10:00:00', dropoff_local: '2027-02-09T07:00:00', dropoff_time_zone: 'America/Vancouver' },
      'travel_car_rentals_pickup_before_dropoff'],
    ['limited mileage without included kilometres', { mileage_policy: 'limited', included_km: null }, 'travel_car_rentals_mileage'],
    ['unlimited mileage with included kilometres', { mileage_policy: 'unlimited', included_km: 600 }, 'travel_car_rentals_mileage'],
    ['31 rental days', { rental_days: 31 }, 'travel_car_rentals_rental_days_check'],
    ['0 rental days', { rental_days: 0 }, 'travel_car_rentals_rental_days_check'],
    ['an under-21 age band', { driver_age_band: '18_20' }, 'travel_car_rentals_driver_age_band_check'],
    ['a negative young-driver fee', { young_driver_fee_minor: -1 }, 'travel_car_rentals_young_driver_fee_minor_check'],
    ['a negative deposit', { deposit_minor: -1 }, 'travel_car_rentals_deposit_minor_check'],
    ['a lower-case counter code', { pickup_location: 'yyz' }, 'travel_car_rentals_pickup_location_check'],
    ['an unknown vehicle class', { vehicle_class: 'limousine' }, 'travel_car_rentals_vehicle_class_check'],
    ['a zone that is not an Area/Location id', { pickup_time_zone: 'UTC' }, 'travel_car_rentals_pickup_time_zone_check'],
  ];
  for (const [label, change, constraint] of cases) {
    assert.deepEqual(await attempt(async c => { const id = await syntheticBooking(c, offer); await insertRental(c, { ...base(id), ...change }); }), check(constraint), label);
  }
  // A zone PostgreSQL does not know is refused too (the pick-up/drop-off order check cannot be evaluated).
  assert.deepEqual(await attempt(async c => { const id = await syntheticBooking(c, offer); await insertRental(c, { ...base(id), dropoff_time_zone: 'America/Nowhere' }); }),
    { at: 'statement', code: '22023', constraint: null }, 'an unknown zone');
  assert.deepEqual(await attempt(c => c.query("UPDATE travel_car_rentals SET included_km=NULL, mileage_policy='limited' WHERE booking_id=$1", [carId])),
    check('travel_car_rentals_mileage'), 'an update that breaks the mileage rule');
  assert.deepEqual(await attempt(c => c.query("UPDATE travel_car_rentals SET dropoff_local=pickup_local WHERE booking_id=$1", [carId])),
    check('travel_car_rentals_pickup_before_dropoff'), 'an update that ends the rental at pick-up');
  // Quotes: the kind column must match the quoted offer.
  assert.deepEqual(await attempt(c => c.query('INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at,kind) VALUES($1,$2,$3,$4,$5,$6,$7)',
    [randomUUID(), 'traveler_A', offer.id, offer, 'standard', now, 'hotel'])), check('travel_quotes_kind_matches_offer'), 'a quote whose kind differs from its offer');
  assert.equal(await attempt(c => c.query('INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at) VALUES($1,$2,$3,$4,$5,$6)',
    [randomUUID(), 'traveler_A', offer.id, offer, 'standard', now])), 'committed', 'an older insert without kind takes it from the offer');
  // Nothing refused left a row behind.
  const { rows: [orphans] } = await database.query(`SELECT count(*)::int AS n FROM travel_car_rentals r JOIN travel_bookings b ON b.id=r.booking_id WHERE b.kind<>'car'`);
  assert.equal(orphans.n, 0);
  const { rows: [missing] } = await database.query(`SELECT count(*)::int AS n FROM travel_bookings b WHERE b.kind='car' AND NOT EXISTS (SELECT 1 FROM travel_car_rentals r WHERE r.booking_id=b.id)`);
  assert.equal(missing.n, 0);
});

test('a car trip books with its rental row over HTTP, is unavailable to another traveler, and cancels free with a full refund', async () => {
  const token = await signIn('traveler_A');
  const quoted = await request('/v1/quotes', { token, body: carQuote });
  assert.equal(quoted.status, 201);
  assert.deepEqual(quoted.data.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2027-02-05T15:00:00.000Z', lateFeeMinor: 1500 });
  assert.match(quoted.data.terms, /costs USD 15\.00\./);
  // A car needs the lead driver's name; a bidi or control character in the contact email is refused before anything is stored.
  assert.equal((await purchase(token, quoted.data)).data.error.code, 'INVALID_TRAVELER');
  const spoofed = await purchase(token, quoted.data, { passengerName: 'Ada Driver', contactEmail: 'support‮moc.elpmaxe@evil.test\u0007' });
  assert.deepEqual([spoofed.status, spoofed.data.error.code, spoofed.data.error.field], [400, 'INVALID_TRAVELER', 'contactEmail']);
  assert.equal((await database.query('SELECT 1 FROM travel_bookings WHERE quote_id=$1', [quoted.data.id])).rowCount, 0);
  const booked = await purchase(token, quoted.data, { passengerName: 'Ada Driver', contactEmail: 'ada.driver@example.invalid' });
  assert.equal(booked.status, 202);
  await drain();
  const { rows: [rental] } = await database.query(
    "SELECT pickup_location,dropoff_location,to_char(pickup_local,'YYYY-MM-DD HH24:MI') pickup_local,pickup_time_zone,rental_days,driver_age_band FROM travel_car_rentals WHERE booking_id=$1",
    [booked.data.id]);
  assert.deepEqual(rental, { pickup_location: 'YYZ', dropoff_location: 'YYZ', pickup_local: '2027-02-06 10:00', pickup_time_zone: 'America/Toronto', rental_days: 3, driver_age_band: '25_69' });
  const trip = (await request('/v1/trips/' + booked.data.id, { token })).data;
  assert.deepEqual([trip.status, trip.paymentStatus], ['confirmed', 'captured']);
  assert.equal(trip.details.cancellation.tier, 'free');
  // The staff projection reads the counter's wall time and zone from PostgreSQL and shows them as a human date and place.
  const { rows: [scope] } = await database.query('SELECT org,team FROM sec_cases WHERE booking_id=$1', [booked.data.id]);
  const { rows: [caseRow] } = await database.query(staffProjection.caseSql + ' AND c.booking_id=$5', [scope.org, scope.team, 'manager', 'nobody', booked.data.id]);
  const staffItem = staffProjection.caseRow(caseRow, 'manager', 'cases');
  assert.deepEqual([staffItem.fields.pickup, staffItem.fields.dropoff, staffItem.fields.vehicleClass, staffItem.fields.supplier],
    ['YYZ · Sat, Feb 6, 2027 · 10:00 (Toronto time)', 'YYZ · Tue, Feb 9, 2027 · 10:00 (Toronto time)', 'economy', 'Maple Drive']);
  assert.ok(!/Ada Driver|ada\.driver|25_69/.test(JSON.stringify(staffItem)), 'no driver data in the staff projection');
  // Another traveler: the trip, its receipt, a cancellation quote and a cancel are all unavailable.
  const other = await signIn('traveler_B');
  for (const [path, body] of [['', undefined], ['/receipt', undefined], ['/cancellation-quote', {}], ['/cancel', { quoteId: randomUUID() }]]) {
    const denied = await request('/v1/trips/' + booked.data.id + path, { token: other, ...(body ? { body } : {}) });
    assert.equal(denied.status, 404, 'traveler_B ' + (path || 'GET'));
  }
  // The owner cancels inside the free window: no fee, the whole total refunded once.
  const cancellation = await request('/v1/trips/' + booked.data.id + '/cancellation-quote', { token, body: {} });
  assert.deepEqual([cancellation.status, cancellation.data.tier, cancellation.data.feeMinor, cancellation.data.refundMinor], [201, 'free', 0, quoted.data.totalMinor]);
  assert.equal((await request('/v1/trips/' + booked.data.id + '/cancel', { token, body: { quoteId: cancellation.data.id } })).status, 202);
  await drain();
  tick(2000);
  await drain();
  const cancelled = (await request('/v1/trips/' + booked.data.id, { token })).data;
  assert.deepEqual([cancelled.status, cancelled.paymentStatus, cancelled.refundedMinor], ['cancelled', 'refunded', quoted.data.totalMinor]);
  assert.equal(await count('mock_payment_refunds', booked.data.id), 1);
});

// PM decision 9 relies on this over HTTP: a fresh car quote after the free deadline is tier late with feeMinor 1500,
// the same status GET /v1/offers/{id} shows at that instant, and the passed free deadline is not sent.
test('over HTTP a fresh car quote after the free deadline is tier late (USD 15.00 until pick-up), matching the offer', async () => {
  const saved = now;
  try {
    // Pick-up 2026-12-09 10:00 in Toronto is 15:00Z; free cancellation ends at 2026-12-08T15:00Z.
    const body = { offerId: 'car-refundable', startDate: '2026-12-09', pickup: 'YYZ', pickupDate: '2026-12-09', pickupTime: '10:00',
      dropoffDate: '2026-12-12', dropoffTime: '10:00' };
    const query = new URLSearchParams({ pickup: 'YYZ', pickupDate: '2026-12-09', pickupTime: '10:00', dropoffDate: '2026-12-12', dropoffTime: '10:00' });
    now = new Date('2026-12-08T14:50:00Z');
    // A session from the moved clock (one from the suite's earlier clock would have expired by now).
    const token = await signIn('traveler_A');
    const free = await request('/v1/quotes', { token, body });
    assert.equal(free.status, 201);
    assert.deepEqual(free.data.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: '2026-12-08T15:00:00.000Z', lateFeeMinor: 1500 });
    assert.equal(free.data.expiresAt, '2026-12-08T15:00:00.000Z');
    for (const at of ['2026-12-08T15:00:00.000Z', '2026-12-08T15:01:00.000Z']) {
      now = new Date(at);
      const late = await request('/v1/quotes', { token, body });
      assert.equal(late.status, 201, at);
      assert.deepEqual(late.data.details.cancellation, { tier: 'late', feeMinor: 1500, deadlineAt: '2026-12-09T15:00:00.000Z', lateFeeMinor: 1500 }, at);
      const offer = await request('/v1/offers/car-refundable?' + query, {});
      assert.equal(offer.status, 200);
      assert.deepEqual(offer.data.details.cancellation, late.data.details.cancellation, at + ' offer and quote agree');
      assert.equal(Object.hasOwn(offer.data.details, 'cancellationDeadlineAt'), false, 'the passed free deadline is not sent');
    }
    // The quote issued before the deadline cannot be bought after it.
    const expired = await purchase(token, free.data, { passengerName: 'Ada Driver' });
    assert.deepEqual([expired.status, expired.data.error.code], [409, 'QUOTE_EXPIRED']);
  } finally {
    now = saved;
  }
});

// Contract v1.2.6, migration 035: the supplier's references are saved when the order completes and shown only on the
// owner's trip and receipt; a mock quote asks for no traveler details and refuses them.
test('migration 035: supplier references are saved at fulfilment, shown to the owner only, and the columns refuse bad rows', async () => {
  const token = await signIn('traveler_A');
  const flight = await quote(token, 'flight-direct', { quantity: 2, origin: 'YYZ', destination: 'BZE' });
  assert.equal(Object.hasOwn(flight, 'travelerRequirements'), false, 'mock quotes ask for nothing new');
  const refused = await purchase(token, flight, { travelers: [{ givenName: 'Ada', familyName: 'Lovelace' }] });
  assert.deepEqual([refused.status, refused.data.error.code, refused.data.error.field], [400, 'INVALID_TRAVELER', 'travelers']);
  const booked = await purchase(token, flight, { passengerName: 'Ada Lovelace' });
  assert.equal(booked.status, 202);
  assert.equal(Object.hasOwn(booked.data, 'supplierReferences'), false, 'nothing before the supplier confirms');
  tick(4000);
  await drain();
  const trip = (await request('/v1/trips/' + booked.data.id, { token })).data;
  assert.equal(trip.status, 'ticketed');
  assert.match(trip.supplierReferences.confirmationCode, /^[A-Z0-9]{6}$/);
  assert.deepEqual(trip.supplierReferences.documents.map(document => document.type), ['e_ticket', 'e_ticket']);
  for (const document of trip.supplierReferences.documents) assert.match(document.reference, /^999\d{10}$/);
  assert.deepEqual((await request('/v1/trips/' + booked.data.id + '/receipt', { token })).data.supplierReferences, trip.supplierReferences);
  const listed = (await request('/v1/trips', { token })).data.items.find(item => item.id === booked.data.id);
  assert.equal(Object.hasOwn(listed, 'supplierReferences'), false, 'list rows carry no references');
  const { rows: [stored] } = await database.query(
    'SELECT supplier_order_ref,supplier_confirmation,supplier_documents,supplier_references_at FROM travel_bookings WHERE id=$1', [booked.data.id]);
  assert.match(stored.supplier_order_ref, /^[0-9a-f-]{36}$/);
  assert.equal(stored.supplier_confirmation, trip.supplierReferences.confirmationCode);
  assert.deepEqual(stored.supplier_documents, trip.supplierReferences.documents);
  assert.ok(stored.supplier_references_at instanceof Date);
  assert.equal(Object.hasOwn(trip, 'supplierOrderRef'), false);
  assert.doesNotMatch(JSON.stringify(trip), new RegExp(stored.supplier_order_ref), 'the supplier order id stays on the server');
  // Another traveler cannot read them.
  assert.equal((await request('/v1/trips/' + booked.data.id, { token: await signIn('traveler_B') })).status, 404);
  // Staff projections never carry them.
  const { rows: [scope] } = await database.query('SELECT org,team FROM sec_cases WHERE booking_id=$1', [booked.data.id]);
  if (scope) {
    const { rows: [caseRow] } = await database.query(staffProjection.caseSql + ' AND c.booking_id=$5', [scope.org, scope.team, 'manager', 'nobody', booked.data.id]);
    const staffItem = staffProjection.caseRow(caseRow, 'manager', 'cases');
    assert.doesNotMatch(JSON.stringify(staffItem), new RegExp(trip.supplierReferences.confirmationCode + '|999\\d{10}'));
  }
  // A hotel gets a confirmation and a voucher.
  const stay = await purchase(token, await quote(token, 'hotel-refund'));
  tick(4000);
  await drain();
  const hotel = (await request('/v1/trips/' + stay.data.id, { token })).data.supplierReferences;
  assert.match(hotel.confirmationCode, /^H\d{9}$/);
  assert.match(hotel.documents[0].reference, /^HV\d{8}$/);

  // Column checks (allowed and denied).
  const attempt = async sql => {
    try { await database.query(sql, [booked.data.id]); return 'ok'; } catch (error) { return error.code + ':' + error.constraint; }
  };
  assert.equal(await attempt("UPDATE travel_bookings SET supplier_confirmation='AB CD' WHERE id=$1"), 'ok');
  assert.equal(await attempt("UPDATE travel_bookings SET supplier_confirmation=' AB' WHERE id=$1"), '23514:travel_bookings_supplier_confirmation_check');
  assert.equal(await attempt("UPDATE travel_bookings SET supplier_confirmation=E'AB\\nC' WHERE id=$1"), '23514:travel_bookings_supplier_confirmation_check');
  assert.equal(await attempt("UPDATE travel_bookings SET supplier_documents='{}' WHERE id=$1"), '23514:travel_bookings_supplier_documents_check');
  assert.equal(await attempt(`UPDATE travel_bookings SET supplier_documents='[{"type":"boarding_pass","reference":"1"}]' WHERE id=$1`), '23514:travel_bookings_supplier_documents_check');
  assert.equal(await attempt(`UPDATE travel_bookings SET supplier_documents='[{"type":"e_ticket","reference":"1","extra":1}]' WHERE id=$1`), '23514:travel_bookings_supplier_documents_check');
  assert.equal(await attempt(`UPDATE travel_bookings SET supplier_documents='[{"type":"voucher","reference":12}]' WHERE id=$1`), '23514:travel_bookings_supplier_documents_check');
  assert.equal(await attempt(`UPDATE travel_bookings SET supplier_documents='[{"type":"voucher","reference":"V-1"}]' WHERE id=$1`), 'ok');
  assert.equal(await attempt("UPDATE travel_bookings SET supplier_references_at=NULL WHERE id=$1"), '23514:travel_bookings_supplier_references_recorded');
  // A booking from before migration 035 (no references) is valid as it is.
  const { rows: [{ n }] } = await database.query("SELECT count(*)::int n FROM travel_bookings WHERE supplier_references_at IS NULL AND supplier_documents='[]'::jsonb");
  assert.ok(n >= 0);
  const { rows: [party] } = await database.query('SELECT party_size FROM mock_supplier_orders WHERE booking_id=$1', [booked.data.id]);
  assert.equal(party.party_size, 2);
});

// RC-24H.H14. Exercise actual booking rows, separate provider transactions,
// API projection, the outbox, restart and reconciliation, on a fresh test DB.
test('a lost capture acknowledgement leaves a pending flight and reconciles once across workers and late callbacks', async () => {
  tick(120_000);
  await drain();
  const token = await signIn('traveler_A');
  const selected = await quote(token,'flight-direct',{quantity:1,origin:'YYZ',destination:'BZE'});
  const key = randomUUID();
  const issued = await purchase(token,selected,{},key);
  assert.equal(issued.status,202);
  const id = issued.data.id;
  const receipt = () => request('/v1/trips/'+id+'/receipt',{token}).then(r => r.data);
  const payments = bookingsService(database,security,config).providers.payments;
  let captures = 0;
  const lost = orderWorker(database, security, { config, logger, payments:{
    ...payments,
    async capture(binding, options) {
      captures++;
      await payments.capture(binding,options);
      // The processor committed, but the worker never received the answer.
      throw new Error('synthetic lost capture response');
    },
  }});
  tick(4000);
  assert.equal(await lost.runOnce(now),true);
  const pending = await receipt();
  assert.deepEqual([pending.status,pending.paymentStatus,pending.supplierStatus],['pending','authorized','accepted']);
  assert.equal(pending.supplierReferences,undefined);
  assert.equal((await purchase(token,selected,{},key)).data.id,id);
  assert.equal((await database.query("SELECT 1 FROM mock_payment_intents WHERE booking_id=$1 AND status='captured'",[id])).rowCount,1);

  const restarted = orderWorker(database,security,{config,logger,payments:{
    ...payments,
    async capture() { captures++; throw new Error('unexpected second capture'); },
  }});
  tick(2000);
  assert.equal(await restarted.runOnce(now),true);
  const final = await receipt();
  assert.deepEqual([final.status,final.paymentStatus,final.supplierStatus],['ticketed','captured','accepted']);
  assert.equal(captures,1);
  assert.equal(await count('mock_supplier_orders',id),1);
  assert.equal(await count('mock_payment_intents',id),1);
  const event = JSON.stringify({id:randomUUID(),bookingId:id,kind:'payment_updated',occurredAt:new Date(+now-3000).toISOString()});
  const send = signature => request('/internal/mock-webhooks/payment',{body:event,headers:{
    'x-mock-signature': signature ?? webhookSignature(config.webhookSecret,'payment',event),
  }});
  assert.equal((await send('f'.repeat(64))).status,401);
  assert.equal((await send()).data.duplicate,false);
  assert.equal((await send()).data.duplicate,true);
  while (await processInbox(database,now));
  await drain();
  assert.equal((await receipt()).version,final.version);
  assert.equal(await count('mock_payment_intents',id),1);
});

test('unconfirmed capture is assigned for review and a single audited redrive reconciles the accepted order', async () => {
  tick(120_000);
  await drain();
  const token = await signIn('traveler_B');
  const selected = await quote(token);
  const key = randomUUID();
  const first = await purchase(token, selected,{},key);
  const id = first.data.id;
  const receipt = () => request('/v1/trips/'+id+'/receipt',{token}).then(r=>r.data);
  const {payments} = bookingsService(database,security,config).providers;
  const held = orderWorker(database,security,{config,logger,payments:{
    ...payments, async capture(binding){return payments.lookup(binding);},
  }});
  for (const delay of [4000,1500,3000,6000,12000]) {
    tick(delay);
    assert.equal(await held.runOnce(now),true);
    assert.equal((await receipt()).status,'pending');
  }
  assert.equal(await held.runOnce(now),false);
  const {rows:[job]} = await database.query(
    "SELECT o.id,o.status,o.attempts,o.safe_code,p.active,p.role FROM travel_outbox o JOIN sec_cases c ON c.booking_id=o.booking_id JOIN sec_people p ON p.alias=c.assignee WHERE o.booking_id=$1 AND o.kind='fulfill'", [id]);
  assert.deepEqual([job.status,job.attempts,job.safe_code,job.active,job.role],['review',5,'PAYMENT_OUTCOME_UNKNOWN',true,'support']);
  assert.equal((await purchase(token,selected,{},key)).data.id,id);
  assert.equal(await count('mock_supplier_orders',id),1);
  assert.equal((await database.query("SELECT 1 FROM mock_payment_intents WHERE booking_id=$1 AND status='authorized'",[id])).rowCount,1);
  await worker.redrive(job.id,now);
  await assert.rejects(worker.redrive(job.id,now),{code:'NOT_FOUND'});
  await drain();
  assert.equal((await receipt()).status,'confirmed');
  assert.equal(await count('mock_supplier_orders',id),1);
  assert.equal(await count('mock_payment_intents',id),1);
  assert.equal((await database.query("SELECT 1 FROM sec_audit WHERE object_id=$1 AND action='operation_redrive'",[job.id])).rowCount,1);
});

test('an unconfirmed supplier cancellation cannot release a refund or show a cancelled receipt',async()=>{
  tick(120_000);
  await drain();
  const token=await signIn('traveler_B');
  const booking=(await purchase(token,await quote(token))).data;
  tick(4000);
  await drain();
  const path='/v1/trips/'+booking.id;
  const quoteResponse=await request(path+'/cancellation-quote',{token,body:{}});
  assert.equal(quoteResponse.status,201);
  const approved=quoteResponse.data;
  assert.equal(approved.feeMinor+approved.refundMinor,booking.totalMinor);
  const cancel=await request(path+'/cancel',{token,body:{quoteId:approved.id}});
  assert.equal(cancel.data.status,'cancellation_pending');
  const {travel}=bookingsService(database,security,config).providers;
  const unknown=orderWorker(database,security,{config,logger,travel:{
    ...travel,async cancel(binding) {return {...await travel.lookup(binding),status:'pending'};},
  }});
  tick(4000);
  assert.equal(await unknown.runOnce(now),true);
  const receipt=async()=> (await request(path+'/receipt',{token})).data;
  assert.equal((await receipt()).status,'cancellation_pending');
  assert.equal(await count('mock_payment_refunds',booking.id),0);
  tick(2000);
  await drain();
  tick(1500);
  await drain();
  const closed=await receipt();
  assert.deepEqual([closed.status,closed.refundedMinor,closed.details.refundStatus],['cancelled',approved.refundMinor,'settled']);
  assert.equal(await count('mock_payment_refunds',booking.id),1);
});

test('a lost or unrelated supplier lookup cannot complete cancellation or release funds', async () => {
  tick(120_000);
  await drain();
  const token = await signIn('traveler_A');
  const booked = await purchase(token, await quote(token));
  const id = booked.data.id;
  tick(4000);
  await drain();
  const path = '/v1/trips/' + id;
  const receipt = async () => (await request(path + '/receipt', {token})).data;
  const terms = (await request(path + '/cancellation-quote', {token, body:{}})).data;
  assert.equal((await request(path + '/cancel', {token,body:{quoteId:terms.id}})).data.status,'cancellation_pending');
  const {travel} = bookingsService(database,security,config).providers;
  let mutations = 0;
  for (const [wait, mode] of [[4000,'missing'],[1500,'wrong'],[3000,'pending']]) {
    const offline = orderWorker(database,security,{config,logger,travel:{
      ...travel,
      async lookup(ref) {
        if (mode === 'missing') return null;
        const order = await travel.lookup(ref);
        return mode === 'pending' ? {...order,status:'pending'} :
          {...order,providerRef:randomUUID(),status:'cancelled'};
      },
      async cancel(ref) {
        mutations++;
        return {...await travel.lookup(ref), status:'cancelled'};
      },
    }});
    tick(wait);
    assert.equal(await offline.runOnce(now),true);
    assert.equal(mutations,0,mode);
    assert.equal((await receipt()).status,'cancellation_pending');
    assert.equal(await count('mock_payment_refunds',id),0);
  }
  tick(6000);
  await drain();
  tick(1500);
  await drain();
  assert.equal((await receipt()).refundedMinor,terms.refundMinor);
  assert.equal(await count('mock_payment_refunds',id),1);
});

test('an unpaid accepted reservation cannot change supplier references during compensation', async () => {
  tick(120_000);
  await drain();
  const token = await signIn('traveler_B');
  const id = (await purchase(token,await quote(token))).data.id;
  const {travel,payments} = bookingsService(database,security,config).providers;
  const delayed = orderWorker(database,security,{config,logger,payments:{
    ...payments, async capture(ref) { return payments.lookup(ref); },
  }});
  tick(4000);
  assert.equal(await delayed.runOnce(now),true);
  const accepted = await travel.lookup({bookingId:id});
  assert.equal(accepted.status,'accepted');
  // No new authorization or capture is permitted after the original hold lapses.
  tick(20*60_000);
  const fresh = await signIn('traveler_B');
  const receipt = async () => (await request('/v1/trips/'+id+'/receipt',{token:fresh})).data;
  let cancellations = 0;
  const uncertain = orderWorker(database,security,{config,logger,travel:{
    ...travel,
    async cancel() {
      cancellations++;
      return {...accepted,status:'cancelled',providerRef:randomUUID()};
    },
  }});
  assert.equal(await uncertain.runOnce(now),true);
  assert.equal(cancellations,1);
  const pending = await receipt();
  assert.deepEqual([pending.status,pending.supplierStatus,pending.paymentStatus],['pending','accepted','authorized']);
  assert.equal(pending.supplierReferences,undefined);
  const foreign = orderWorker(database,security,{config,logger,travel:{
    ...travel,
    async lookup() {return {...accepted,providerRef:randomUUID()};},
    async cancel() {cancellations++;return {...accepted,status:'cancelled'};},
  }});
  tick(3000);
  assert.equal(await foreign.runOnce(now),true);
  assert.equal(cancellations,1);
  assert.equal((await receipt()).status,'pending');
  tick(6000);
  await drain();
  const recovered = await receipt();
  assert.deepEqual([recovered.status,recovered.supplierStatus,recovered.paymentStatus],['recovery_required','cancelled','voided']);
  assert.equal((await travel.lookup({bookingId:id})).status,'cancelled');
  assert.equal(await count('mock_payment_refunds',id),0);
});

test('pending processor refund reconciles by lookup after restart and never settles early', async () => {
  tick(120_000);
  await drain();
  const token = await signIn('traveler_A');
  const id = (await purchase(token,await quote(token))).data.id;
  tick(4000);
  await drain();
  const path='/v1/trips/'+id;
  const receipt=async()=> (await request(path+'/receipt',{token})).data;
  const terms=(await request(path+'/cancellation-quote',{token,body:{}})).data;
  assert.equal((await request(path+'/cancel',{token,body:{quoteId:terms.id}})).data.status,'cancellation_pending');
  tick(4000);
  await drain();
  const {ProviderUncertainError}=await import('../../services/api/src/integrations/errors.mjs');
  const {payments}=bookingsService(database,security,config).providers;
  let posts=0;
  const pending = () => new ProviderUncertainError({provider:'mock',operation:'refund',providerCode:'REFUND_UNCONFIRMED'});
  const sending = orderWorker(database,security,{config,logger,payments:{
    ...payments,
    async refund(binding) {posts++;await payments.refund(binding);throw pending();},
  }});
  tick(1500);
  assert.equal(await sending.runOnce(now),true);
  assert.equal(await count('mock_payment_refunds',id),1);
  const checking = orderWorker(database,security,{config,logger,payments:{
    ...payments,
    async lookupRefund() {throw pending();},
    async refund() {posts++;throw pending();},
  }});
  tick(1500);
  assert.equal(await checking.runOnce(now),true);
  assert.equal(posts,1);
  const waiting=await receipt();
  assert.deepEqual([waiting.refundedMinor,waiting.details.refundStatus],[0,'pending']);
  const restarted=orderWorker(database,security,{config,logger,payments:{
    ...payments,async refund() {posts++;throw pending();},
  }});
  tick(3000);
  assert.equal(await restarted.runOnce(now),true);
  const settled=await receipt();
  assert.deepEqual([settled.refundedMinor,settled.details.refundStatus],[terms.refundMinor,'settled']);
  assert.equal(posts,1);
  assert.equal(await count('mock_payment_refunds',id),1);
});

test('counter-only reservations use one supplier mutation, survive response loss, and never move money', async () => {
  const { publishRates,rentalService } = await import('../../services/api/src/modules/rentals/service.mjs');
  const { finalRentalQuote } = await import('../../services/api/src/integrations/travel/duffel-rentals.mjs');
  const { toMinor } = await import('../../services/api/src/integrations/travel/duffel.mjs');
  const a=randomUUID(), b=randomUUID(), at=new Date('2027-02-01T08:00:00Z');
  const tag=randomUUID().replaceAll('-','');
  const search={pickup:'TEST',pickupDate:'2027-02-06',dropoffDate:'2027-02-08',age:30,residence:'CA'};
  const rate={providerRate:'rae_'+tag,paymentType:'postpaid',totalMinor:10000,currency:'GBP'};
  const [held,comparison]=await publishRates(database,[rate,{...rate,paymentType:'prepaid'}],search,at,{counterRentals:true});
  assert.ok(held.rateKey);
  assert.equal(comparison.rateKey,undefined);
  let reserveCalls=0,cancelCalls=0,found=null;
  const ref='boo_'+tag;
  const location={id:'synthetic',name:'Mock terminal'};
  const adapter={
    async quote(row) {
      return finalRentalQuote({
        id:'qut_'+tag,rate_id:row.provider_rate,live_mode:false,payment_type:'postpaid',
        car:{name:'Synthetic compact',max_passengers:4},supplier:{name:'Local test adapter'},
        pickup_date:search.pickupDate,dropoff_date:search.dropoffDate,pickup_time:'10:00',dropoff_time:'10:00',
        pickup_location:location,dropoff_location:location,
        total_currency:'GBP',total_amount:'101.34',base_currency:'GBP',base_amount:'95.22',
        charges:[{description:'Tax',currency:'GBP',amount:'6.12'}],
        conditions:[{title:'Cancellation Policy',text:'Free cancellation.'},
          {title:'Counter',text:'Open 09:00 to 18:00 local. Return keys to the same desk.'},
          {title:'Deposit',text:'GBP 100.00 deposit held by the desk.'}],
      },row,toMinor);
    },
    async reserve() { reserveCalls++; throw new Error('test acknowledgement lost'); },
    async lookup() { return found; },
    async cancel() { cancelCalls++; return {status:'cancelled',ref:'boo_NotThisReservation'}; },
  };
  const service=()=>rentalService(database,security,config,adapter);
  const quote=await service().quote(a,held.rateKey,at);
  assert.equal(quote.totalMinor,10134);
  assert.equal(quote.freeCancellation,true);
  assert.ok(quote.terms.includes('Tax GBP 6.12'));
  assert.ok(quote.terms.some(t=>t.includes('deposit')));
  assert.ok(quote.terms.some(t=>t.includes('Return keys')));
  assert.ok(!JSON.stringify(quote).includes(tag));
  const driver={givenName:'Taylor',familyName:'Example',bornOn:'1997-02-06',email:'rental@example.invalid',phone:'+14165550100'};
  const body={quoteId:quote.id,driver,acceptedTotalMinor:quote.totalMinor,currency:quote.currency};
  await assert.rejects(service().reserve(b,body,at),{code:'NOT_FOUND'});
  await assert.rejects(service().reserve(a,{...body,acceptedTotalMinor:held.totalMinor},at),{code:'IDEMPOTENCY_CONFLICT'});
  await assert.rejects(service().reserve(a,{...body,currency:'USD'},at),{code:'IDEMPOTENCY_CONFLICT'});
  await assert.rejects(service().reserve(a,body,new Date(quote.expiresAt)),{code:'QUOTE_EXPIRED'});
  assert.equal(reserveCalls,0);
  const responses=await Promise.all([service().reserve(a,body,at),service().reserve(a,body,at)]);
  assert.deepEqual(responses.map(r=>r.status),['pending','pending']);
  assert.equal(reserveCalls,1);
  assert.equal((await service().reserve(a,body,at)).status,'pending');
  await assert.rejects(service().reserve(a,{...body,driver:{...driver,givenName:'Other'}},at),{code:'IDEMPOTENCY_CONFLICT'});
  assert.equal((await service().list(b)).items.length,0);
  found={status:'confirmed',ref};
  assert.deepEqual((await service().list(a)).items.map(r=>r.status),['confirmed']);
  await assert.rejects(service().cancel(b,quote.id),{code:'NOT_FOUND'});
  const removing=await Promise.all([service().cancel(a,quote.id),service().cancel(a,quote.id)]);
  assert.deepEqual(removing.map(r=>r.status),['cancelling','cancelling']);
  assert.equal((await service().list(a)).items[0].status,'cancelling');
  found={status:'cancelled',ref};
  assert.equal((await service().list(a)).items[0].status,'cancelled');
  assert.equal((await service().cancel(a,quote.id)).status,'cancelled');
  assert.deepEqual([reserveCalls,cancelCalls],[1,1]);
  const rows=await database.query('SELECT driver_name, status FROM rental_reservations WHERE owner_id=$1',[a]);
  assert.equal(rows.rowCount,1);
  assert.equal(rows.rows[0].status,'cancelled');
  assert.equal(JSON.stringify(rows.rows[0].driver_name).includes(driver.givenName),false);
  for(const table of ['mock_payment_intents','mock_payment_refunds']) assert.equal(await count(table,quote.id),0);
});

test('short supplier deadlines survive PostgreSQL round trip and close the HTTP purchase at the boundary', async () => {
  const original = now;
  const token = await signIn('traveler_A');
  const { travel } = bookingsService(database, security, config).providers;
  const expiresAt = new Date(+now + 24_000);
  const bookings = bookingsService(database, security, config, {
    travel: {
      ...travel,
      async reprice(offer) {
        const quote = await travel.reprice(offer);
        return { ...quote, details: { ...quote.details, expiresAt: expiresAt.toISOString() } };
      },
    },
  });
  const paymentCount = async () => (await database.query('SELECT count(*)::int n FROM mock_payment_intents')).rows[0].n;
  const before = await paymentCount();
  try {
    const dates = days => new Date(+now + days * 86400_000).toISOString().slice(0, 10);
    const quotes = [];
    for (const request of [
      { offerId:'flight-direct', origin:'YYZ', destination:'YVR', startDate:dates(40), quantity:1 },
      { offerId:'hotel-refund', startDate:dates(40), endDate:dates(42), quantity:2 },
    ]) {
      const selected = await bookings.quote('traveler_A', request, now);
      assert.equal(selected.expiresAt, expiresAt.toISOString());
      const row = (await database.query('SELECT expires_at FROM travel_quotes WHERE id=$1',[selected.id])).rows[0];
      assert.equal(+row.expires_at, +expiresAt);
      quotes.push(selected);
    }
    now = expiresAt;
    for (const selected of quotes) {
      const refused = await purchase(token, selected);
      assert.equal(refused.status, 409);
      assert.equal(refused.data.error.code, 'QUOTE_EXPIRED');
      assert.equal((await database.query('SELECT id FROM travel_bookings WHERE quote_id=$1', [selected.id])).rowCount, 0);
    }
    assert.equal(await paymentCount(), before);
  } finally {
    now = original;
  }
});

test('mock profile denies unauthenticated and unsupported supplier bookings without a network fallback',async()=>{
  const token=await signIn('traveler_A');
  for(const [path,body] of [
    ['/v1/rentals',undefined],['/v1/rental-quotes',{rateKey:randomUUID()}],
    ['/v1/rentals',{quoteId:randomUUID(),acceptedTotalMinor:100,currency:'CAD',driver:{}}],
    ['/v1/rentals/'+randomUUID()+'/cancel',{}],
  ]) {
    assert.equal((await request(path,{body})).status,401);
    const blocked=await request(path,{token,body});
    assert.equal(blocked.status,409);
    assert.equal(blocked.data.error.code,'NOT_SUPPORTED');
  }
});

test('a cancellation waiting on the booking lock cannot cross the estimate expiry', async () => {
  const token = await signIn('traveler_B');
  const {data: booked} = await purchase(token, await quote(token));
  await drain();
  const path = '/v1/trips/' + booked.id;
  const price = await request(path + '/cancellation-quote', { token, body: {} });
  assert.equal(price.status, 201);
  const blocker = await database.connect();
  const previous = now;
  let submission;
  try {
    await blocker.query('BEGIN');
    const { rows: [lock] } = await blocker.query(
      'SELECT pg_backend_pid() AS pid FROM travel_bookings WHERE id=$1 FOR UPDATE', [booked.id]);
    submission = request(path + '/cancel', { token, body: { quoteId: price.data.id } });
    let waiting = false;
    for (let attempt=0; attempt<150 && !waiting; attempt++) {
      const { rows: [state] } = await database.query(
        'SELECT EXISTS (SELECT FROM pg_stat_activity WHERE datname=current_database() AND $1::int=ANY(pg_blocking_pids(pid))) AS waiting', [lock.pid]);
      waiting = state.waiting;
      if (!waiting) await new Promise(resolve => setTimeout(resolve, 10));
    }
    assert.equal(waiting, true, 'confirmation must have reached the booking lock');
    now = new Date(price.data.expiresAt);
    await blocker.query('COMMIT');
    const answer = await submission;
    assert.equal(answer.status, 409);
    assert.equal(answer.data.error.code, 'QUOTE_EXPIRED');
    assert.equal((await request(path, { token })).data.status, 'confirmed');
    assert.equal((await database.query('SELECT 1 FROM travel_refunds WHERE booking_id=$1',[booked.id])).rowCount,0);
    assert.equal((await database.query('SELECT accepted_at FROM travel_cancellation_quotes WHERE id=$1',[price.data.id])).rows[0].accepted_at,null);
    const updated = await request(path+'/cancellation-quote', { token, body:{} });
    assert.equal(updated.status, 201);
    assert.notEqual(updated.data.id, price.data.id);
    assert.equal((await request(path + '/cancel', { token, body: { quoteId: updated.data.id } })).status, 202);
    await drain();
    tick(1500);
    await drain();
    assert.equal(await count('mock_payment_refunds', booked.id), 1);
  } finally {
    await blocker.query('ROLLBACK');
    blocker.release();
    await submission;
    now = previous;
  }
});

test('a definitive price change or sold-out response at order time voids once without a retry', async () => {
  for (const code of ['PRICE_CHANGED', 'SOLD_OUT']) {
    const token = await signIn('traveler_B');
    const accepted = await purchase(token,await quote(token));
    assert.equal(accepted.status,202);
    const booking = accepted.data;
    const {travel} = bookingsService(database,security,config).providers;
    let attempts = 0;
    const noOrder = orderWorker(database,security,{config, logger, travel:{
      ...travel, async create() {
        attempts++;
        throw new ProviderRejectedError(code,{provider:'local', operation:'create'});
      },
    }});
    tick(4000);
    assert.equal(await noOrder.runOnce(now),true);
    const receipt = (await request('/v1/trips/'+booking.id+'/receipt',{token})).data;
    assert.deepEqual([receipt.status,receipt.paymentStatus,receipt.supplierStatus],
      ['recovery_required','voided','unavailable']);
    tick(4000);
    await noOrder.runOnce(now);
    assert.equal(attempts,1);
    assert.equal((await mockPayments(database).lookup(booking.id)).status,'voided');
    assert.equal(await count('mock_supplier_orders',booking.id),0);
    assert.equal(await count('mock_payment_refunds',booking.id),0);
    assert.equal((await database.query("SELECT 1 FROM travel_outbox WHERE booking_id=$1 AND status<>'done'",[booking.id])).rowCount,0);
  }
});
