import assert from 'node:assert/strict';
import { createHmac, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { bookingsService } from '../../../services/api/src/modules/bookings/service.mjs';
import { getOffer, offerAt } from '../../../services/api/src/integrations/travel/catalog.mjs';
import { carRentalRow } from '../../../services/api/src/modules/bookings/kind-records.mjs';
import { quoteBody } from '../../../services/api/src/validation/requests.mjs';
import { ProviderUncertainError, ProviderUnavailableError } from '../../../services/api/src/integrations/errors.mjs';
import { mockPayments as mockPaymentsLedger } from '../../../services/api/src/integrations/payments/mock.mjs';
import { mockPaymentProvider } from '../../../services/api/src/integrations/payments/mock-port.mjs';
import { orderWorker } from '../../../services/api/src/workers/orders.mjs';
import { memoryPool } from '../../contract/ports/memory-pool.mjs';

// The bookings domain runs here against an in-memory pool double (no PostgreSQL). The double answers only
// the statements the purchase path issues and fails loudly on anything else. Suppliers and payments are the
// synthetic adapters resolved through the provider registry (local mode); their ledger statements go to the
// contract harness's memory ledger, which stands apart from the booking transaction as the upstream does.

const now = new Date('2026-12-07T12:00:00Z');
const owner = 'traveler_A';
const secret = Buffer.alloc(32, 7);
const carRequest = { offerId: 'car-refundable', pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00',
  dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' };
const hotelRequest = { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08' };

// Each pooled connection keeps its own transaction snapshot and its advisory locks (released at COMMIT/ROLLBACK),
// so concurrent purchases serialize on the owner lock as they do in PostgreSQL. `active`/`peak` count checked-out
// connections; `onProvider` lets a test observe them while a provider call runs.
function memoryDatabase(ledger = memoryPool(), { max = Infinity, timeoutMs = 250 } = {}) {
  const state = { quotes: [], bookings: [], rentals: [], history: [], historyRows: [], outbox: [], events: [], statements: [] };
  const locks = new Map();
  const pool = { active: 0, peak: 0 };
  const copy = () => Object.fromEntries(['quotes', 'bookings', 'rentals', 'history', 'historyRows', 'outbox', 'events']
    .map(key => [key, state[key].map(row => (row && typeof row === 'object' ? structuredClone(row) : row))]));
  const rows = list => ({ rows: list, rowCount: list.length });
  const bookingById = id => state.bookings.find(row => row.id === id);
  async function shared(text, params) {
    if (text.startsWith('INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at,kind)')) {
      const [id, owner_id, offer_id, offer, scenario, expires_at, kind] = params;
      const quote = { id, owner_id, offer_id, offer, scenario, expires_at, kind };
      state.quotes.push(quote);
      return rows([quote]);
    }
    if (text.startsWith('SELECT id,request_fingerprint FROM travel_bookings WHERE owner_id=$1 AND idempotency_key=$2')) {
      return rows(state.bookings.filter(row => row.owner_id === params[0] && row.idempotency_key === params[1]));
    }
    if (text.startsWith('SELECT * FROM travel_quotes WHERE id=$1 AND owner_id=$2 FOR UPDATE')) {
      return rows(state.quotes.filter(row => row.id === params[0] && row.owner_id === params[1]));
    }
    if (text === 'SELECT expires_at FROM travel_quotes WHERE id=$1') return rows(state.quotes.filter(row => row.id === params[0]));
    if (text.startsWith('SELECT 1 FROM travel_bookings WHERE quote_id=$1')) return rows(state.bookings.filter(row => row.quote_id === params[0]));
    if (text.startsWith('INSERT INTO travel_bookings')) {
      const names = ['id', 'owner_id', 'quote_id', 'idempotency_key', 'request_fingerprint', 'kind', 'offer', 'scenario', 'total_minor',
        'currency', 'payment_fixture', 'traveler_fields', 'passenger_count', 'status', 'risk_state', 'created_at', 'payment_state', 'stripe_intent_ref'];
      if (state.bookings.some(row => row.owner_id === params[1] && row.idempotency_key === params[3])) {
        throw Object.assign(new Error('duplicate key value violates unique constraint'), { code: '23505' });
      }
      const booking = { supplier_state: 'not_started', payment_state: 'not_started', ...Object.fromEntries(names.map((name, index) => [name, params[index]])), version: 1 };
      state.bookings.push(booking);
      return rows([booking]);
    }
    const rental = /^INSERT INTO travel_car_rentals\(([a-z_,]+)\)/.exec(text);
    if (rental) {
      state.rentals.push(Object.fromEntries(rental[1].split(',').map((name, index) => [name, params[index]])));
      return rows([]);
    }
    if (text.startsWith('INSERT INTO travel_booking_history')) {
      state.history.push(params[2]);
      state.historyRows.push({ booking_id: params[0], event_code: params[2] });
      return rows([]);
    }
    if (text === "SELECT 1 FROM travel_booking_history WHERE booking_id=$1 AND event_code='RISK_RELEASED' LIMIT 1") {
      return rows(state.historyRows.filter(row => row.booking_id === params[0] && row.event_code === 'RISK_RELEASED').slice(0, 1).map(() => ({ '?column?': 1 })));
    }
    if (text.startsWith('INSERT INTO travel_outbox')) {
      const [id, booking_id, refund_id, kind, run_after] = params;
      if (!state.outbox.some(job => job.booking_id === booking_id && job.kind === kind && job.refund_id === refund_id)) {
        state.outbox.push({ id, booking_id, refund_id, kind, run_after, status: 'pending', attempts: 0, safe_code: null });
      }
      return rows([]);
    }
    if (text.startsWith("SELECT * FROM travel_outbox WHERE status='pending' AND run_after<=$1")) {
      const due = state.outbox.filter(job => job.status === 'pending' && job.run_after <= params[0]).sort((a, b) => a.run_after - b.run_after);
      return rows(due.slice(0, 1));
    }
    if (text.startsWith("UPDATE travel_outbox SET status='done',safe_code=$2,run_after=$3 WHERE id=$1")) {
      Object.assign(state.outbox.find(job => job.id === params[0]), { status: 'done', safe_code: params[1], run_after: params[2] });
      return rows([]);
    }
    if (text.startsWith('UPDATE travel_outbox SET attempts=$2,status=$3,run_after=$4,safe_code=$5 WHERE id=$1')) {
      Object.assign(state.outbox.find(job => job.id === params[0]), { attempts: params[1], status: params[2], run_after: params[3], safe_code: params[4] });
      return rows([]);
    }
    if (text.startsWith('INSERT INTO travel_operational_events')) { state.events.push(params[2]); return rows([]); }
    if (text.startsWith('SELECT * FROM travel_bookings WHERE id=$1 AND owner_id=$2')) {
      return rows(state.bookings.filter(row => row.id === params[0] && row.owner_id === params[1]));
    }
    if (text.startsWith('SELECT * FROM travel_bookings WHERE id=$1')) return rows(state.bookings.filter(row => row.id === params[0]));
    if (text === "UPDATE travel_bookings SET traveler_fields=traveler_fields - 'paymentMethodRef' WHERE id=$1 AND traveler_fields ? 'paymentMethodRef'") {
      // jsonb minus: the other fields stay, and an object left empty stays '{}' (never NULL, so no erasure journal entry).
      const booking = bookingById(params[0]);
      if (booking?.traveler_fields && Object.hasOwn(booking.traveler_fields, 'paymentMethodRef')) {
        const { paymentMethodRef: _method, ...rest } = booking.traveler_fields;
        booking.traveler_fields = rest;
        state.forgotten = (state.forgotten ?? 0) + 1;
      }
      return rows([]);
    }
    // Any other single traveler field dropped the same way (supplierTravelers once the supplier has the booking).
    const dropped = /^UPDATE travel_bookings SET traveler_fields=traveler_fields - '([A-Za-z]+)' WHERE id=\$1 AND traveler_fields \? '\1'$/.exec(text);
    if (dropped) {
      const booking = bookingById(params[0]);
      if (booking?.traveler_fields && Object.hasOwn(booking.traveler_fields, dropped[1])) {
        const { [dropped[1]]: _gone, ...rest } = booking.traveler_fields;
        booking.traveler_fields = rest;
        state.dropped = [...(state.dropped ?? []), dropped[1]];
      }
      return rows([]);
    }
    if (text.startsWith('UPDATE travel_bookings SET supplier_order_ref=$2,supplier_confirmation=$3,supplier_documents=$4,supplier_references_at=$5 WHERE id=$1')) {
      const booking = bookingById(params[0]);
      Object.assign(booking, { supplier_order_ref: params[1], supplier_confirmation: params[2], supplier_documents: JSON.parse(params[3]),
        supplier_references_at: params[4] });
      return rows([]);
    }
    if (text.startsWith('UPDATE travel_bookings SET status=$2,supplier_state=$3,payment_state=$4,risk_state=$5,version=version+1')) {
      const booking = bookingById(params[0]);
      if (!booking || booking.version !== params[5]) return rows([]);
      Object.assign(booking, { status: params[1], supplier_state: params[2], payment_state: params[3], risk_state: params[4], version: booking.version + 1 });
      return rows([{ ...booking }]);
    }
    if (text.startsWith('SELECT COALESCE(SUM(amount_minor),0)::integer AS amount FROM travel_refunds')) return rows([{ amount: 0 }]);
    if (text.startsWith('SELECT status FROM travel_refunds')) return rows([]);
    if (/\bmock_[a-z_]+/.test(text)) return ledger.query(text, params);
    throw new Error('Unexpected statement in the pool double: ' + text.slice(0, 80));
  }
  function connection() {
    let snapshot = null;
    const held = [];
    const release = () => { for (const unlock of held.splice(0)) unlock(); };
    return {
      async query(sql, params = []) {
        const text = sql.replace(/\s+/g, ' ').trim();
        state.statements.push(text.split(' ').slice(0, 3).join(' '));
        if (text === 'BEGIN') { snapshot = copy(); return rows([]); }
        if (text === 'COMMIT') { snapshot = null; release(); return rows([]); }
        if (text === 'ROLLBACK') { Object.assign(state, snapshot); snapshot = null; release(); return rows([]); }
        if (text.includes('pg_advisory_xact_lock')) {
          const previous = locks.get(params[0]) ?? Promise.resolve();
          let unlock;
          const mine = new Promise(resolve => { unlock = resolve; });
          locks.set(params[0], previous.then(() => mine));
          held.push(unlock);
          await previous;
          return rows([]);
        }
        return shared(text, params);
      },
      release() { pool.active--; },
    };
  }
  // Like pg.Pool: at most `max` connections; a caller waits for one and times out after `timeoutMs`.
  const waiting = [];
  async function connect() {
    if (pool.active >= max) {
      await new Promise((resolve, reject) => {
        const waiter = { resolve, timer: setTimeout(() => { waiting.splice(waiting.indexOf(waiter), 1); reject(new Error('timeout exceeded when trying to connect')); }, timeoutMs) };
        waiting.push(waiter);
      });
    }
    pool.active++;
    pool.peak = Math.max(pool.peak, pool.active);
    const handle = connection();
    const release = handle.release;
    handle.release = () => {
      release();
      const next = waiting.shift();
      if (next) { clearTimeout(next.timer); next.resolve(); }
    };
    return handle;
  }
  return {
    state, ledger, pool, connect,
    // pool.query checks a connection out for the one statement.
    async query(sql, params) {
      const handle = await connect();
      try { return await handle.query(sql, params); } finally { handle.release(); }
    },
  };
}

// `risk` is one decision, or one per evaluation in order (checkout assesses before authorizing and again when it
// records the booking). Field encryption is a sealed placeholder: the envelope never holds the plaintext; the double
// keeps it aside so the worker can read back a stored payment method.
function securityDouble({ risk = 'allow', failAudit = false } = {}) {
  const audits = [];
  const vault = new Map();
  const decisions = [risk].flat();
  let evaluations = 0;
  return {
    audits,
    vault,
    get evaluations() { return evaluations; },
    encryptField: async ({ recordId, field, value }) => {
      vault.set(recordId + '/' + field, value);
      return { sealed: field, recordId };
    },
    decryptField: async ({ recordId, field, envelope }) => (['paymentMethodRef', 'supplierTravelers'].includes(field)
      ? vault.get(recordId + '/' + field) : 'decrypted:' + envelope.sealed),
    evaluateRisk: async () => {
      const decision = decisions[Math.min(evaluations++, decisions.length - 1)];
      return { decision, reason: decision === 'allow' ? 'eligible' : 'manual_review' };
    },
    writeAudit: async (connection, entry) => {
      if (failAudit) throw new Error('audit store unavailable');
      audits.push(entry.action);
    },
    recordRiskHold: async () => {},
  };
}

const localConfig = idempotencySecret => ({ environment: 'local', idempotencyKey: idempotencySecret });

function setup(idempotencySecret = secret, { risk, failAudit, adapters } = {}) {
  const database = memoryDatabase();
  const security = securityDouble({ risk, failAudit });
  return { database, security, bookings: bookingsService(database, security, localConfig(idempotencySecret), adapters) };
}

const jobs = database => database.state.outbox.map(({ booking_id, kind }) => ({ booking_id, kind }));
const intents = database => database.ledger.statements.filter(text => text.startsWith('INSERT INTO mock_payment_intents')).length;

async function quoted(bookings, request = carRequest) {
  return bookings.quote(owner, quoteBody(request, now), now);
}

const purchase = (quote, extra = {}) => ({ quoteId: quote.id, acceptedTotalMinor: quote.totalMinor, paymentToken: 'tok_mock_success', ...extra });

test('regression: the purchase idempotency key is HMAC-keyed with the configured secret and validated as a header', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings);
  const trip = await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver' }), 'purchase-key-0001', now);
  const [stored] = database.state.bookings;
  assert.equal(stored.idempotency_key, createHmac('sha256', secret).update('key:purchase-key-0001').digest('hex'));
  assert.notEqual(stored.idempotency_key, 'purchase-key-0001');
  assert.match(stored.request_fingerprint, /^[0-9a-f]{64}$/);
  assert.equal(trip.id, stored.id);
  // The header validator is still the schema function (it was once shadowed by the secret and every purchase failed).
  for (const key of [undefined, 'short', 'has spaces in it', 'x'.repeat(129)]) {
    await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver' }), key, now),
      { code: 'INVALID_IDEMPOTENCY_KEY', status: 400, details: { field: 'idempotencyKey' } });
  }
  // A different secret yields a different stored key for the same header.
  const other = setup(Buffer.alloc(32, 9));
  const otherQuote = await quoted(other.bookings);
  await other.bookings.purchase(owner, purchase(otherQuote, { passengerName: 'Ada Driver' }), 'purchase-key-0001', now);
  assert.notEqual(other.database.state.bookings[0].idempotency_key, stored.idempotency_key);
});

