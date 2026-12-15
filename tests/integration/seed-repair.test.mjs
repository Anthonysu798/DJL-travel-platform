// infra/local/seed.mjs against a disposable djl_mock_seed_* database (run by tests/integration/run-backend-local.py).
// Re-seeding must leave the risk_hold fixture releasable to ticketed/captured: a hold without a stored verified payment
// method (seeded before checkout verified methods) is repaired, and one already released into recovery for that reason
// is replaced by a fresh hold. Synthetic data only.
import assert from 'node:assert/strict';
import { execFile } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { promisify } from 'node:util';
import { after, before, test } from 'node:test';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { getOffer } from '../../services/api/src/integrations/travel/mock.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';

const databaseUrl = process.env.DJL_SEED_TEST_DATABASE_URL;
if (!databaseUrl || !/^\/djl_mock_seed_[a-z0-9_]+$/.test(new URL(databaseUrl).pathname)) {
  throw new Error('Set DJL_SEED_TEST_DATABASE_URL to the isolated djl_mock_seed database.');
}
const root = fileURLToPath(new URL('../../', import.meta.url));
const environment = { ...process.env, DATABASE_URL: databaseUrl };
const config = mockConfig(environment);
let database;
let bookings;
let worker;

const seed = async (...flags) => (await promisify(execFile)('node', ['infra/local/seed.mjs', ...flags], { cwd: root, env: environment })).stdout;
const fixture = async () => (await database.query("SELECT booking_id FROM local_demo_fixtures WHERE name='risk_hold'")).rows[0].booking_id;
const row = async id => (await database.query('SELECT id,status,payment_state,supplier_state,version,traveler_fields FROM travel_bookings WHERE id=$1', [id])).rows[0];
const stripMethod = id => database.query("UPDATE travel_bookings SET traveler_fields=traveler_fields - 'paymentMethodRef' WHERE id=$1", [id]);
const drain = async now => { for (let index = 0; index < 10 && await worker.runOnce(now); index++); };
const release = (booking, now) => transaction(database, connection => bookings.resolveRisk(connection, {
  bookingId: booking.id, version: booking.version, decision: 'release', now }));

before(async () => {
  database = openDatabase(databaseUrl);
  await migrate(database);
  bookings = bookingsService(database, security, config);
  worker = orderWorker(database, security, { config, logger: { warn() {} } });
});
after(async () => { await database?.end(); });

test('a fresh seed records a risk_hold fixture that already has its verified payment method', async () => {
  await seed();
  const held = await row(await fixture());
  assert.equal(held.status, 'held');
  assert.ok(held.traveler_fields.paymentMethodRef, 'the hold keeps the method checkout verified');
  assert.ok(!JSON.stringify(held.traveler_fields).includes('tok_mock'), 'stored encrypted');
});

test('re-seeding repairs a hold without a stored method, and the repaired hold releases to ticketed and captured', async () => {
  const id = await fixture();
  await stripMethod(id);
  assert.equal((await row(id)).traveler_fields.paymentMethodRef, undefined);
  const output = await seed();
  assert.match(output, /Repaired the risk_hold fixture/);
  assert.equal(await fixture(), id, 'the same booking is kept');
  const repaired = await row(id);
  assert.equal(repaired.status, 'held');
  assert.ok(repaired.traveler_fields.paymentMethodRef);
  assert.ok(repaired.traveler_fields.passengerName && repaired.traveler_fields.contactEmail, 'other traveler fields stay');
  assert.ok(!JSON.stringify(repaired.traveler_fields).includes('tok_mock'));
  const { rows: history } = await database.query("SELECT event_code FROM travel_booking_history WHERE booking_id=$1 ORDER BY id", [id]);
  assert.ok(history.some(entry => entry.event_code === 'FIXTURE_PAYMENT_METHOD_VERIFIED'));
  assert.equal((await database.query('SELECT 1 FROM mock_payment_intents WHERE booking_id=$1', [id])).rowCount, 0, 'verification holds nothing');
  // A further re-seed leaves a healthy hold alone.
  assert.doesNotMatch(await seed(), /Repaired|Replaced/);

  const now = config.now();
  await release(repaired, now);
  await drain(now);
  await drain(new Date(now.getTime() + 5_000));
  const final = await row(id);
  assert.deepEqual([final.status, final.payment_state, final.supplier_state], ['ticketed', 'captured', 'accepted']);
  // Released and ticketed: re-seeding never touches it again.
  assert.doesNotMatch(await seed(), /Repaired|Replaced/);
  assert.equal(await fixture(), id);
});

