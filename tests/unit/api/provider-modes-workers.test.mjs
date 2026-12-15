// Reconciliation and audit delivery per provider mode, without PostgreSQL. Mock mode keeps today's SQL over the
// synthetic ledgers and sink; sandbox and live reconcile through the adapters' lookups by DJL reference and never
// read a mock_* table; production delivers no audit to the synthetic sink (no audit sink is chosen yet).
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { auditSinkFor, deliverAuditBatch, syntheticAuditSink, unconfiguredAuditSink } from '../../../services/api/src/workers/audit-delivery.mjs';
import { countReconciliationDrift, lookupDrift, noteAuditHeartbeat, operationMonitor } from '../../../services/api/src/workers/operations.mjs';
import { stubProviders } from '../support/stub-providers.mjs';

const ids = Array.from({ length: 6 }, (_, index) => `00000000-0000-4000-8000-00000000000${index + 1}`);
const refundIds = Array.from({ length: 4 }, (_, index) => `10000000-0000-4000-8000-00000000000${index + 1}`);

function fakeDatabase({ bookings = [], refunds = [] } = {}) {
  const statements = [];
  const query = async (sql, values) => {
    statements.push(sql.replace(/\s+/g, ' ').trim());
    if (/FROM travel_bookings b ORDER BY/.test(sql)) return { rows: bookings.slice(0, values[0]), rowCount: bookings.length };
    if (/FROM travel_refunds r ORDER BY/.test(sql)) return { rows: refunds.slice(0, values[0]), rowCount: refunds.length };
    if (/AS aging_orders/.test(sql)) {
      return { rows: [{ aging_orders: 0, aging_refunds: 0, expiring_holds: 0, retries_exhausted: 0, recent_denials: 0 }], rowCount: 1 };
    }
    if (/mock_supplier_orders/.test(sql)) return { rows: [{ mismatches: 7 }], rowCount: 1 };
    if (/sec_audit_outbox o/.test(sql) && /SELECT/.test(sql)) return { rows: [{ event_id: 1, event: {} }], rowCount: 1 };
    return { rows: [], rowCount: 0 };
  };
  return { statements, query, connect: async () => ({ query, release() {} }) };
}

const booking = (id, overrides = {}) => ({ id, status: 'confirmed', supplier_state: 'accepted', payment_state: 'captured', total_minor: 11_300,
  currency: 'CAD', fulfill_open: false, ...overrides });

test('mock mode (or no providers) keeps the synthetic ledger SQL', async () => {
  const database = fakeDatabase();
  assert.equal(await countReconciliationDrift(database), 7);
  assert.equal(await countReconciliationDrift(database, { providers: stubProviders(), modes: { travel: 'mock', payments: 'mock' } }), 7);
  assert.ok(database.statements.every(sql => sql.includes('mock_supplier_orders')));
});

test('sandbox and live count drift from provider lookups with the same rules, and never read mock_* tables', async () => {
  const { seen, liveAdapters } = stubProviders();
  const providers = { travel: liveAdapters.travel['stub-travel']({}, { settings: {} }), payments: liveAdapters.payments['stub-pay']({}, { settings: {} }) };
  const intent = (bookingId, overrides = {}) => ({ bookingId, providerRef: 'pi', amountMinor: 11_300, currency: 'CAD', status: 'captured', ...overrides });
  // 0: settled and matching. 1: confirmed but the supplier has no order. 2: captured amount differs.
  // 3: cancelled at DJL, still accepted at the supplier. 4: supplier accepted, DJL pending, no fulfil job open.
  // 5: same as 4 but a fulfil job is open (not drift).
  for (const id of ids) seen.orders.set(id, { bookingId: id, providerRef: 'o', status: 'accepted' });
  seen.orders.delete(ids[1]);
  for (const id of ids.slice(0, 4)) seen.intents.set(id, intent(id));
  seen.intents.set(ids[2], intent(ids[2], { amountMinor: 9_999 }));
  const bookings = [
    booking(ids[0]), booking(ids[1]), booking(ids[2]), booking(ids[3], { status: 'cancelled', payment_state: 'refunded' }),
    booking(ids[4], { status: 'pending', supplier_state: 'unknown', payment_state: 'authorized' }),
    booking(ids[5], { status: 'pending', supplier_state: 'unknown', payment_state: 'authorized', fulfill_open: true }),
  ];
  // Refunds: 0 settled and matching; 1 settled but the processor has none; 2 rejected at DJL yet paid; 3 pending, paid, no job.
  const refund = (id, status, overrides = {}) => ({ id, booking_id: ids[0], status, amount_minor: 1_000, currency: 'CAD', job_open: false, ...overrides });
  for (const id of [refundIds[0], refundIds[2], refundIds[3]]) seen.refunds.set(id, { refundId: id, bookingId: ids[0], amountMinor: 1_000, currency: 'CAD' });
  const refunds = [refund(refundIds[0], 'settled'), refund(refundIds[1], 'settled'), refund(refundIds[2], 'rejected'), refund(refundIds[3], 'pending')];
  const database = fakeDatabase({ bookings, refunds });
  // Booking 3 is cancelled with an accepted order (drift) and refunded with a captured intent of the right amount (fine).
  assert.deepEqual(await lookupDrift(database, providers), { mismatches: 4 + 3, unavailable: 0, checked: 10 });
  assert.equal(await countReconciliationDrift(database, { providers, modes: { travel: 'sandbox', payments: 'live' } }), 7);
  assert.ok(database.statements.every(sql => !/mock_/.test(sql)), 'no synthetic table is read');
  assert.ok(seen.calls.some(call => call.operation === 'lookupRefund'));
  // The drift pass makes the same refund lookup as the order worker: by refund id and its booking id (Stripe lists
  // refunds per payment, so it cannot find one without the booking).
  const refundLookups = seen.calls.filter(call => call.operation === 'lookupRefund');
  assert.equal(refundLookups.length, 2 * refunds.length, "one lookup per refund in each of the two passes above");
  for (const call of refundLookups) assert.equal(call.input.bookingId, ids[0]);
});