test('a replay with the same key returns the same booking; a changed request with that key conflicts', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings);
  const body = purchase(quote, { passengerName: 'Ada Driver' });
  const first = await bookings.purchase(owner, body, 'replay-key-0001', now);
  const second = await bookings.purchase(owner, { ...body }, 'replay-key-0001', now);
  assert.equal(second.id, first.id);
  assert.equal(database.state.bookings.length, 1);
  assert.equal(database.state.rentals.length, 1);
  await assert.rejects(bookings.purchase(owner, { ...body, passengerName: 'Someone Else' }, 'replay-key-0001', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
  assert.equal(database.state.bookings.length, 1);
});

test('a car purchase stores the quote kind, one driver and its rental row in the same transaction', async () => {
  const { database, security, bookings } = setup();
  const quote = await quoted(bookings);
  assert.equal(database.state.quotes[0].kind, 'car');
  assert.equal(quote.totalMinor, 30171);
  const trip = await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver', contactEmail: 'ada@example.test' }), 'car-key-00001', now);
  assert.deepEqual([trip.kind, trip.status, trip.totalMinor, trip.details.passengerName], ['car', 'pending', 30171, 'decrypted:passengerName']);
  const [booking] = database.state.bookings;
  assert.equal(booking.passenger_count, 1);
  assert.deepEqual(Object.keys(booking.traveler_fields).sort(), ['contactEmail', 'passengerName']);
  const [rental] = database.state.rentals;
  assert.deepEqual(rental, carRentalRow(booking.id, booking.offer.details, now));
  assert.deepEqual([rental.pickup_location, rental.dropoff_location, rental.pickup_local, rental.pickup_time_zone, rental.rental_days],
    ['YYZ', 'YUL', '2027-02-06T10:00:00', 'America/Toronto', 3]);
  assert.deepEqual([rental.driver_age_band, rental.young_driver_fee_minor, rental.one_way_fee_minor, rental.base_minor, rental.tax_minor],
    ['21_24', 7500, 7500, 11700, 3471]);
  assert.deepEqual([rental.deposit_minor, rental.deposit_currency, rental.mileage_policy, rental.included_km], [20000, 'CAD', 'unlimited', null]);
  assert.ok(!JSON.stringify(rental).includes('Ada'), 'the rental row carries no driver name');
  assert.deepEqual(jobs(database), [{ booking_id: booking.id, kind: 'fulfill' }]);
  assert.deepEqual(database.state.history, ['PURCHASE_ACCEPTED']);
  assert.deepEqual(security.audits, ['booking_purchase']);
});

test('a car needs the lead driver name (1-80 characters); hotels keep their optional 2-90 character rule', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings);
  for (const passengerName of [undefined, '', 'x'.repeat(81)]) {
    await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName }), 'driver-key-0001', now),
      { code: 'INVALID_TRAVELER', status: 400, details: { field: 'passengerName' }, message: /lead driver/ });
  }
  assert.equal(database.state.bookings.length, 0, 'rejected purchases roll back');
  assert.equal(database.state.rentals.length, 0);
  await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName: 'Ada\u0000' }), 'driver-key-0002', now), { code: 'INVALID_TRAVELER' });
  const trip = await bookings.purchase(owner, purchase(quote, { passengerName: 'Q' }), 'driver-key-0003', now);
  assert.equal(trip.kind, 'car');

  const hotel = setup();
  const room = await quoted(hotel.bookings, hotelRequest);
  assert.equal(hotel.database.state.quotes[0].kind, 'hotel');
  await assert.rejects(hotel.bookings.purchase(owner, purchase(room, { passengerName: 'Q' }), 'hotel-key-0001', now),
    { code: 'INVALID_TRAVELER', message: 'Enter a valid passenger name.' });
  const stay = await hotel.bookings.purchase(owner, purchase(room), 'hotel-key-0002', now);
  assert.equal(stay.kind, 'hotel');
  assert.equal(hotel.database.state.rentals.length, 0, 'only cars keep a rental row');
  assert.equal(hotel.database.state.bookings[0].traveler_fields, null);
});

test('a car quote is rebuilt on the server from the request and refuses a pickup that has started', async () => {
  const { database, bookings } = setup();
  const started = { ...carRequest, pickupDate: '2026-12-07', pickupTime: '07:00', dropoffDate: '2026-12-08' };
  await assert.rejects(quoted(bookings, started), { code: 'INVALID_DATES', details: { field: 'pickupDate' } });
  await assert.rejects(quoted(bookings, { ...carRequest, dropoff: 'JFK' }), { code: 'INVALID_ROUTE' });
  await assert.rejects(quoted(bookings, { ...carRequest, pickupTime: '06:30' }), { code: 'OUTSIDE_COUNTER_HOURS' });
  await assert.rejects(quoted(bookings, { ...carRequest, driverAge: 'under_21' }), { code: 'DRIVER_AGE_UNSUPPORTED' });
  await assert.rejects(quoted(bookings, { ...carRequest, offerId: 'car-sold-out' }), { code: 'SOLD_OUT', message: 'This vehicle class is no longer available.' });
  assert.equal(database.state.quotes.length, 0);
  const repriced = await quoted(bookings, { ...carRequest, offerId: 'car-reprice' });
  assert.equal(database.state.quotes[0].offer.totalMinor, repriced.totalMinor);
  assert.equal(new Date(repriced.expiresAt) - now, 45_000);
});

// Payment decisions come from paymentsProvider.authorize. The synthetic adapter derives them from its tokens.
test('the payment provider decides decline and step-up at checkout; nothing is stored until it authorizes', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_decline' }), 'pay-key-00001', now),
    { code: 'PAYMENT_DECLINED', status: 402, message: 'Payment was declined. You can try again.' });
  await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up' }), 'pay-key-00001', now),
    { code: 'PAYMENT_STEP_UP_REQUIRED', status: 402, message: 'Complete the mock payment verification and retry.' });
  assert.deepEqual([database.state.bookings.length, database.state.outbox.length, intents(database)], [0, 0, 0]);
  // The same purchase key then succeeds once verification completes, with one authorization for the quoted total.
  const trip = await bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up_complete' }), 'pay-key-00001', now);
  assert.equal(trip.status, 'pending');
  assert.equal(intents(database), 1);
  const { rows: [intent] } = await database.ledger.query('SELECT * FROM mock_payment_intents WHERE booking_id=$1', [trip.id]);
  assert.deepEqual([intent.status, intent.amount_minor, intent.currency], ['authorized', quote.totalMinor, quote.currency]);
  assert.deepEqual(jobs(database), [{ booking_id: trip.id, kind: 'fulfill' }]);
  // A replay returns the booking without authorizing again.
  const replay = await bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up_complete' }), 'pay-key-00001', now);
  assert.equal(replay.id, trip.id);
  assert.equal(intents(database), 1);
});

// Web checkout restores a lost purchase after a reload without its verification state, so the retry carries
// tok_mock_success where the accepted request carried tok_mock_step_up_complete.
test('a replay that names another payment method returns the booking without authorizing again', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  const body = purchase(quote, { paymentToken: 'tok_mock_step_up_complete', contactEmail: 'synthetic@example.invalid' });
  const trip = await bookings.purchase(owner, body, 'pay-key-00009', now);
  for (const paymentToken of ['tok_mock_success', 'tok_mock_decline', 'pm_other_reference']) {
    const replay = await bookings.purchase(owner, { ...body, paymentToken }, 'pay-key-00009', now);
    assert.equal(replay.id, trip.id);
  }
  assert.deepEqual([database.state.bookings.length, intents(database)], [1, 1]);
  // Purchases accepted before the payment port hashed the decoded fixture ('success') in the same slot; they still replay.
  const legacy = createHmac('sha256', secret)
    .update(JSON.stringify([owner, quote.id, quote.totalMinor, 'success', undefined, 'synthetic@example.invalid'])).digest('hex');
  assert.equal(database.state.bookings[0].request_fingerprint, legacy);
  // PM decision 23: the replay lookup comes before the field refusals, so a malformed method under a key that already
  // bought conflicts (never a 400 the client would fix and resend), and a changed request still conflicts.
  await assert.rejects(bookings.purchase(owner, { ...body, paymentToken: '4111111111111111' }, 'pay-key-00009', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
  assert.deepEqual([database.state.bookings.length, intents(database)], [1, 1]);
  await assert.rejects(bookings.purchase(owner, { ...body, contactEmail: 'other@example.invalid' }, 'pay-key-00009', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
});

test('payment method references: card-like or malformed values never reach the provider; unknown tokens are refused by it', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  for (const paymentToken of [undefined, '', '4111111111111111', '4111 1111 1111 1111', 'tok mock', 'x'.repeat(300), 42]) {
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken }), 'pay-key-00002', now),
      { code: 'INVALID_PAYMENT_TOKEN', status: 400 });
  }
  assert.equal(database.ledger.statements.length, 0, 'the provider was never called');
  await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_unknown' }), 'pay-key-00002', now),
    { code: 'INVALID_PAYMENT_TOKEN', status: 400, message: 'Select a mock payment method.' });
  assert.equal(database.state.bookings.length, 0);
});

test('a risk hold or decline is never authorized at checkout, but its payment method is always verified first', async () => {
  for (const risk of ['hold', 'decline']) {
    const { database, security, bookings } = setup(secret, { risk });
    const quote = await quoted(bookings, hotelRequest);
    const trip = await bookings.purchase(owner, purchase(quote), 'risk-key-0001', now);
    assert.equal(trip.status, risk === 'hold' ? 'held' : 'declined');
    assert.ok(database.ledger.statements.includes('SELECT available FROM mock_provider_health WHERE provider=$1'), risk + ' verified the method');
    assert.equal(intents(database), 0, risk + ' authorized nothing');
    assert.deepEqual(database.state.outbox, []);
    const [booking] = database.state.bookings;
    // Only a held booking keeps the verified method (encrypted) for the worker to authorize after release.
    assert.deepEqual(Object.keys(booking.traveler_fields ?? {}), risk === 'hold' ? ['paymentMethodRef'] : []);
    if (risk === 'hold') {
      assert.deepEqual(booking.traveler_fields.paymentMethodRef, { sealed: 'paymentMethodRef', recordId: booking.id });
      assert.equal(security.vault.get(booking.id + '/paymentMethodRef'), 'tok_mock_success');
    }
    assert.ok(!JSON.stringify(trip).includes('tok_mock'), 'the trip never returns the method');
  }
});

// Regression: risk ran before authorization, so a declined, step-up or unknown method on a risk-held purchase was
// accepted (202 held) and later authorized without a method after release.
test('a risk-held or risk-declined purchase is refused at checkout when the provider refuses the method', async () => {
  for (const risk of ['hold', 'decline']) {
    const { database, security, bookings } = setup(secret, { risk });
    const quote = await quoted(bookings, hotelRequest);
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_decline' }), 'held-key-0001', now),
      { code: 'PAYMENT_DECLINED', status: 402, message: 'Payment was declined. You can try again.' });
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up' }), 'held-key-0001', now),
      { code: 'PAYMENT_STEP_UP_REQUIRED', status: 402 });
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_unknown' }), 'held-key-0001', now),
      { code: 'INVALID_PAYMENT_TOKEN', status: 400, message: 'Select a mock payment method.' });
    assert.deepEqual([database.state.bookings.length, database.state.outbox.length, intents(database), security.evaluations], [0, 0, 0, 0],
      risk + ': nothing stored and risk never assessed');
    // The same key still succeeds with a usable method.
    const trip = await bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up_complete' }), 'held-key-0001', now);
    assert.equal(trip.status, risk === 'hold' ? 'held' : 'declined');
  }
});

test('an adapter without verifyPaymentMethod cannot take a purchase (checkout fails closed)', async () => {
  const calls = [];
  const payments = { async authorize(request) { calls.push('authorize'); return { ...request, providerRef: 'pi_0', status: 'authorized' }; },
    async void() { calls.push('void'); return null; } };
  const { database, bookings } = setup(secret, { adapters: { payments } });
  const quote = await quoted(bookings, hotelRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'noverify-key1', now), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
  assert.deepEqual([calls, database.state.bookings.length], [[], 0]);
});

test('an authorization whose booking is not committed is voided', async () => {
  const { database, bookings } = setup(secret, { failAudit: true });
  const ledgerCalls = [];
  const ledgerQuery = database.ledger.query;
  database.ledger.query = async (sql, params) => {
    ledgerCalls.push([sql.replace(/\s+/g, ' ').trim().split(' ').slice(0, 3).join(' '), params?.[0]]);
    return ledgerQuery(sql, params);
  };
  const quote = await quoted(bookings, hotelRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'void-key-0001', now), /audit store unavailable/);
  assert.equal(database.state.bookings.length, 0, 'the booking rolled back');
  const authorized = ledgerCalls.find(([text]) => text === 'INSERT INTO mock_payment_intents(booking_id,provider_ref,amount_minor,currency,status,expires_at,idempotency_key)');
  const voided = ledgerCalls.filter(([text]) => text === 'UPDATE mock_payment_intents SET');
  assert.ok(authorized, 'the booking was authorized before the failure');
  assert.deepEqual(voided.map(([, bookingId]) => bookingId), [authorized[1]]);
  const { rows: [intent] } = await ledgerQuery('SELECT * FROM mock_payment_intents WHERE booking_id=$1', [authorized[1]]);
  assert.equal(intent.status, 'voided');
});