test('re-seeding replaces a risk_hold fixture that was released into recovery without a verified method', async () => {
  // A hold accepted before checkout verified methods, released: the worker refuses to authorize it.
  // The seed's own browsing date: today + 35 days by the seed clock (config.now), as infra/local/seed.mjs quotes.
  const { startDate } = getOffer('flight-risk', {}, { now: config.now() }).details;
  const now = config.now();
  const quote = await bookings.quote('traveler_A', { offerId: 'flight-risk', startDate }, now);
  const stale = await bookings.purchase('traveler_A', { quoteId: quote.id, paymentToken: 'tok_mock_success', acceptedTotalMinor: quote.totalMinor },
    'seed-repair-stale-hold', now);
  await stripMethod(stale.id);
  await release(await row(stale.id), now);
  await drain(now);
  assert.equal((await row(stale.id)).status, 'recovery_required');
  await database.query("UPDATE local_demo_fixtures SET booking_id=$1 WHERE name='risk_hold'", [stale.id]);

  assert.match(await seed(), /Replaced the risk_hold fixture/);
  const replacement = await fixture();
  assert.notEqual(replacement, stale.id);
  const fresh = await row(replacement);
  assert.equal(fresh.status, 'held');
  assert.ok(fresh.traveler_fields.paymentMethodRef);
  assert.equal((await row(stale.id)).status, 'recovery_required', 'the replaced booking keeps its history and state');
  // Idempotent: the replacement is reused, not replaced again.
  assert.doesNotMatch(await seed(), /Repaired|Replaced/);
  assert.equal(await fixture(), replacement);
  // The replacement releases to ticketed and captured.
  await release(fresh, now);
  await drain(now);
  await drain(new Date(now.getTime() + 5_000));
  assert.deepEqual([(await row(replacement)).status, (await row(replacement)).payment_state], ['ticketed', 'captured']);
});

// Regression (review): a hold whose quote has expired can never be released into fulfilment (resolveRisk records
// QUOTE_EXPIRED_AFTER_REVIEW and moves it to recovery). The live fixture was seeded days before the repair, so storing a
// method alone left it unreleasable. Re-seeding must replace such a hold, and one already released into recovery that way.
test('re-seeding replaces a held fixture whose quote expired, and one released into recovery after its quote expired', async () => {
  const expire = id => database.query(
    "UPDATE travel_quotes SET expires_at=$2::timestamptz - interval '1 second' WHERE id=(SELECT quote_id FROM travel_bookings WHERE id=$1)",
    [id, config.now()]);
  const quoteExpired = async id => (await database.query(
    'SELECT q.expires_at <= $2::timestamptz AS expired FROM travel_bookings b JOIN travel_quotes q ON q.id=b.quote_id WHERE b.id=$1',
    [id, config.now()])).rows[0].expired;

  // 1. A held fixture without a method and with an expired quote (the live state): replaced, never just repaired.
  // The seed's own browsing date: today + 35 days by the seed clock (config.now), as infra/local/seed.mjs quotes.
  const { startDate } = getOffer('flight-risk', {}, { now: config.now() }).details;
  const now = config.now();
  const quote = await bookings.quote('traveler_A', { offerId: 'flight-risk', startDate }, now);
  const stale = await bookings.purchase('traveler_A', { quoteId: quote.id, paymentToken: 'tok_mock_success', acceptedTotalMinor: quote.totalMinor },
    'seed-repair-expired-hold', now);
  assert.equal(stale.status, 'held');
  await stripMethod(stale.id);
  await expire(stale.id);
  await database.query("UPDATE local_demo_fixtures SET booking_id=$1 WHERE name='risk_hold'", [stale.id]);
  // A colleague restarting the packaged demo should see the same ledger,
  // even after the 15-minute window. Only an explicit reseed renews it.
  const snapshot = async () => (await database.query(
    'SELECT id,version,status,payment_state,supplier_state FROM travel_bookings ORDER BY id')).rows;
  const prior = await snapshot();
  await seed('--preserve-fixtures');
  await seed('--preserve-fixtures');
  assert.equal((await fixture()) === stale.id, true, 'restarting must preserve the original demonstration hold');
  assert.ok(JSON.stringify(await snapshot()) === JSON.stringify(prior), 'no new booking or transition on restart');
  const output = await seed();
  assert.match(output, /Replaced the risk_hold fixture/);
  assert.doesNotMatch(output, /Repaired/);
  const replacement = await fixture();
  assert.notEqual(replacement, stale.id);
  const fresh = await row(replacement);
  assert.equal(fresh.status, 'held');
  assert.ok(fresh.traveler_fields.paymentMethodRef);
  assert.equal(await quoteExpired(replacement), false, 'the replacement can still be released');
  assert.equal((await row(stale.id)).status, 'held', 'the expired hold is left as it was (it releases into recovery)');
  assert.doesNotMatch(await seed(), /Repaired|Replaced/, 'idempotent while the replacement quote is current');

  // 2. The replacement is released after its quote expired: recovery with QUOTE_EXPIRED_AFTER_REVIEW, then replaced again.
  await expire(replacement);
  await release(fresh, config.now());
  const recovered = await row(replacement);
  assert.equal(recovered.status, 'recovery_required');
  assert.match(await seed(), /Replaced the risk_hold fixture/);
  const third = await fixture();
  assert.ok(![stale.id, replacement].includes(third));
  assert.equal((await row(third)).status, 'held');

  // 3. A hold with its method and a current quote is left alone and releases to ticketed and captured.
  assert.doesNotMatch(await seed(), /Repaired|Replaced/);
  const later = config.now();
  await release(await row(third), later);
  await drain(later);
  await drain(new Date(later.getTime() + 5_000));
  const final = await row(third);
  assert.deepEqual([final.status, final.payment_state, final.supplier_state], ['ticketed', 'captured', 'accepted']);
});