test('a failed lookup is not drift; it is counted as unavailable', async () => {
  const { liveAdapters } = stubProviders({ failLookups: true });
  const providers = { travel: liveAdapters.travel['stub-travel']({}, { settings: {} }), payments: liveAdapters.payments['stub-pay']({}, { settings: {} }) };
  const database = fakeDatabase({ bookings: [booking(ids[0]), booking(ids[1])] });
  assert.deepEqual(await lookupDrift(database, providers), { mismatches: 0, unavailable: 2, checked: 2 });
});

test('the monitor runs the lookup pass at most once per interval in sandbox and live, and every tick in mock mode', async () => {
  const { seen, liveAdapters } = stubProviders();
  const providers = { travel: liveAdapters.travel['stub-travel']({}, { settings: {} }), payments: liveAdapters.payments['stub-pay']({}, { settings: {} }) };
  const database = fakeDatabase({ bookings: [booking(ids[0])] });
  const logs = [];
  const monitor = operationMonitor(database, { warn: line => logs.push(JSON.parse(line)) },
    { providers, modes: { travel: 'sandbox', payments: 'mock' }, lookupIntervalMs: 60_000 });
  const start = new Date('2027-01-10T12:00:00Z');
  await monitor(start);
  await monitor(new Date(start.getTime() + 15_000));
  assert.equal(seen.calls.filter(call => call.operation === 'lookup' && call.port === 'travel').length, 1);
  await monitor(new Date(start.getTime() + 61_000));
  assert.equal(seen.calls.filter(call => call.operation === 'lookup' && call.port === 'travel').length, 2);
  assert.ok(logs.some(signal => signal.code === 'RECONCILIATION_DRIFT' && signal.count === 1), 'booking 0 has no supplier order: drift');
  assert.ok(database.statements.every(sql => !/mock_supplier_orders|mock_payment/.test(sql)));
  const mock = fakeDatabase();
  await operationMonitor(mock, { warn() {} }, { providers, modes: { travel: 'mock', payments: 'mock' } })(start);
  assert.ok(mock.statements.some(sql => sql.includes('mock_supplier_orders')), 'mock mode keeps the synthetic drift SQL');
});

test('audit delivery: the synthetic sink locally, the unconfigured sink elsewhere (fails closed)', async () => {
  assert.equal(auditSinkFor({ environment: 'local' }, {}).id, 'mock');
  assert.equal(auditSinkFor({ environment: 'production' }, {}), unconfiguredAuditSink);
  assert.equal(auditSinkFor(undefined, {}), unconfiguredAuditSink);
  const database = fakeDatabase();
  assert.equal(await deliverAuditBatch(database, unconfiguredAuditSink), 0);
  assert.ok(!database.statements.some(sql => sql.startsWith('DELETE FROM sec_audit_outbox')), 'undelivered events stay queued');
  assert.ok(!database.statements.some(sql => /mock_audit/.test(sql)));
  assert.equal(await noteAuditHeartbeat(database, new Date(), unconfiguredAuditSink), false);
  assert.ok(!database.statements.some(sql => /mock_operation_markers/.test(sql)), 'no heartbeat is written');
  // The synthetic sink keeps the original statements.
  const local = fakeDatabase();
  await deliverAuditBatch(local, syntheticAuditSink(local));
  assert.ok(local.statements.some(sql => sql.startsWith('SELECT available FROM mock_audit_sink_state WHERE singleton FOR SHARE')));
  const available = { id: 'other', available: async () => true };
  assert.equal(await noteAuditHeartbeat(local, new Date(), available), true);
});