test('a payment outage at checkout fails the purchase with nothing stored', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  database.ledger.setAvailable('payments', false);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'outage-key-01', now), { code: 'MOCK_PROVIDER_OUTAGE', status: 503 });
  assert.deepEqual([database.state.bookings.length, database.state.outbox.length], [0, 0]);
  database.ledger.setAvailable('payments', true);
  assert.equal((await bookings.purchase(owner, purchase(quote), 'outage-key-01', now)).status, 'pending');
});

test('the provider registry fails closed: a configuration without the local environment gets no synthetic adapters', async () => {
  const database = memoryDatabase();
  const bookings = bookingsService(database, securityDouble(), { idempotencyKey: secret });
  await assert.rejects(bookings.quote(owner, quoteBody(hotelRequest, now), now), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
  assert.equal(database.state.quotes.length, 0);
});

test('injected adapters replace the registry and their taxonomy errors become platform errors', async () => {
  const calls = [];
  const offer = { id: 'hotel-refund', kind: 'hotel', title: 'Synthetic stay', currency: 'USD', baseMinor: 1000, taxMinor: 100,
    totalMinor: 1100, capabilities: ['book'], terms: 'Synthetic terms.', details: { startDate: '2027-02-06', endDate: '2027-02-08', guests: 2 } };
  const travel = {
    async getOffer(offerRef, criteria) { calls.push(['getOffer', offerRef, criteria.startDate]); return offer; },
    async reprice(value) { calls.push(['reprice', value.id]); return value; },
  };
  const payments = {
    async verifyPaymentMethod(request, context) {
      calls.push(['verify', request.amountMinor, request.currency, request.paymentMethodRef, context.now === now]);
      return { status: 'usable' };
    },
    async authorize(request, context) {
      calls.push(['authorize', request.amountMinor, request.currency, request.paymentMethodRef, context.now === now]);
      if (request.paymentMethodRef === 'pm_declined') {
        const { ProviderRejectedError } = await import('../../../services/api/src/integrations/errors.mjs');
        throw new ProviderRejectedError('PAYMENT_DECLINED', { provider: 'fake', operation: 'authorize' });
      }
      return { bookingId: request.bookingId, providerRef: 'pi_1', amountMinor: request.amountMinor, currency: request.currency, status: 'authorized' };
    },
    async void() { calls.push(['void']); return null; },
  };
  const { bookings } = setup(secret, { adapters: { travel, payments } });
  const quote = await bookings.quote(owner, quoteBody(hotelRequest, now), now);
  assert.equal(quote.totalMinor, 1100);
  await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken: 'pm_declined' }), 'fake-key-0001', now),
    { code: 'PAYMENT_DECLINED', status: 402, message: 'Payment was declined. You can try again.' });
  const trip = await bookings.purchase(owner, purchase(quote, { paymentToken: 'pm_card_visa' }), 'fake-key-0001', now);
  assert.equal(trip.status, 'pending');
  assert.deepEqual(calls.filter(([name]) => name !== 'void'), [
    ['getOffer', 'hotel-refund', '2027-02-06'], ['reprice', 'hotel-refund'],
    ['verify', 1100, 'USD', 'pm_declined', true], ['authorize', 1100, 'USD', 'pm_declined', true],
    ['verify', 1100, 'USD', 'pm_card_visa', true], ['authorize', 1100, 'USD', 'pm_card_visa', true],
  ]);
});

test('an authorization that does not match the quoted total is released and refused', async () => {
  const payments = {
    voided: [],
    async verifyPaymentMethod() { return { status: 'usable' }; },
    async authorize(request) { return { ...request, providerRef: 'pi_2', amountMinor: request.amountMinor - 1, status: 'authorized' }; },
    async void({ bookingId }) { this.voided.push(bookingId); return null; },
  };
  const { database, bookings } = setup(secret, { adapters: { payments } });
  const quote = await quoted(bookings, hotelRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'mismatch-key1', now), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
  assert.equal(payments.voided.length, 1);
  assert.equal(database.state.bookings.length, 0);
});

// --- Released holds, the order worker and the purchase steps around the provider calls ---

// The synthetic payment adapter over the memory ledger, recording every port call (and the pool usage at that moment).
function recordingPayments(database, overrides = {}, ledger = database.ledger) {
  const real = mockPaymentProvider({ db: ledger });
  const calls = [];
  const wrap = name => async (request, context) => {
    calls.push({ name, request, active: database.pool.active });
    return (overrides[name] ?? real[name])(request, context, real);
  };
  const payments = { ...real };
  for (const name of ['verifyPaymentMethod', 'authorize', 'capture', 'void', 'lookup']) payments[name] = wrap(name);
  return { payments, calls, real };
}

function workerFor(database, security, payments) {
  return orderWorker(database, security, { config: localConfig(secret), payments, logger: { warn() {} } });
}

async function release(database, bookings, booking, at = now) {
  const connection = await database.connect();
  try {
    await connection.query('BEGIN');
    const changed = await bookings.resolveRisk(connection, { bookingId: booking.id, version: booking.version, decision: 'release', now: at });
    await connection.query('COMMIT');
    return changed;
  } finally {
    connection.release();
  }
}

const intentRow = async (database, bookingId) => (await database.ledger.query('SELECT * FROM mock_payment_intents WHERE booking_id=$1', [bookingId])).rows[0];

test('a held purchase with a usable method, released, is authorized with that method by the worker and ends captured', async () => {
  const database = memoryDatabase();
  const security = securityDouble({ risk: 'hold' });
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, security, localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  const held = await bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up_complete' }), 'release-key-01', now);
  assert.equal(held.status, 'held');
  assert.deepEqual(calls.map(call => call.name), ['verifyPaymentMethod']);
  const later = new Date(now.getTime() + 60_000);
  const released = await release(database, bookings, database.state.bookings[0], later);
  assert.equal(released.status, 'pending');
  const worker = workerFor(database, security, payments);
  assert.equal(await worker.runOnce(later), true);
  const [booking] = database.state.bookings;
  assert.deepEqual([booking.status, booking.payment_state, booking.supplier_state], ['confirmed', 'captured', 'accepted']);
  const authorize = calls.find(call => call.name === 'authorize');
  // A released hold is authorized under the key for its release decision (booking id + the version the release wrote).
  assert.deepEqual(authorize.request, { bookingId: booking.id, amountMinor: quote.totalMinor, currency: quote.currency, paymentMethodRef: 'tok_mock_step_up_complete',
    idempotencyKey: booking.id + ':release:' + released.version });
  const intent = await intentRow(database, booking.id);
  assert.deepEqual([intent.status, intent.amount_minor, intent.currency], ['captured', quote.totalMinor, quote.currency]);
  assert.deepEqual(booking.traveler_fields, {}, 'the stored method is dropped once authorized (an empty object, never NULL)');
  assert.deepEqual(database.state.outbox.map(job => [job.kind, job.status]), [['fulfill', 'done']]);
});

test('a released hold without a verified method is never authorized and moves to recovery', async () => {
  const database = memoryDatabase();
  const security = securityDouble({ risk: 'hold' });
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, security, localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Guest' }), 'legacy-key-001', now);
  // A hold recorded before checkout verified methods (or whose method was erased) carries no verified method.
  const [stored] = database.state.bookings;
  delete stored.traveler_fields.paymentMethodRef;
  await release(database, bookings, stored);
  assert.equal(await workerFor(database, security, payments).runOnce(now), true);
  const [booking] = database.state.bookings;
  assert.deepEqual([booking.status, booking.payment_state], ['recovery_required', 'not_started']);
  assert.ok(!calls.some(call => call.name === 'authorize'), 'no authorization without a verified method');
  assert.equal(intents(database), 0);
  assert.deepEqual(database.state.outbox.map(job => [job.status, job.safe_code]), [['done', 'PAYMENT_METHOD_UNVERIFIED']]);
  assert.ok(database.state.history.includes('PAYMENT_METHOD_UNVERIFIED'));
  assert.deepEqual(Object.keys(booking.traveler_fields), ['passengerName'], 'other traveler fields stay');
});

test('declining a hold, or releasing it after its quote expired, drops the stored method', async () => {
  for (const [decision, at] of [['decline', now], ['release', new Date(now.getTime() + 16 * 60_000)]]) {
    const database = memoryDatabase();
    const security = securityDouble({ risk: 'hold' });
    const bookings = bookingsService(database, security, localConfig(secret));
    const quote = await quoted(bookings, hotelRequest);
    await bookings.purchase(owner, purchase(quote), 'forget-key-01', now);
    const connection = await database.connect();
    const changed = await bookings.resolveRisk(connection, { bookingId: database.state.bookings[0].id, version: 1, decision, now: at });
    connection.release();
    assert.equal(changed.status, decision === 'decline' ? 'declined' : 'recovery_required');
    assert.deepEqual(database.state.bookings[0].traveler_fields, {}, decision);
    assert.deepEqual(database.state.outbox, []);
  }
});

test('risk that tightens between authorization and recording holds the booking and voids the authorization', async () => {
  const database = memoryDatabase();
  const security = securityDouble({ risk: ['allow', 'hold'] });
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, security, localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  const trip = await bookings.purchase(owner, purchase(quote), 'tighten-key-1', now);
  assert.equal(trip.status, 'held');
  assert.deepEqual(calls.map(call => call.name), ['verifyPaymentMethod', 'authorize', 'void']);
  assert.equal((await intentRow(database, trip.id)).status, 'voided');
  assert.deepEqual(Object.keys(database.state.bookings[0].traveler_fields), ['paymentMethodRef']);
  assert.deepEqual(database.state.outbox, []);
});

test('an unknown authorization outcome is recorded as a pending operation that the worker reconciles by booking id', async () => {
  for (const landed of [true, false]) {
    const database = memoryDatabase();
    const security = securityDouble();
    const { payments, calls } = recordingPayments(database, {
      async authorize(request, context, real) {
        if (landed) await real.authorize(request, context);
        throw new ProviderUncertainError({ provider: 'mock', operation: 'authorize' });
      },
    });
    const bookings = bookingsService(database, security, localConfig(secret), { payments });
    const quote = await quoted(bookings, hotelRequest);
    const trip = await bookings.purchase(owner, purchase(quote), 'unknown-key-01', now);
    assert.deepEqual([trip.status, trip.paymentStatus], ['pending', 'not_started'], 'accepted as pending, never as paid');
    assert.ok(!calls.some(call => call.name === 'void'), 'an unknown outcome is not released');
    assert.deepEqual(database.state.history, ['PURCHASE_ACCEPTED', 'PAYMENT_OUTCOME_UNKNOWN']);
    assert.deepEqual(jobs(database), [{ booking_id: trip.id, kind: 'fulfill' }]);
    assert.deepEqual(Object.keys(database.state.bookings[0].traveler_fields), ['paymentMethodRef']);
    // The worker looks the payment up first; only when nothing landed does it authorize the verified method.
    const workerPayments = recordingPayments(database);
    const worker = workerFor(database, security, workerPayments.payments);
    assert.equal(await worker.runOnce(now), true);
    const [booking] = database.state.bookings;
    assert.deepEqual([booking.status, booking.payment_state], ['confirmed', 'captured'], 'landed=' + landed);
    assert.equal(intents(database), 1);
    assert.deepEqual(booking.traveler_fields, {});
    // An unknown checkout outcome is reconciled under the checkout key (the booking id), never a release key.
    const authorizeCalls = workerPayments.calls.filter(call => call.name === 'authorize');
    assert.equal(authorizeCalls.length, landed ? 0 : 1, 'landed=' + landed);
    assert.ok(authorizeCalls.every(call => call.request.idempotencyKey === undefined), 'landed=' + landed);
  }
});

// Regression (review): the worker reconciled an unknown checkout outcome by booking id and captured whatever intent it
// found. An intent whose amount or currency differs from the booking is never issued or captured.
test('the worker never issues or captures a reconciled intent that is not bound to the booking amount and currency', async () => {
  for (const [label, amountDelta, currency] of [['amount', -1, 'USD'], ['currency', 0, 'EUR']]) {
    const database = memoryDatabase();
    const security = securityDouble();
    const { payments } = recordingPayments(database, {
      async authorize() { throw new ProviderUncertainError({ provider: 'mock', operation: 'authorize' }); },
    });
    const bookings = bookingsService(database, security, localConfig(secret), { payments });
    const quote = await quoted(bookings, hotelRequest);
    const trip = await bookings.purchase(owner, purchase(quote), 'binding-key-01', now);
    assert.equal(quote.currency, 'USD');
    // What landed upstream for this booking id is not what the booking was quoted at.
    await mockPaymentsLedger(database.ledger).authorize(
      { id: trip.id, total_minor: quote.totalMinor + amountDelta, currency }, new Date(now.getTime() - 20 * 60_000 + 600_000));
    const worker = recordingPayments(database);
    assert.equal(await workerFor(database, security, worker.payments).runOnce(now), true);
    const [booking] = database.state.bookings;
    assert.deepEqual([booking.status, booking.payment_state, booking.supplier_state], ['pending', 'not_started', 'not_started'], label);
    assert.ok(!worker.calls.some(call => ['authorize', 'capture'].includes(call.name)), label + ': nothing authorized or captured');
    assert.equal((await intentRow(database, trip.id)).status, 'authorized', label);
    assert.deepEqual(database.state.outbox.map(job => [job.status, job.attempts, job.safe_code]), [['pending', 1, 'PAYMENT_BINDING_CHANGED']], label);
  }
});

test('a retryable authorization failure stores nothing, releases what may exist and the same key can retry', async () => {
  const database = memoryDatabase();
  let fail = true;
  const { payments, calls } = recordingPayments(database, {
    async authorize(request, context, real) {
      if (fail) throw new ProviderUnavailableError({ provider: 'mock', operation: 'authorize' });
      return real.authorize(request, context);
    },
  });
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'retry-key-0001', now), { code: 'PROVIDER_UNAVAILABLE', status: 503 });
  assert.deepEqual([database.state.bookings.length, calls.map(call => call.name)], [0, ['verifyPaymentMethod', 'authorize', 'void']]);
  fail = false;
  assert.equal((await bookings.purchase(owner, purchase(quote), 'retry-key-0001', now)).status, 'pending');
});

test('no database connection is checked out while the payment provider is called', async () => {
  const database = memoryDatabase();
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  assert.equal((await bookings.purchase(owner, purchase(quote), 'pool-key-0001', now)).status, 'pending');
  assert.deepEqual(calls.map(call => [call.name, call.active]), [['verifyPaymentMethod', 0], ['authorize', 0]]);
  assert.equal(database.pool.active, 0);
});

// Regression: authorize ran inside the purchase transaction while the ledger took a second pooled connection, so
// pool-size concurrent purchases exhausted the pool. Here the synthetic ledger draws from the same 2-connection pool.
test('twice the pool size of parallel purchases on a small pool all complete without a pool timeout', async () => {
  const database = memoryDatabase(memoryPool(), { max: 2, timeoutMs: 200 });
  const { payments } = recordingPayments(database, {}, { query: (sql, params) => database.query(sql, params) });
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quotes = [];
  for (let index = 0; index < 4; index++) quotes.push(await quoted(bookings, hotelRequest));
  const trips = await Promise.all(quotes.map((quote, index) => bookings.purchase(owner, purchase(quote), 'pool-key-01' + index, now)
    .catch(error => error)));
  assert.deepEqual(trips.map(trip => trip.status ?? trip.message), ['pending', 'pending', 'pending', 'pending']);
  assert.ok(database.pool.peak <= 2);
  assert.equal(intents(database), 4);
});

test('concurrent duplicates with one key commit one booking; an extra authorization is voided', async () => {
  const database = memoryDatabase();
  const { payments } = recordingPayments(database);
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  const body = purchase(quote, { contactEmail: 'synthetic@example.invalid' });
  const results = await Promise.all([1, 2, 3].map(() => bookings.purchase(owner, { ...body }, 'dup-key-00001', now)));
  assert.equal(new Set(results.map(trip => trip.id)).size, 1);
  assert.equal(database.state.bookings.length, 1);
  const rows = database.ledger.statements.filter(text => text.startsWith('INSERT INTO mock_payment_intents'));
  assert.ok(rows.length >= 1);
  const [booking] = database.state.bookings;
  assert.equal((await intentRow(database, booking.id)).status, 'authorized');
  // Every other authorization this race created is voided; none stays open.
  const voids = database.ledger.statements.filter(text => text.startsWith("UPDATE mock_payment_intents SET status='voided'")).length;
  assert.equal(voids, rows.length - 1);
  // A changed request with the key still conflicts; another key for the same quote is QUOTE_USED.
  await assert.rejects(bookings.purchase(owner, { ...body, contactEmail: 'other@example.invalid' }, 'dup-key-00001', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
  await assert.rejects(bookings.purchase(owner, body, 'dup-key-00002', now), { code: 'QUOTE_USED', status: 409 });
  assert.equal(database.state.bookings.length, 1);
});

test('a car whose pickup starts between quote and purchase cannot be bought', async () => {
  const { database, bookings } = setup();
  const quotedAt = new Date('2026-12-07T11:50:00Z');
  // 07:00 in Toronto is 12:00Z, inside counter hours and ten minutes after the quote.
  const soon = { ...carRequest, pickupDate: '2026-12-07', pickupTime: '07:00', dropoffDate: '2026-12-08', dropoffTime: '07:00' };
  const quote = await bookings.quote(owner, quoteBody(soon, quotedAt), quotedAt);
  const afterPickup = new Date('2026-12-07T12:01:00Z');
  // The quote shows the late tier, which ends at pick-up, so the quote ends there too (quoteExpiry).
  assert.equal(quote.expiresAt, '2026-12-07T12:00:00.000Z', 'a quote never outlives the tier it shows');
  await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver' }), 'pickup-key-001', afterPickup),
    { code: 'QUOTE_EXPIRED', status: 409 });
  // A quote stored with a longer expiry (before quotes were bounded by their tier) is still refused by the pick-up check.
  const stored = database.state.quotes.find(row => row.id === quote.id);
  stored.expires_at = new Date(quotedAt.getTime() + 15 * 60_000);
  await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver' }), 'pickup-key-003', afterPickup),
    { code: 'INVALID_DATES', status: 400, details: { field: 'pickupDate' } });
  assert.deepEqual([database.state.bookings.length, database.state.rentals.length, database.ledger.statements.length], [0, 0, 0]);
  // Before pickup the same quote is bought.
  const trip = await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver' }), 'pickup-key-002', new Date('2026-12-07T11:55:00Z'));
  assert.equal(trip.status, 'pending');
});

// Regression (review): right after a purchase the trip read paymentStatus 'not_started' although checkout had already
// authorized the bound amount. The purchase response and GET /v1/trips/:id read the same row, so both now say
// 'authorized'; 'confirmed' or 'ticketed' is only ever written together with captured/accepted by the worker.
test('the purchase response and the trip view agree on the checkout authorization, then on the fulfilled states', async () => {
  const database = memoryDatabase();
  const security = securityDouble();
  const { payments } = recordingPayments(database);
  const bookings = bookingsService(database, security, localConfig(secret), { payments });
  const quote = await quoted(bookings, hotelRequest);
  const trip = await bookings.purchase(owner, purchase(quote), 'projection-key1', now);
  const project = value => [value.status, value.paymentStatus, value.supplierStatus];
  assert.deepEqual(project(trip), ['pending', 'authorized', 'not_started']);
  assert.deepEqual(project(await bookings.trip(owner, trip.id)), project(trip), 'GET right after purchase matches the response');
  assert.equal((await intentRow(database, trip.id)).status, 'authorized');
  assert.equal(await workerFor(database, security, payments).runOnce(now), true);
  assert.deepEqual(project(await bookings.trip(owner, trip.id)), ['confirmed', 'captured', 'accepted']);

  // Denied paths: a held purchase was never authorized, and an unknown outcome is not reported as authorized.
  const heldDatabase = memoryDatabase();
  const heldBookings = bookingsService(heldDatabase, securityDouble({ risk: 'hold' }), localConfig(secret));
  const held = await heldBookings.purchase(owner, purchase(await quoted(heldBookings, hotelRequest)), 'projection-key2', now);
  assert.deepEqual(project(held), ['held', 'not_started', 'not_started']);
  const lostDatabase = memoryDatabase();
  const lost = recordingPayments(lostDatabase, {
    async authorize() { throw new ProviderUncertainError({ provider: 'mock', operation: 'authorize' }); },
  });
  const lostBookings = bookingsService(lostDatabase, securityDouble(), localConfig(secret), { payments: lost.payments });
  const unknown = await lostBookings.purchase(owner, purchase(await quoted(lostBookings, hotelRequest)), 'projection-key3', now);
  assert.deepEqual(project(unknown), ['pending', 'not_started', 'not_started']);
});

// Handoff: a pending-unknown booking whose fulfilment exhausts its retries goes to review; the payment method kept for
// the worker is dropped then (not only on compensation), and nothing is authorized or captured.
test('a fulfilment that goes to review drops the stored payment method; earlier retries keep it', async () => {
  const database = memoryDatabase();
  const security = securityDouble();
  const { payments } = recordingPayments(database, {
    async authorize() { throw new ProviderUncertainError({ provider: 'mock', operation: 'authorize' }); },
  });
  const bookings = bookingsService(database, security, localConfig(secret), { payments, });
  const quote = await quoted(bookings, hotelRequest);
  const trip = await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Guest' }), 'review-key-0001', now);
  assert.deepEqual(Object.keys(database.state.bookings[0].traveler_fields).sort(), ['passengerName', 'paymentMethodRef']);
  // The payment provider stays unavailable for every lookup, so each attempt fails before any authorization.
  const outage = recordingPayments(database, {
    async lookup() { throw new ProviderUnavailableError({ provider: 'mock', operation: 'lookup' }); },
  });
  const worker = workerFor(database, security, outage.payments);
  let at = now;
  for (let attempt = 1; attempt <= 5; attempt++) {
    assert.equal(await worker.runOnce(at), true);
    const [job] = database.state.outbox;
    assert.equal(job.attempts, attempt);
    if (attempt < 5) {
      assert.equal(job.status, 'pending');
      assert.ok(database.state.bookings[0].traveler_fields.paymentMethodRef, 'kept while the worker may still authorize');
      at = job.run_after;
    }
  }
  const [job] = database.state.outbox;
  assert.deepEqual([job.status, job.safe_code], ['review', 'PROVIDER_UNAVAILABLE']);
  const [booking] = database.state.bookings;
  assert.deepEqual(Object.keys(booking.traveler_fields), ['passengerName'], 'only the payment method is dropped');
  assert.ok(!outage.calls.some(call => ['authorize', 'capture'].includes(call.name)));
  assert.deepEqual(database.state.events, ['WORKER_RETRY_EXHAUSTED']);
  assert.ok(security.audits.includes('operation_review'));
  assert.equal(trip.id, booking.id);
});

test('the order worker refuses to start without the caller\'s config (no environment fallback)', () => {
  const database = memoryDatabase();
  assert.throws(() => orderWorker(database, securityDouble()), { name: 'TypeError', message: /config/ });
  assert.throws(() => orderWorker(database, securityDouble(), { logger: { warn() {} } }), TypeError);
  assert.equal(typeof orderWorker(database, securityDouble(), { config: localConfig(secret) }).runOnce, 'function');
});

test('a passenger or lead-driver name with a separator or lone surrogate is refused before any provider call', async () => {
  for (const [request, passengerName] of [[hotelRequest, 'Synthetic Guest'], [carRequest, 'Synthetic \uD800Driver'], [carRequest, 'Synthetic Driver']]) {
    const database = memoryDatabase();
    const { payments, calls } = recordingPayments(database);
    const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
    const quote = await quoted(bookings, request);
    await assert.rejects(bookings.purchase(owner, purchase(quote, { passengerName }), 'names-key-0001', now),
      { code: 'INVALID_TRAVELER', status: 400, details: { field: 'passengerName' } });
    assert.deepEqual([calls.length, database.state.bookings.length], [0, 0]);
  }
  const database = memoryDatabase();
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments: recordingPayments(database).payments });
  const ok = await bookings.purchase(owner, purchase(await quoted(bookings, carRequest), { passengerName: 'Zoë Ångström' }), 'names-key-0002', now);
  assert.equal(ok.status, 'pending');
});

// PM decision (velocity race): risk allowed the purchase and checkout authorized it, then the re-check under the owner
// lock held it, so the checkout authorization was voided. Releasing that hold must still be payable: the worker
// re-authorizes the stored verified method under a fresh key derived from the booking id and the release decision
// version, then captures exactly the bound amount, once.
async function velocityRaceHold(paymentOverrides) {
  const database = memoryDatabase();
  const security = securityDouble({ risk: ['allow', 'hold'] });
  const checkout = recordingPayments(database);
  const bookings = bookingsService(database, security, localConfig(secret), { payments: checkout.payments });
  const quote = await quoted(bookings, hotelRequest);
  const trip = await bookings.purchase(owner, purchase(quote), 'velocity-key-1', now);
  assert.equal(trip.status, 'held');
  assert.deepEqual(checkout.calls.map(call => call.name), ['verifyPaymentMethod', 'authorize', 'void']);
  assert.equal((await intentRow(database, trip.id)).status, 'voided');
  const worker = recordingPayments(database, paymentOverrides);
  return { database, security, bookings, quote, trip, worker };
}

const captures = calls => calls.filter(call => call.name === 'capture').length;

test('a velocity-race hold, released, is re-authorized under a fresh release key and captured exactly once for the bound amount', async () => {
  const { database, security, bookings, quote, trip, worker } = await velocityRaceHold();
  const later = new Date(now.getTime() + 60_000);
  const released = await release(database, bookings, database.state.bookings[0], later);
  assert.deepEqual([released.status, released.risk_state], ['pending', 'allow']);
  const run = workerFor(database, security, worker.payments);
  assert.equal(await run.runOnce(later), true);
  const [booking] = database.state.bookings;
  assert.deepEqual([booking.status, booking.payment_state, booking.supplier_state], ['confirmed', 'captured', 'accepted']);
  const authorize = worker.calls.filter(call => call.name === 'authorize');
  assert.equal(authorize.length, 1);
  assert.deepEqual(authorize[0].request, { bookingId: trip.id, amountMinor: quote.totalMinor, currency: quote.currency,
    paymentMethodRef: 'tok_mock_success', idempotencyKey: trip.id + ':release:' + released.version });
  assert.equal(captures(worker.calls), 1, 'captured exactly once');
  const intent = await intentRow(database, trip.id);
  assert.deepEqual([intent.status, intent.amount_minor, intent.currency, intent.idempotency_key],
    ['captured', quote.totalMinor, quote.currency, trip.id + ':release:' + released.version], 'never more than the bound amount');
  assert.deepEqual(booking.traveler_fields, {}, 'the stored method is used once, then dropped');
  assert.equal(intents(database), 2, 'one checkout authorization (voided) and one release authorization');
  // Nothing is left to run, and a later pass captures nothing more.
  assert.equal(await run.runOnce(new Date(later.getTime() + 60_000)), false);
  assert.equal(captures(worker.calls), 1);
  assert.deepEqual(database.state.outbox.map(job => [job.kind, job.status]), [['fulfill', 'done']]);
});

test('a velocity-race hold that is declined is never re-authorized or captured', async () => {
  const { database, security, bookings, trip, worker } = await velocityRaceHold();
  const connection = await database.connect();
  const declined = await bookings.resolveRisk(connection, { bookingId: trip.id, version: database.state.bookings[0].version, decision: 'decline', now });
  connection.release();
  assert.deepEqual([declined.status, declined.risk_state, declined.payment_state], ['declined', 'decline', 'not_started']);
  assert.deepEqual(database.state.bookings[0].traveler_fields, {}, 'the stored method is dropped on decline');
  assert.deepEqual(database.state.outbox, [], 'no fulfilment is queued');
  assert.equal(await workerFor(database, security, worker.payments).runOnce(now), false);
  assert.deepEqual(worker.calls, [], 'no authorization or capture after the decline');
  assert.equal((await intentRow(database, trip.id)).status, 'voided');
  assert.equal(intents(database), 1);
});

test('a velocity-race release retries under the same release key, and a voided re-authorization compensates without capture', async () => {
  // A provider outage on the re-authorization is retried; the retry uses the same key (the release version is stable).
  let outage = true;
  const flaky = await velocityRaceHold({
    async authorize(request, context, real) {
      if (outage) { outage = false; throw new ProviderUnavailableError({ provider: 'mock', operation: 'authorize' }); }
      return real.authorize(request, context);
    },
  });
  const later = new Date(now.getTime() + 60_000);
  const released = await release(flaky.database, flaky.bookings, flaky.database.state.bookings[0], later);
  const run = workerFor(flaky.database, flaky.security, flaky.worker.payments);
  assert.equal(await run.runOnce(later), true);
  assert.deepEqual(flaky.database.state.outbox.map(job => [job.status, job.attempts, job.safe_code]), [['pending', 1, 'PROVIDER_UNAVAILABLE']]);
  assert.deepEqual(Object.keys(flaky.database.state.bookings[0].traveler_fields), ['paymentMethodRef'], 'the method is kept for the retry');
  assert.equal(await run.runOnce(new Date(later.getTime() + 2_000)), true);
  const keys = flaky.worker.calls.filter(call => call.name === 'authorize').map(call => call.request.idempotencyKey);
  assert.deepEqual(keys, [flaky.trip.id + ':release:' + released.version, flaky.trip.id + ':release:' + released.version]);
  assert.deepEqual([flaky.database.state.bookings[0].status, flaky.database.state.bookings[0].payment_state], ['confirmed', 'captured']);
  assert.equal(captures(flaky.worker.calls), 1);

  // A re-authorization that comes back voided is not tried again: the booking is compensated and nothing is captured.
  const voided = await velocityRaceHold({
    async authorize(request) { return { bookingId: request.bookingId, providerRef: 'pi_void', amountMinor: request.amountMinor, currency: request.currency, status: 'voided' }; },
  });
  await release(voided.database, voided.bookings, voided.database.state.bookings[0], later);
  assert.equal(await workerFor(voided.database, voided.security, voided.worker.payments).runOnce(later), true);
  const [booking] = voided.database.state.bookings;
  assert.deepEqual([booking.status, booking.payment_state], ['recovery_required', 'voided']);
  assert.equal(voided.worker.calls.filter(call => call.name === 'authorize').length, 1);
  assert.equal(captures(voided.worker.calls), 0);
  assert.deepEqual(voided.database.state.outbox.map(job => [job.status, job.safe_code]), [['done', 'AUTHORIZATION_EXPIRED']]);
});

test('the payment ledger authorizes again only over a voided authorization and only under a key it has not seen there', async () => {
  const database = memoryDatabase();
  const payments = mockPaymentProvider({ db: database.ledger });
  const bookingId = '00000000-0000-4000-8000-0000000000a1';
  const request = { bookingId, amountMinor: 31600, currency: 'USD', paymentMethodRef: 'tok_mock_success' };
  const first = await payments.authorize(request, { now });
  assert.equal(first.status, 'authorized');
  // A fresh key never replaces an open authorization (no second hold on the card).
  const open = await payments.authorize({ ...request, idempotencyKey: bookingId + ':release:2' }, { now });
  assert.deepEqual([open.status, open.providerRef], ['authorized', first.providerRef]);
  await payments.void({ bookingId });
  // The same key over the voided row replays the voided outcome.
  assert.equal((await payments.authorize(request, { now })).status, 'voided');
  // A fresh key authorizes the same bound amount again; repeating that key is idempotent.
  const again = await payments.authorize({ ...request, idempotencyKey: bookingId + ':release:2' }, { now });
  assert.equal(again.status, 'authorized');
  assert.notEqual(again.providerRef, first.providerRef);
  const replay = await payments.authorize({ ...request, idempotencyKey: bookingId + ':release:2' }, { now });
  assert.equal(replay.providerRef, again.providerRef);
  await payments.capture({ bookingId }, { now });
  const captured = await payments.authorize({ ...request, idempotencyKey: bookingId + ':release:3' }, { now });
  assert.deepEqual([captured.status, captured.amountMinor], ['captured', 31600], 'a captured payment is never replaced');
  // A changed amount is still refused, and a malformed key never reaches the ledger.
  await assert.rejects(payments.authorize({ ...request, amountMinor: 31601, idempotencyKey: bookingId + ':release:4' }, { now }), { code: 'IDEMPOTENCY_CONFLICT' });
  for (const idempotencyKey of ['', ' spaced', 'x'.repeat(201), 'semi;colon', 42]) {
    await assert.rejects(payments.authorize({ ...request, idempotencyKey }, { now }), { code: 'INVALID_INPUT' }, String(idempotencyKey));
  }
});

test('forgetting the payment method keeps traveler_fields as an object and leaves the other fields', async () => {
  const database = memoryDatabase();
  const security = securityDouble({ risk: 'hold' });
  const bookings = bookingsService(database, security, localConfig(secret));
  const quote = await quoted(bookings, carRequest);
  await bookings.purchase(owner, purchase(quote, { passengerName: 'Ada Driver', contactEmail: 'ada@example.test' }), 'forget-obj-01', now);
  const connection = await database.connect();
  await bookings.resolveRisk(connection, { bookingId: database.state.bookings[0].id, version: 1, decision: 'decline', now });
  connection.release();
  assert.deepEqual(Object.keys(database.state.bookings[0].traveler_fields).sort(), ['contactEmail', 'passengerName']);
  assert.equal(database.state.forgotten, 1);
});

// PM decision 9: the checkout summary and quote review follow the current quote, so Quote.details.cancellation must
// be present for every kind whenever the supplier's terms are readable (the registry's synthetic adapter always is),
// with the same rule and values as the offer read at the same instant (Offer.details.cancellation).
test('every kind quotes details.cancellation, equal to the offer status at the same instant; nonrefundable is tier none', async () => {
  const { bookings } = setup();
  const requests = [
    [{ offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08' }, 'fee'],
    [{ offerId: 'hotel-nonrefundable', startDate: '2027-02-06', endDate: '2027-02-08' }, 'none'],
    [{ offerId: 'flight-overnight', quantity: 1, startDate: '2027-02-07', endDate: '2027-02-12', origin: 'YYZ', destination: 'BZE' }, 'fee'],
    [{ offerId: 'flight-direct', quantity: 1, startDate: '2027-02-07', origin: 'YYZ', destination: 'BZE' }, 'none'],
    [carRequest, 'free'],
    [{ ...carRequest, offerId: 'car-nonrefundable' }, 'none'],
  ];
  for (const [request, tier] of requests) {
    const body = quoteBody(structuredClone(request), now);
    const quote = await bookings.quote(owner, body, now);
    assert.ok(quote.details?.cancellation, request.offerId + ' carries details.cancellation');
    assert.equal(quote.details.cancellation.tier, tier, request.offerId);
    const offer = offerAt(getOffer(request.offerId, body, { now }), now);
    assert.deepEqual(quote.details.cancellation, offer.details.cancellation, request.offerId + ' quote and offer agree');
    if (tier === 'none') assert.equal(quote.details.cancellation.feeMinor, undefined, request.offerId);
  }
});

test('a fresh car quote after the free deadline is tier late with feeMinor 1500 until pick-up, exactly at the boundary', async () => {
  const { database, bookings } = setup();
  // Pick-up 2026-12-09 10:00 in Toronto (EST) is 15:00Z; free cancellation ends 24 elapsed hours earlier.
  const request = { offerId: 'car-refundable', pickup: 'YYZ', pickupDate: '2026-12-09', pickupTime: '10:00', dropoffDate: '2026-12-12', dropoffTime: '10:00' };
  const pickupAt = Date.parse('2026-12-09T15:00:00Z');
  const freeUntil = pickupAt - 24 * 3_600_000;
  const quoteAt = async at => bookings.quote(owner, quoteBody(structuredClone(request), new Date(at)), new Date(at));
  // Ten minutes before the deadline: free, and the quote expires at the deadline (it never outlives the tier it shows).
  const before = await quoteAt(freeUntil - 10 * 60_000);
  assert.deepEqual(before.details.cancellation, { tier: 'free', feeMinor: 0, deadlineAt: new Date(freeUntil).toISOString(), lateFeeMinor: 1500 });
  assert.equal(before.expiresAt, new Date(freeUntil).toISOString());
  // One millisecond before: still free.
  assert.equal((await quoteAt(freeUntil - 1)).details.cancellation.tier, 'free');
  // Exactly at the deadline and after it: a fresh quote is late, 1500 until pick-up; the passed free deadline is gone.
  for (const at of [freeUntil, freeUntil + 1, freeUntil + 60_000, pickupAt - 20 * 60_000]) {
    const late = await quoteAt(at);
    assert.deepEqual(late.details.cancellation,
      { tier: 'late', feeMinor: 1500, deadlineAt: new Date(pickupAt).toISOString(), lateFeeMinor: 1500 }, new Date(at).toISOString());
    assert.equal(late.expiresAt, new Date(Math.min(at + 15 * 60_000, pickupAt)).toISOString(), 'bounded by pick-up');
    const stored = database.state.quotes.find(row => row.id === late.id).offer.details;
    for (const field of ['cancellationDeadline', 'cancellationTimeZone', 'cancellationDeadlineAt']) {
      assert.equal(Object.hasOwn(stored, field), false, field + ' is not stored once passed');
    }
    assert.equal(stored.lateCancellationFeeMinor, 1500);
  }
  // The quote issued before the deadline cannot be bought after it; the fresh late quote can.
  await assert.rejects(bookings.purchase(owner, purchase(before, { passengerName: 'Ada Driver' }), 'late-tier-key-001', new Date(freeUntil + 60_000)),
    { code: 'QUOTE_EXPIRED', status: 409 });
  const fresh = await quoteAt(freeUntil + 60_000);
  const trip = await bookings.purchase(owner, purchase(fresh, { passengerName: 'Ada Driver' }), 'late-tier-key-002', new Date(freeUntil + 2 * 60_000));
  assert.equal(trip.status, 'pending');
  // A nonrefundable car is tier none at any instant (no late fee).
  const prepaid = await bookings.quote(owner, quoteBody({ ...request, offerId: 'car-nonrefundable' }, new Date(freeUntil + 60_000)), new Date(freeUntil + 60_000));
  assert.deepEqual(prepaid.details.cancellation, { tier: 'none' });
});

// PM decision 23: purchase replay comes before traveler-field validation. The quote id and the key are refused first;
// then, under the owner lock, a key that already has a booking replays it when the fields clean and the fingerprint
// matches, and conflicts (409, never 400) when any field fails cleaning or the fingerprint differs. A key without a
// booking keeps the existing validation errors. The fingerprint formula and stored values do not change.
// The formula exactly as it was before decision 23 (and before it the payment port): the cleaned fields, with the
// payment slot fixed at 'success'.
const oldFingerprint = (idempotencySecret, ownerId, quoteId, acceptedTotalMinor, passengerName, contactEmail) =>
  createHmac('sha256', idempotencySecret)
    .update(JSON.stringify([ownerId, quoteId, acceptedTotalMinor, 'success', passengerName, contactEmail])).digest('hex');

const refusedFields = [
  [{ passengerName: 'Ada\u0000Driver' }, 'INVALID_TRAVELER', 'passengerName'],
  [{ passengerName: 'x'.repeat(91) }, 'INVALID_TRAVELER', 'passengerName'],
  [{ passengerName: 42 }, 'INVALID_TRAVELER', 'passengerName'],
  [{ passengerName: 'Synthetic Driver' }, 'INVALID_TRAVELER', 'passengerName'],
  [{ contactEmail: 'not-an-email' }, 'INVALID_TRAVELER', 'contactEmail'],
  [{ contactEmail: 'synthetic‮@example.invalid' }, 'INVALID_TRAVELER', 'contactEmail'],
  [{ paymentToken: '4111111111111111' }, 'INVALID_PAYMENT_TOKEN', undefined],
  [{ paymentToken: undefined }, 'INVALID_PAYMENT_TOKEN', undefined],
  [{ paymentToken: 'tok' + 'x'.repeat(300) }, 'INVALID_PAYMENT_TOKEN', undefined],
  [{ acceptedTotalMinor: 0 }, 'INVALID_PRICE', 'acceptedTotalMinor'],
  [{ acceptedTotalMinor: -1 }, 'INVALID_PRICE', 'acceptedTotalMinor'],
  [{ acceptedTotalMinor: '30171' }, 'INVALID_PRICE', 'acceptedTotalMinor'],
  [{ acceptedTotalMinor: 301.71 }, 'INVALID_PRICE', 'acceptedTotalMinor'],
];

test('decision 23 (a, b, c): a bought key replays an identical retry and conflicts on any refused or changed field', async () => {
  const database = memoryDatabase();
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quote = await quoted(bookings);
  const body = purchase(quote, { passengerName: 'Ada Driver', contactEmail: 'ada@example.test' });
  // (a) The key buys once, and an identical retry replays the same trip without another provider call.
  const first = await bookings.purchase(owner, body, 'decision23-key-01', now);
  assert.equal(first.status, 'pending');
  const providerCalls = calls.length;
  assert.deepEqual(calls.map(call => call.name), ['verifyPaymentMethod', 'authorize']);
  const replay = await bookings.purchase(owner, { ...body }, 'decision23-key-01', now);
  assert.equal(replay.id, first.id);
  // A cleaned-equal retry (surrounding spaces are trimmed before fingerprinting) is the same request.
  assert.equal((await bookings.purchase(owner, { ...body, passengerName: '  Ada Driver ' }, 'decision23-key-01', now)).id, first.id);
  // (b) Any field that fails cleaning under this key is a conflict, never the 400 that a key without a booking gets.
  for (const [change, code] of refusedFields) {
    await assert.rejects(bookings.purchase(owner, { ...body, ...change }, 'decision23-key-01', now),
      error => error.code === 'IDEMPOTENCY_CONFLICT' && error.status === 409 && error.message === 'This purchase key already belongs to a different request.',
      `${code} ${JSON.stringify(change)}`);
  }
  // (c) Valid but different values conflict too: name, email, accepted total, quote id.
  const other = await quoted(bookings);
  for (const change of [{ passengerName: 'Grace Driver' }, { contactEmail: 'grace@example.test' }, { contactEmail: undefined },
    { acceptedTotalMinor: quote.totalMinor + 1 }, { quoteId: other.id }]) {
    await assert.rejects(bookings.purchase(owner, { ...body, ...change }, 'decision23-key-01', now),
      { code: 'IDEMPOTENCY_CONFLICT', status: 409 }, JSON.stringify(change));
  }
  // No second booking, rental, job or payment call was made by any retry; the stored row is untouched.
  assert.deepEqual([database.state.bookings.length, database.state.rentals.length, database.state.outbox.length, calls.length],
    [1, 1, 1, providerCalls]);
  assert.equal(database.state.bookings[0].request_fingerprint,
    oldFingerprint(secret, owner, quote.id, quote.totalMinor, 'Ada Driver', 'ada@example.test'));
  // The same body still buys the other quote under a fresh key (the conflicts did not consume it).
  const second = await bookings.purchase(owner, { ...body, quoteId: other.id, acceptedTotalMinor: other.totalMinor }, 'decision23-key-02', now);
  assert.notEqual(second.id, first.id);
  // Another traveler's key space is separate: the same header is not a replay of traveler_A's booking.
  await assert.rejects(bookings.purchase('traveler_B', { ...body, passengerName: 'Ada\u0000Driver' }, 'decision23-key-01', now),
    { code: 'INVALID_TRAVELER', status: 400, details: { field: 'passengerName' } });
});

test('decision 23 (d): a new key with a refused field keeps the existing 400 and stores or calls nothing', async () => {
  const database = memoryDatabase();
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  const quote = await quoted(bookings);
  const body = purchase(quote, { passengerName: 'Ada Driver', contactEmail: 'ada@example.test' });
  let index = 0;
  for (const [change, code, field] of refusedFields) {
    const key = 'decision23-new-' + String(index++).padStart(2, '0');
    await assert.rejects(bookings.purchase(owner, { ...body, ...change }, key, now),
      error => error.code === code && error.status === 400 && error.details?.field === field, `${code} ${JSON.stringify(change)}`);
  }
  // Several refused fields: the first in the former order wins (total, then method, then name, then email).
  await assert.rejects(bookings.purchase(owner, { ...body, acceptedTotalMinor: 0, paymentToken: '4111', passengerName: 42 }, 'decision23-new-90', now),
    { code: 'INVALID_PRICE' });
  await assert.rejects(bookings.purchase(owner, { ...body, paymentToken: '4111', passengerName: 42, contactEmail: 'x' }, 'decision23-new-91', now),
    { code: 'INVALID_PAYMENT_TOKEN' });
  await assert.rejects(bookings.purchase(owner, { ...body, passengerName: 42, contactEmail: 'x' }, 'decision23-new-92', now),
    { code: 'INVALID_TRAVELER', details: { field: 'passengerName' } });
  assert.deepEqual([database.state.bookings.length, calls.length], [0, 0]);
  // A refused attempt does not claim the key: the same key then buys with valid fields.
  const trip = await bookings.purchase(owner, body, 'decision23-new-00', now);
  assert.equal(trip.status, 'pending');
  assert.equal(database.state.bookings.length, 1);
});

test('decision 23 (e): a malformed quote id or purchase key is refused first, before any lookup', async () => {
  const database = memoryDatabase();
  const bookings = bookingsService(database, securityDouble(), localConfig(secret));
  const quote = await quoted(bookings);
  const body = purchase(quote, { passengerName: 'Ada Driver' });
  await bookings.purchase(owner, body, 'decision23-key-e1', now);
  const statements = database.state.statements.length;
  for (const key of [undefined, 'short', 'has spaces in it', 'x'.repeat(129)]) {
    // Even with fields that would conflict under a real key, the key format is the answer.
    await assert.rejects(bookings.purchase(owner, { ...body, passengerName: 'Ada\u0000' }, key, now),
      { code: 'INVALID_IDEMPOTENCY_KEY', status: 400, details: { field: 'idempotencyKey' } });
  }
  for (const quoteId of [undefined, '', 'not-a-uuid', 42]) {
    await assert.rejects(bookings.purchase(owner, { ...body, quoteId, paymentToken: '4111111111111111' }, 'decision23-key-e1', now),
      { code: 'NOT_FOUND', status: 404 });
  }
  assert.equal(database.state.statements.length, statements, 'no statement was issued for a refused id or key');
});

test('decision 23 (f): a booking whose fingerprint was stored by the earlier code still replays, and conflicts on refused fields', async () => {
  const database = memoryDatabase();
  const { payments, calls } = recordingPayments(database);
  const bookings = bookingsService(database, securityDouble(), localConfig(secret), { payments });
  // A row recorded before decision 23: its stored key and fingerprint are written here with the old formulas, not by
  // the current purchase code (the template row only supplies the trip columns).
  const template = await bookings.purchase(owner, purchase(await quoted(bookings, hotelRequest)), 'decision23-template', now);
  const legacyQuote = await quoted(bookings, hotelRequest);
  const legacyId = randomUUID();
  const stored = structuredClone(database.state.bookings.find(row => row.id === template.id));
  Object.assign(stored, {
    id: legacyId, quote_id: legacyQuote.id,
    idempotency_key: createHmac('sha256', secret).update('key:' + 'decision23-legacy-01').digest('hex'),
    request_fingerprint: oldFingerprint(secret, owner, legacyQuote.id, legacyQuote.totalMinor, 'Grace Guest', 'grace@example.invalid'),
  });
  database.state.bookings.push(stored);
  const before = calls.length;
  const body = purchase(legacyQuote, { passengerName: ' Grace Guest', contactEmail: 'grace@example.invalid', paymentToken: 'tok_mock_success' });
  const replay = await bookings.purchase(owner, body, 'decision23-legacy-01', now);
  assert.equal(replay.id, legacyId);
  // A step-up-completed method on the retry still replays (the payment method is not part of the identity).
  assert.equal((await bookings.purchase(owner, { ...body, paymentToken: 'tok_mock_step_up_complete' }, 'decision23-legacy-01', now)).id, legacyId);
  for (const change of [{ passengerName: 'Grace\u0000Guest' }, { contactEmail: 'grace' }, { paymentToken: '4111111111111111' },
    { acceptedTotalMinor: 0 }, { passengerName: 'Other Guest' }]) {
    await assert.rejects(bookings.purchase(owner, { ...body, ...change }, 'decision23-legacy-01', now),
      { code: 'IDEMPOTENCY_CONFLICT', status: 409 }, JSON.stringify(change));
  }
  assert.deepEqual([database.state.bookings.length, calls.length], [2, before]);
});

// ------------------------------------------------------------------------------------------ Stripe client checkout
// The web Payment Element sends a ConfirmationToken (ctoken_), the mobile CardField a PaymentMethod (pm_). Each mode
// takes only its own references: mock tokens in mock mode, Stripe references only when DJL_PAYMENT_MODE=stripe. A
// 3-D Secure step-up answers 402 PAYMENT_STEP_UP_REQUIRED with the PaymentIntent client_secret; the client completes
// it (handleNextAction) and resubmits the same booking under the same Idempotency-Key. The real stripe adapter talks
// to the local fake Stripe server (tests/contract/ports/stripe-fake.mjs); no network, no account, placeholder keys.
const { startFakeStripe } = await import('../../contract/ports/stripe-fake.mjs');
const { STRIPE_API_VERSION, createStripePaymentProvider } = await import('../../../services/api/src/integrations/payments/stripe.mjs');
const { errorResponse } = await import('../../../services/api/src/http/respond.mjs');
const { after } = await import('node:test');
const stripeSettings = { DJL_STRIPE_SECRET_KEY: 'sk_test_x', DJL_STRIPE_WEBHOOK_SECRET: 'whsec_x', DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' };
const fakeStripe = await startFakeStripe({ secretKey: stripeSettings.DJL_STRIPE_SECRET_KEY, apiVersion: STRIPE_API_VERSION });
after(() => fakeStripe.close());

function stripeSetup({ risk } = {}) {
  const database = memoryDatabase();
  const security = securityDouble({ risk });
  const payments = createStripePaymentProvider({}, { mode: 'sandbox', settings: stripeSettings, fetch: fakeStripe.fetch, baseUrl: fakeStripe.baseUrl });
  const config = { ...localConfig(secret), providers: { payments: 'stripe' } };
  return { database, security, bookings: bookingsService(database, security, config, { payments }) };
}
const stripeRequests = () => fakeStripe.state.requests.length;
const intentsFor = bookingId => [...fakeStripe.state.intents.values()].filter(intent => intent.metadata.djl_booking_id === bookingId);

test('stripe mode takes only Stripe references: a mock token is refused before any Stripe call', async () => {
  const { database, bookings } = stripeSetup();
  const quote = await quoted(bookings, hotelRequest);
  const before = stripeRequests();
  for (const paymentToken of ['tok_mock_success', 'tok_mock_step_up_complete', 'tok_visa', 'card_123', 'pm_', 'ctoken_', '4111111111111111']) {
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken }), 'stripe-key-0001', now),
      { code: 'INVALID_PAYMENT_TOKEN', status: 400 }, paymentToken);
  }
  assert.equal(stripeRequests(), before, 'Stripe was never called');
  assert.equal(database.state.bookings.length, 0);
  // The two Stripe client references book.
  const card = await bookings.purchase(owner, purchase(quote, { paymentToken: 'pm_fake_visa' }), 'stripe-key-0001', now);
  assert.deepEqual([card.status, card.paymentStatus], ['pending', 'authorized']);
  const second = await quoted(bookings, hotelRequest);
  const token = await bookings.purchase(owner, purchase(second, { paymentToken: 'ctoken_fake_ok' }), 'stripe-key-0002', now);
  assert.deepEqual([token.status, token.paymentStatus], ['pending', 'authorized']);
  assert.equal(intentsFor(token.id)[0].metadata.djl_booking_id, token.id);
  const stored = database.state.bookings.find(row => row.id === token.id);
  assert.equal(stored.stripe_intent_ref, intentsFor(token.id)[0].id);
  assert.ok(!JSON.stringify(token).includes(stored.stripe_intent_ref));
});

test('mock mode takes only mock tokens: Stripe references are refused and nothing is stored', async () => {
  const { database, bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  for (const paymentToken of ['pm_fake_visa', 'ctoken_fake_ok', 'pm_card_visa']) {
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken }), 'mock-key-00001', now),
      { code: 'INVALID_PAYMENT_TOKEN', status: 400, message: 'Select a mock payment method.' }, paymentToken);
  }
  assert.deepEqual([database.state.bookings.length, intents(database)], [0, 0]);
});

for (const [label, reference, key] of [['mobile PaymentMethod (pm_)', 'pm_fake_3ds', 'stripe-3ds-mobile'], ['web ConfirmationToken (ctoken_)', 'ctoken_fake_3ds_resume', 'stripe-3ds-web01']]) {
  test('3-D Secure step-up, ' + label + ': 402 with the client secret, then the same key books once the traveler completes it', async () => {
    const { database, bookings } = stripeSetup();
    const quote = await quoted(bookings, hotelRequest);
    const body = purchase(quote, { paymentToken: reference, contactEmail: 'synthetic@example.invalid' });
    const stepUp = await bookings.purchase(owner, body, key, now).then(() => assert.fail('expected the step-up'), error => error);
    assert.deepEqual([stepUp.code, stepUp.status], ['PAYMENT_STEP_UP_REQUIRED', 402]);
    const [intent] = [...fakeStripe.state.intents.values()].filter(item => item.client_secret === stepUp.details?.clientSecret);
    assert.ok(intent, 'the error carries the PaymentIntent client_secret');
    assert.equal(intent.status, 'requires_action', 'the intent is left for the client to complete (never voided)');
    assert.ok(!stepUp.message.includes(intent.client_secret) && !stepUp.message.includes(intent.id));
    assert.equal(database.state.bookings.length, 0, 'nothing is recorded');
    // The HTTP envelope sends it as error.clientSecret.
    const rendered = errorResponse(stepUp, { includeField: true });
    assert.deepEqual(rendered.body.error, { code: 'PAYMENT_STEP_UP_REQUIRED', message: stepUp.message, clientSecret: intent.client_secret });
    assert.equal(rendered.logCode, null);

    // Resubmitted before the traveler finished: the same step-up again, still one intent.
    const again = await bookings.purchase(owner, body, key, now).then(() => assert.fail('expected the step-up'), error => error);
    assert.equal(again.details?.clientSecret, intent.client_secret);
    fakeStripe.completeAction(intent.id);
    const trip = await bookings.purchase(owner, body, key, now);
    assert.deepEqual([trip.status, trip.paymentStatus], ['pending', 'authorized']);
    assert.equal(intent.metadata.djl_booking_id, trip.id, 'the booking is the one the intent was created for');
    assert.deepEqual(intentsFor(trip.id).map(item => item.status), ['requires_capture'], 'one intent, held for the quoted total');
    assert.equal(intent.amount, quote.totalMinor);
    // A replay returns the booking; nothing new at Stripe.
    const created = fakeStripe.requestsTo('POST', '/v1/payment_intents').length;
    assert.equal((await bookings.purchase(owner, body, key, now)).id, trip.id);
    assert.equal(fakeStripe.requestsTo('POST', '/v1/payment_intents').length, created);
  });
}

test('after a step-up or a decline the same key can pay with another card; each card gets its own Stripe idempotency key', async () => {
  const { database, bookings } = stripeSetup();
  const quote = await quoted(bookings, hotelRequest);
  const body = paymentToken => purchase(quote, { paymentToken });
  await assert.rejects(bookings.purchase(owner, body('pm_fake_decline'), 'stripe-swap-001', now), { code: 'PAYMENT_DECLINED', status: 402 });
  await assert.rejects(bookings.purchase(owner, body('pm_fake_3ds'), 'stripe-swap-001', now), { code: 'PAYMENT_STEP_UP_REQUIRED', status: 402 });
  const trip = await bookings.purchase(owner, body('pm_fake_visa'), 'stripe-swap-001', now);
  assert.deepEqual([trip.status, trip.paymentStatus, database.state.bookings.length], ['pending', 'authorized', 1]);
  const keys = fakeStripe.requestsTo('POST', '/v1/payment_intents').filter(entry => entry.form.metadata?.djl_booking_id === trip.id)
    .map(entry => entry.idempotencyKey);
  assert.equal(new Set(keys).size, 3, 'three cards, three keys');
  for (const key of keys) assert.ok(key.startsWith(trip.id + ':'), key);
  // The declined and the abandoned step-up intents hold no funds; only the last card's intent is held (and is the one the
  // order worker captures: the newest intent in a held state).
  assert.deepEqual(intentsFor(trip.id).map(item => item.status).sort(), ['requires_action', 'requires_capture', 'requires_payment_method']);
});

test('the step-up booking id is bound to the traveler and the purchase key', async () => {
  const { bookings } = stripeSetup();
  const quote = await quoted(bookings, hotelRequest);
  const secretOf = async (who, key) => (await bookings.purchase(who, purchase(quote, { paymentToken: 'pm_fake_3ds' }), key, now)
    .then(() => assert.fail('expected the step-up'), error => error)).details.clientSecret;
  const bookingOf = clientSecret => [...fakeStripe.state.intents.values()].find(item => item.client_secret === clientSecret).metadata.djl_booking_id;
  const first = bookingOf(await secretOf(owner, 'stripe-bind-001'));
  assert.equal(bookingOf(await secretOf(owner, 'stripe-bind-001')), first);
  assert.notEqual(bookingOf(await secretOf(owner, 'stripe-bind-002')), first);
  assert.match(first, /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
});

test('the mock step-up keeps its envelope: no client secret, nothing to complete but a new decision', async () => {
  const { bookings } = setup();
  const quote = await quoted(bookings, hotelRequest);
  const error = await bookings.purchase(owner, purchase(quote, { paymentToken: 'tok_mock_step_up' }), 'mock-3ds-00001', now)
    .then(() => assert.fail('expected the step-up'), failure => failure);
  assert.deepEqual(errorResponse(error, { includeField: true }).body.error,
    { code: 'PAYMENT_STEP_UP_REQUIRED', message: 'Complete the mock payment verification and retry.' });
});

// --- Traveler details a supplier needs (contract v1.2.6) and the supplier's references ---

const flightRequest = { offerId: 'flight-direct', startDate: '2027-02-07', origin: 'YYZ', destination: 'BZE', quantity: 2 };
const contact = { contactEmail: 'ada@example.invalid', contactPhone: '+14165550100' };
const passengers = [
  { title: 'ms', givenName: 'Ada', familyName: 'Lovelace', gender: 'f', bornOn: '1990-05-01' },
  { title: 'mr', givenName: 'Alan', familyName: 'Turing', gender: 'm', bornOn: '1985-06-23' },
];

// A sandbox-style supplier that declares the details it needs on its offers (as the Duffel adapter does) and records
// what create() receives. `order` overrides the accepted order it returns.
function detailSupplier(kind = 'flight', order = {}) {
  const created = [];
  const details = kind === 'flight'
    ? { startDate: '2027-02-07', origin: 'YYZ', destination: 'BZE', passengers: 2,
      segments: [{ origin: 'YYZ', destination: 'BZE', departureLocal: '2027-02-07T09:30:00', departureTimeZone: 'America/Toronto' }],
      travelerRequirements: { travelers: 2, fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'], contact: ['contactEmail', 'contactPhone'], minimumAge: 18 } }
    : { startDate: '2027-02-06', endDate: '2027-02-08', guests: 2, timeZone: 'America/Belize',
      travelerRequirements: { travelers: 1, fields: ['givenName', 'familyName'], contact: ['contactEmail', 'contactPhone'] } };
  const offer = { id: kind + '-duffel-0001', kind, title: 'Supplier ' + kind, currency: 'USD', baseMinor: 40000, taxMinor: 5000, totalMinor: 45000,
    capabilities: ['book', 'receipt'], terms: 'Synthetic supplier terms.', details };
  const travel = {
    created,
    async getOffer() { return structuredClone(offer); },
    async reprice(value) { return value; },
    async lookup() { return null; },
    async create(request) {
      created.push(structuredClone(request));
      return { bookingId: request.bookingId, providerRef: 'ord_0000Test', status: 'accepted', reference: 'RZPNX8',
        documents: [{ type: 'e_ticket', reference: '1252145678901' }, { type: 'e_ticket', reference: '1252145678902' }], ...order };
    },
    async cancel() { throw new Error('not used'); },
  };
  return travel;
}

for (const kind of ['flight', 'hotel']) {
  test(`the ${kind} quote cannot outlive a supplier offer`, async () => {
    const travel = detailSupplier(kind);
    const expiresAt = new Date(+now + 24_000).toISOString();
    travel.reprice = async offer => ({ ...offer, details: { ...offer.details, expiresAt } });
    const { bookings, database } = setup(secret, { adapters: { travel } });
    const quote = await quoted(bookings, kind === 'flight' ? flightRequest : hotelRequest);
    assert.equal(quote.expiresAt, expiresAt);
    assert.equal(+database.state.quotes[0].expires_at, Date.parse(expiresAt));
    assert.equal(intents(database), 0);
  });
}

test('unusable supplier expiry never produces a payable quote', async () => {
  for (const expiresAt of [now.toISOString(), new Date(+now - 1).toISOString(), 'bad-date', '2027-01-01', 1]) {
    const travel = detailSupplier();
    travel.reprice = async offer => ({ ...offer, details:{ ...offer.details, expiresAt } });
    const { database, bookings } = setup(secret, { adapters: { travel } });
    await assert.rejects(quoted(bookings, flightRequest), { code:'QUOTE_EXPIRED', status:409 });
    assert.equal(database.state.quotes.length, 0);
  }
});

test('expiry during verification blocks authorization and leaves no new booking', async () => {
  const database = memoryDatabase();
  let clock = now;
  const { payments, calls } = recordingPayments(database, {
    verifyPaymentMethod: async (request, context, real) => {
      clock = new Date(+now + 15 * 60_000);
      return real.verifyPaymentMethod(request, context);
    },
  });
  const bookings = bookingsService(database, securityDouble(), { ...localConfig(secret), now:() => clock }, { payments });
  const quote = await quoted(bookings, flightRequest);
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'expiry-during-method-check', now),
    { code:'QUOTE_EXPIRED', status:409 });
  assert.deepEqual(calls.map(c=>c.name), ['verifyPaymentMethod']);
  assert.equal(database.state.bookings.length, 0);
  assert.equal(intents(database), 0);
});

test('a pre-upgrade quote with a longer deadline still respects the original offer', async () => {
  const { bookings, database } = setup();
  const quote = await quoted(bookings, flightRequest);
  database.state.quotes[0].offer.details.expiresAt = new Date(+now + 1_000).toISOString();
  await assert.rejects(bookings.purchase(owner, purchase(quote), 'expiry-from-legacy-quote', new Date(+now + 1_000)),
    { code:'QUOTE_EXPIRED', status:409 });
  assert.equal(intents(database), 0);
});

for (const risk of ['allow', 'hold']) {
  test(`supplier expiry on a legacy ${risk} prevents new fulfillment but retains the booking`, async () => {
    const database = memoryDatabase();
    const security = securityDouble({ risk });
    const { payments, calls } = recordingPayments(database);
    const bookings = bookingsService(database, security, localConfig(secret), { payments });
    const quote = await quoted(bookings, hotelRequest);
    const key = 'old-offer-expiry-' + risk;
    const original = await bookings.purchase(owner, purchase(quote), key, now);
    const later = new Date(+now + 30_000);
    database.state.bookings[0].offer.details.expiresAt = later.toISOString();
    if (risk === 'hold') {
      await release(database, bookings, database.state.bookings[0], later);
      assert.equal(database.state.outbox.length, 0);
      assert.ok(!calls.some(call => call.name === 'authorize'));
    } else {
      await workerFor(database, security, payments).runOnce(later);
      assert.equal(database.state.outbox[0].safe_code, 'QUOTE_EXPIRED');
      assert.ok(calls.some(call => call.name === 'void'));
    }
    assert.ok(!calls.some(call => call.name === 'capture'));
    assert.equal(database.state.bookings[0].status, 'recovery_required');
    const replay = await bookings.purchase(owner, purchase(quote), key, later);
    assert.equal(replay.id, original.id);
    assert.equal(database.state.bookings.length, 1);
  });
}

test('a quote publishes the supplier\'s traveler requirements; a mock quote has none', async () => {
  const { bookings } = setup(secret, { adapters: { travel: detailSupplier() } });
  const quote = await bookings.quote(owner, quoteBody(flightRequest, now), now);
  assert.deepEqual(quote.travelerRequirements, { travelers: 2, fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'],
    contact: ['contactEmail', 'contactPhone'], bornOnEarliest: '1907-02-07', bornOnLatest: '2009-02-07' });
  const mock = setup();
  assert.equal(Object.hasOwn(await quoted(mock.bookings, hotelRequest), 'travelerRequirements'), false);
});

test('the server refuses a purchase without the details the supplier needs, before any payment call', async () => {
  const { database, bookings } = setup(secret, { adapters: { travel: detailSupplier() } });
  const quote = await bookings.quote(owner, quoteBody(flightRequest, now), now);
  const refusedWith = field => ({ code: 'INVALID_TRAVELER', status: 400, details: { field } });
  await assert.rejects(bookings.purchase(owner, purchase(quote, contact), 'details-key-001', now), refusedWith('travelers'));
  await assert.rejects(bookings.purchase(owner, purchase(quote, { ...contact, travelers: [passengers[0]] }), 'details-key-001', now), refusedWith('travelers'));
  await assert.rejects(bookings.purchase(owner, purchase(quote, { contactEmail: contact.contactEmail, travelers: passengers }), 'details-key-001', now),
    refusedWith('contactPhone'));
  await assert.rejects(bookings.purchase(owner, purchase(quote, { ...contact, travelers: [passengers[0], { ...passengers[1], bornOn: '2015-01-01' }] }),
    'details-key-001', now), { ...refusedWith('travelers[1].bornOn'), message: 'Every passenger must be 18 or older on the travel date.' });
  await assert.rejects(bookings.purchase(owner, purchase(quote, { ...contact, travelers: [passengers[0], { ...passengers[1], gender: 'x' }] }),
    'details-key-001', now), refusedWith('travelers[1].gender'));
  assert.equal(database.state.bookings.length, 0);
  assert.equal(intents(database), 0);
  assert.equal(database.ledger.statements.filter(text => text.includes('mock_payment')).length, 0, 'no payment call');
  // A mock quote never takes traveler details.
  const mock = setup();
  await assert.rejects(mock.bookings.purchase(owner, purchase(await quoted(mock.bookings, hotelRequest), { travelers: passengers }), 'details-key-002', now),
    { ...refusedWith('travelers'), message: 'This booking does not take passenger details.' });
});

test('the details are stored encrypted for the booking, are part of the request identity, and name the traveler', async () => {
  const { database, security, bookings } = setup(secret, { adapters: { travel: detailSupplier() } });
  const quote = await bookings.quote(owner, quoteBody(flightRequest, now), now);
  const body = purchase(quote, { ...contact, travelers: passengers });
  const trip = await bookings.purchase(owner, body, 'details-key-003', now);
  const [booking] = database.state.bookings;
  assert.deepEqual(Object.keys(booking.traveler_fields).sort(), ['contactEmail', 'passengerName', 'supplierTravelers']);
  // Sealed by the key service: the row holds only the envelope, never the plaintext.
  assert.deepEqual(booking.traveler_fields.supplierTravelers, { sealed: 'supplierTravelers', recordId: booking.id });
  assert.doesNotMatch(JSON.stringify(booking), /Lovelace|1990-05-01|4165550100/);
  assert.deepEqual(JSON.parse(security.vault.get(booking.id + '/supplierTravelers')), {
    travelers: passengers, contact: { email: contact.contactEmail, phoneNumber: contact.contactPhone } });
  assert.equal(security.vault.get(booking.id + '/passengerName'), 'Ada Lovelace', 'the lead traveler names the trip');
  // The trip never returns the details or the declared requirements.
  assert.doesNotMatch(JSON.stringify(trip), /bornOn|travelerRequirements|4165550100/);
  // Same key: identical details replay; changed details conflict.
  assert.equal((await bookings.purchase(owner, { ...body }, 'details-key-003', now)).id, trip.id);
  await assert.rejects(bookings.purchase(owner, { ...body, travelers: [passengers[0], { ...passengers[1], givenName: 'Alonzo' }] }, 'details-key-003', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
  await assert.rejects(bookings.purchase(owner, { ...body, contactPhone: '+14165550199' }, 'details-key-003', now),
    { code: 'IDEMPOTENCY_CONFLICT', status: 409 });
});

test('the order worker passes the details to create(), saves the supplier references and then drops the details', async () => {
  const travel = detailSupplier();
  const { database, security, bookings } = setup(secret, { adapters: { travel } });
  const quote = await bookings.quote(owner, quoteBody(flightRequest, now), now);
  const trip = await bookings.purchase(owner, purchase(quote, { ...contact, travelers: passengers }), 'details-key-004', now);
  assert.equal(trip.supplierReferences, undefined, 'nothing to show before the supplier confirms');
  const worker = orderWorker(database, security, { config: localConfig(secret), travel, logger: { warn() {} } });
  assert.equal(await worker.runOnce(new Date(now.getTime() + 60_000)), true);
  assert.equal(travel.created.length, 1);
  const [request] = travel.created;
  assert.equal(request.bookingId, trip.id);
  assert.deepEqual(request.travelers, passengers.map(({ title, givenName, familyName, gender, bornOn }) => ({ title, givenName, familyName, gender, bornOn })));
  assert.deepEqual(request.contact, { email: 'ada@example.invalid', phoneNumber: '+14165550100' });
  const [booking] = database.state.bookings;
  assert.deepEqual([booking.status, booking.supplier_state, booking.payment_state], ['ticketed', 'accepted', 'captured']);
  assert.deepEqual([booking.supplier_order_ref, booking.supplier_confirmation, booking.supplier_documents],
    ['ord_0000Test', 'RZPNX8', [{ type: 'e_ticket', reference: '1252145678901' }, { type: 'e_ticket', reference: '1252145678902' }]]);
  // Least retention: the supplier has the booking, so date of birth, gender, title and phone are gone; the name and
  // email stay for the receipt and support until the booking's retention date.
  assert.deepEqual(Object.keys(booking.traveler_fields).sort(), ['contactEmail', 'passengerName']);
  const shown = await bookings.trip(owner, trip.id);
  assert.deepEqual(shown.supplierReferences, { confirmationCode: 'RZPNX8',
    documents: [{ type: 'e_ticket', reference: '1252145678901' }, { type: 'e_ticket', reference: '1252145678902' }] });
  assert.equal(Object.hasOwn(shown, 'supplierOrderRef'), false, 'the supplier\'s internal order id stays on the server');
  // List rows never carry references: tests/integration/mock-bookings.test.mjs checks GET /v1/trips.
});

test('a hotel lead guest goes to create() without a date of birth; a mock booking gets no details and keeps working', async () => {
  const travel = detailSupplier('hotel', { reference: 'HTL-5521', documents: [] });
  const { database, security, bookings } = setup(secret, { adapters: { travel } });
  const quote = await bookings.quote(owner, quoteBody(hotelRequest, now), now);
  assert.deepEqual(quote.travelerRequirements, { travelers: 1, fields: ['givenName', 'familyName'], contact: ['contactEmail', 'contactPhone'] });
  await bookings.purchase(owner, purchase(quote, { ...contact, travelers: [{ givenName: 'Ada', familyName: 'Lovelace' }] }), 'details-key-005', now);
  await orderWorker(database, security, { config: localConfig(secret), travel, logger: { warn() {} } }).runOnce(new Date(now.getTime() + 60_000));
  assert.deepEqual(travel.created[0].travelers, [{ givenName: 'Ada', familyName: 'Lovelace' }]);
  assert.deepEqual((await bookings.trip(owner, database.state.bookings[0].id)).supplierReferences, { confirmationCode: 'HTL-5521', documents: [] });

  // Mock mode: create() gets no travelers or contact (the mock ignores them anyway) and returns synthetic references.
  const mock = setup();
  const mockQuote = await quoted(mock.bookings, hotelRequest);
  const mockTrip = await mock.bookings.purchase(owner, purchase(mockQuote, { passengerName: 'Ada Guest' }), 'details-key-006', now);
  await orderWorker(mock.database, mock.security, { config: localConfig(secret), logger: { warn() {} } }).runOnce(new Date(now.getTime() + 60_000));
  const references = (await mock.bookings.trip(owner, mockTrip.id)).supplierReferences;
  assert.match(references.confirmationCode, /^H\d{9}$/);
  assert.deepEqual(references.documents.map(document => document.type), ['voucher']);
  assert.match(references.documents[0].reference, /^HV\d{8}$/);
});

test('a declined purchase keeps no supplier details; a held one keeps them until its decline', async () => {
  const declined = setup(secret, { risk: 'decline', adapters: { travel: detailSupplier() } });
  const declinedQuote = await declined.bookings.quote(owner, quoteBody(flightRequest, now), now);
  const refusedTrip = await declined.bookings.purchase(owner, purchase(declinedQuote, { ...contact, travelers: passengers }), 'details-key-008', now);
  assert.equal(refusedTrip.status, 'declined');
  assert.equal(Object.hasOwn(declined.database.state.bookings[0].traveler_fields, 'supplierTravelers'), false);
  const held = setup(secret, { risk: 'hold', adapters: { travel: detailSupplier() } });
  const heldQuote = await held.bookings.quote(owner, quoteBody(flightRequest, now), now);
  await held.bookings.purchase(owner, purchase(heldQuote, { ...contact, travelers: passengers }), 'details-key-009', now);
  assert.ok(held.database.state.bookings[0].traveler_fields.supplierTravelers, 'kept while the hold may be released');
  const connection = await held.database.connect();
  try {
    await connection.query('BEGIN');
    await held.bookings.resolveRisk(connection, { bookingId: held.database.state.bookings[0].id, version: held.database.state.bookings[0].version,
      decision: 'decline', now });
    await connection.query('COMMIT');
  } finally {
    connection.release();
  }
  assert.equal(Object.hasOwn(held.database.state.bookings[0].traveler_fields, 'supplierTravelers'), false);
});

test('a supplier refusal compensates and drops the details too; an uncertain outcome keeps them for the retry', async () => {
  const travel = detailSupplier();
  let creates = 0;
  travel.create = async () => {
    creates++;
    throw new ProviderUncertainError({ provider: 'fake', operation: 'create' });
  };
  const { database, security, bookings } = setup(secret, { adapters: { travel } });
  const quote = await bookings.quote(owner, quoteBody(flightRequest, now), now);
  await bookings.purchase(owner, purchase(quote, { ...contact, travelers: passengers }), 'details-key-007', now);
  const worker = orderWorker(database, security, { config: localConfig(secret), travel, logger: { warn() {} } });
  await worker.runOnce(new Date(now.getTime() + 60_000));
  assert.ok(database.state.bookings[0].traveler_fields.supplierTravelers, 'kept: the retry needs them');
  // A missing order on the next lookup is not a definitive refusal.
  await worker.runOnce(database.state.outbox[0].run_after);
  assert.equal(creates, 1);
  assert.equal(database.state.bookings[0].status, 'pending');
  travel.lookup = async ({bookingId}) => ({bookingId,providerRef:'reconciled',status:'rejected'});
  await worker.runOnce(database.state.outbox[0].run_after);
  const [booking] = database.state.bookings;
  assert.equal(booking.status, 'recovery_required');
  assert.equal(Object.hasOwn(booking.traveler_fields, 'supplierTravelers'), false);
  assert.equal(booking.supplier_confirmation, undefined);
});

test('a separate worker can capture the checkout intent before Stripe metadata search indexes it', async () => {
  const { database, bookings, security } = stripeSetup();
  const quote = await quoted(bookings, hotelRequest);
  const trip = await bookings.purchase(owner, purchase(quote, { paymentToken: 'ctoken_fake_ok' }), 'stripe-cold-worker', now);
  const payments = createStripePaymentProvider({}, {
    mode: 'sandbox', settings: stripeSettings, baseUrl: fakeStripe.baseUrl,
    fetch: async (url, init) => {
      assert.notEqual(new URL(url).pathname, '/v1/payment_intents/search', 'read the persisted intent directly');
      return fakeStripe.fetch(url, init);
    },
  });
  await workerFor(database, security, payments).runOnce(new Date(now.getTime() + 10_000));
  assert.equal(database.state.bookings[0].payment_state, 'captured');
  assert.deepEqual(intentsFor(trip.id).map(intent => intent.status), ['succeeded']);
});

// RC-24H.H14. A resolved SDK promise can still be an incomplete,
// contradictory or unrelated result. Exercise the actual order worker.
test('a supplier acceptance cannot produce a receipt until the exact capture is proven', async () => {
  for (const [label, mutate] of [
    ['empty', () => null],
    ['incomplete', intent => ({...intent, status:'authorized'})],
    ['another booking', intent => ({...intent, bookingId:'other'})],
    ['another intent', intent => ({...intent, providerRef:'different'})],
    ['different amount', intent => ({...intent, amountMinor: intent.amountMinor - 1})],
    ['different currency', intent => ({...intent, currency:'EUR'})],
  ]) {
    const db = memoryDatabase(), security = securityDouble();
    const { payments, calls } = recordingPayments(db, {
      async capture(request, context, adapter) {
        return mutate(await adapter.capture(request, context));
      },
    });
    const bookings = bookingsService(db, security, localConfig(secret), { payments });
    const quote = await quoted(bookings, hotelRequest);
    const first = await bookings.purchase(owner, purchase(quote), 'capture-reconcile', now);
    const worker = workerFor(db,security,payments);
    await worker.runOnce(now);
    const before = await bookings.trip(owner,first.id);
    assert.deepEqual([before.status,before.supplierStatus,before.paymentStatus],
      ['pending','accepted','authorized'],label);
    assert.equal(before.supplierReferences,undefined,label);
    const [job] = db.state.outbox;
    assert.equal(job.status,'pending',label);
    assert.equal(job.attempts,1,label);
    assert.equal((await bookings.purchase(owner,purchase(quote),'capture-reconcile',now)).id,first.id);
    await worker.runOnce(job.run_after);
    const final = await bookings.trip(owner,first.id);
    assert.deepEqual([final.status,final.paymentStatus,final.supplierStatus], ['confirmed','captured','accepted'],label);
    assert.equal(calls.filter(c=>c.name==='capture').length,1,'a settled lookup must never be captured twice');
    assert.equal(db.state.bookings.length,1);
  }
});

test('a foreign or unidentified supplier result cannot be charged', async () => {
  for (const makeOrder of [() => undefined, () => ({bookingId:'other',providerRef:'other-order',status:'accepted'}),
    ({bookingId}) => ({bookingId, status:'accepted'})]) {
    const db = memoryDatabase(), security = securityDouble();
    const { payments, calls } = recordingPayments(db);
    const bookings = bookingsService(db, security, localConfig(secret), { payments });
    const quote = await quoted(bookings, hotelRequest);
    const first = await bookings.purchase(owner, purchase(quote), 'order-binding', now);
    const travel = { lookup: async () => null, create: async request=>makeOrder(request) };
    const worker = orderWorker(db,security,{config:localConfig(secret),travel,payments,logger:{warn(){}}});
    await worker.runOnce(now);
    assert.equal((await bookings.trip(owner,first.id)).status,'pending');
    assert.equal(calls.filter(c=>c.name==='capture'||c.name==='void').length,0);
    assert.equal(db.state.outbox[0].attempts,1);
  }
});

test('an unindexed authorization with a lost response reuses the exact card key on the cold worker', async () => {
  for (const paymentToken of ['pm_fake_visa', 'ctoken_fake_ok']) {
    const database = memoryDatabase(), security = securityDouble(), keys = [];
    const config = { ...localConfig(secret), providers: { payments: 'stripe' } };
    const fresh = () => createStripePaymentProvider({}, {
      mode:'sandbox', settings:stripeSettings, baseUrl:fakeStripe.baseUrl, fetch:fakeStripe.fetch,
    });
    const first = fresh(), cold = fresh();
    const bookings = bookingsService(database, security, config, { payments:{
      ...first,
      async authorize(request, context) {
        keys.push(request.idempotencyKey);
        await first.authorize(request, context);
        throw new ProviderUncertainError({provider:'stripe', operation:'authorize'});
      },
    } });
    const quote = await quoted(bookings, hotelRequest);
    const trip = await bookings.purchase(owner, purchase(quote, { paymentToken }), 'lost-auth-' + paymentToken, now);
    assert.equal(trip.paymentStatus, 'not_started');
    assert.equal(intentsFor(trip.id).length, 1);
    const worker = orderWorker(database, security, { config, payments:{
      ...cold,
      async lookup() { return null; }, // indexing delay after restart
      async authorize(request, context) {
        keys.push(request.idempotencyKey);
        return cold.authorize(request, context);
      },
    } });
    await worker.runOnce(now);
    assert.ok(keys[0] && keys[1] === keys[0], 'the replay must carry the original authorization key');
    assert.deepEqual(intentsFor(trip.id).map(i => i.status), ['succeeded']);
    assert.equal(database.state.bookings[0].payment_state, 'captured');
  }
});

test('checkout rejects unrelated authorizations and never forwards a mismatched step-up secret', async () => {
  for (const mutation of [
    {status:'authorized', bookingId:'other'},
    {status:'authorized', providerRef:''},
    {status:'action_required', bookingId:'other'},
    {status:'action_required', amountMinor:1},
    {status:'action_required', currency:'EUR'},
    {status:'action_required', providerRef:'pi_different'},
  ]) {
    const database = memoryDatabase(), security = securityDouble();
    const config = { ...localConfig(secret), providers: { payments: 'stripe' } };
    const payments = {
      async verifyPaymentMethod() { return { status:'usable' }; },
      async authorize(request) {
        return { ...request, providerRef:'pi_test', clientSecret:'pi_test_secret_synthetic', ...mutation };
      },
      async void() { return null; },
    };
    const bookings = bookingsService(database, security, config, { payments });
    const quote = await quoted(bookings, hotelRequest);
    await assert.rejects(bookings.purchase(owner, purchase(quote, { paymentToken:'pm_fake_visa' }), 'bound-challenge', now),
      error => error.code === 'PROVIDER_UNAVAILABLE' && !error.details?.clientSecret);
    assert.equal(database.state.bookings.length, 0);
    assert.equal(database.state.outbox.length, 0);
  }
});
