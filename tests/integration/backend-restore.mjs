import assert from 'node:assert/strict';
import { createHash, randomBytes, randomUUID } from 'node:crypto';
import { access, mkdir, readFile, rm, writeFile } from 'node:fs/promises';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { getOffer } from '../../services/api/src/integrations/travel/mock.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { acceptWebhook, webhookSignature } from '../../services/api/src/workers/inbox.mjs';
import { deliverAuditBatch } from '../../services/api/src/workers/audit-delivery.mjs';
import { retainSyntheticData } from '../../services/api/src/workers/retention.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { backupSyntheticDatabase, restoreSyntheticDatabase } from '../../infra/local/backend-backup.mjs';
import { assertRestoreReady, noteAuditHeartbeat, operationMonitor, operationSignals } from '../../services/api/src/workers/operations.mjs';

// Quotes carry explicit travel dates (hotels also an end date), taken from each offer's sample dates: browsing defaults
// dated from a pinned request clock that reproduces the former fixed samples (stays 2027-02-06, departures 2027-02-07).
const sampleClock = offerId => ({ now: new Date(offerId.startsWith('flight') ? '2027-01-03T12:00:00Z' : '2027-01-02T12:00:00Z') });
function quoteRequest(offerId) {
  const { startDate, endDate } = getOffer(offerId, {}, sampleClock(offerId)).details;
  return { offerId, startDate, ...(endDate ? { endDate } : {}) };
}

function target(value, prefix) {
  const profile = mockConfig({ ...process.env, DATABASE_URL: value });
  const url = new URL(profile.databaseUrl);
  if (!url.pathname.startsWith('/' + prefix + '_')) throw new Error('Expected a fresh isolated database.');
  return url;
}

const sourceUrl = target(process.env.DJL_BACKEND_TEST_DATABASE_URL, 'djl_mock_backend');
const restoreUrl = target(process.env.DJL_BACKEND_RESTORE_DATABASE_URL, 'djl_mock_restore');
const source = openDatabase(sourceUrl.toString());
const restored = openDatabase(restoreUrl.toString());
const clock = new Date('2026-12-04T12:00:00Z');
const canary = 'Recovery Test Canary';
const key = randomBytes(32);
const artifact = new URL('../../artifacts/local/backend-restore-test-' + randomUUID() + '.dump.enc', import.meta.url);
const tampered = new URL(artifact.href + '.tampered');

try {
  await migrate(source);
  const destinationState = await restored.query("SELECT to_regclass('sec_people') AS existing");
  assert.equal(destinationState.rows[0].existing, null);
  // The drill replays a historical timeline. The service rechecks its clock
  // after supplier calls as well as at request time. Both must use the same
  // fixture instant even when this test runs months later.
  const config = { ...mockConfig({ ...process.env, DATABASE_URL: sourceUrl.toString() }), now: () => new Date(clock) };
  const bookings = bookingsService(source, security, config);
  const tripQuote = await bookings.quote('traveler_A', quoteRequest('hotel-timeout'), clock);
  assert.equal(Date.parse(tripQuote.expiresAt), clock.getTime() + 15 * 60_000);
  const trip = await bookings.purchase('traveler_A', {
    quoteId: tripQuote.id, acceptedTotalMinor: tripQuote.totalMinor, paymentToken: 'tok_mock_success', passengerName: canary,
  }, 'restore-drill-intent', clock);
  const account = { name: security.encryptField({ recordId: 'traveler_A', field: 'name', value: canary }) };
  await source.query('INSERT INTO sec_accounts(alias,fields) VALUES($1,$2)', ['traveler_A', account]);
  await orderWorker(source, security, { config }).runOnce(clock);
  assert.equal((await bookings.trip('traveler_A', trip.id)).supplierStatus, 'unknown');

  const formerToken = randomBytes(32).toString('hex');
  const formerDigest = createHash('sha256').update(formerToken).digest();
  await source.query(`INSERT INTO sec_sessions
    (digest,alias,audience,person_version,created_at,last_seen,authentication_method)
    VALUES($1,'support','staff',1,$2,$2,'staff_passkey')`, [formerDigest, clock]);
  await security.authenticate({
    request: { headers: { authorization: 'Bearer ' + formerToken } }, database: source, audience: 'staff', now: clock,
  });
  await mkdir(new URL('../../artifacts/local/', import.meta.url), { recursive: true });
  const backup = await backupSyntheticDatabase({ databaseUrl: sourceUrl.toString(), file: artifact, key });
  assert.ok(backup.bytes > 0);
  const encrypted = await readFile(artifact);
  assert.equal(encrypted.includes(Buffer.from(canary)), false);
  encrypted[encrypted.length - 1] ^= 255;
  await writeFile(tampered, encrypted, { mode: 0o600, flag: 'wx' });
  await assert.rejects(restoreSyntheticDatabase({
    sourceUrl: sourceUrl.toString(), targetUrl: restoreUrl.toString(), file: tampered, key, now: clock,
  }));
  await assert.rejects(assertRestoreReady(restored, restoreUrl), /Complete isolated restore/);
  const auditBoundary = new Date(clock.getTime() + 1);
  const replayClock = new Date(clock.getTime() + 3000);
  await transaction(source, async connection => {
    await connection.query('DELETE FROM sec_accounts WHERE alias=$1', ['traveler_A']);
    await connection.query("UPDATE sec_people SET active=false,role='unassigned',version=2 WHERE alias='support'");
    await connection.query("UPDATE sec_cases SET assignee='support_peer',version=version+1 WHERE booking_id=$1", [trip.id]);
    await security.writeAudit(connection, {
      actorId: 'traveler_A', role: 'traveler', action: 'profile_consent', objectId: 'traveler_A',
      reasonCode: 'erase', outcome: 'allow', now: auditBoundary,
    });
  });
  const callback = { id: randomUUID(), bookingId: trip.id, kind: 'booking_updated', occurredAt: replayClock.toISOString() };
  const raw = Buffer.from(JSON.stringify(callback));
  await acceptWebhook(source, {
    source: 'travel', body: callback, raw, secret: config.webhookSecret,
    signature: webhookSignature(config.webhookSecret, 'travel', raw), now: replayClock,
  });
  const result = await restoreSyntheticDatabase({
    sourceUrl: sourceUrl.toString(), targetUrl: restoreUrl.toString(), file: artifact, key, now: replayClock,
  });
  assert.equal(result.ready, true);
  assert.equal(result.reconciliationDrift, 0);
  assert.equal(result.erasureEntries, 1);
  assert.equal(result.replayedInbox, 1);
  await assertRestoreReady(restored, restoreUrl);
  assert.deepEqual((await restored.query("SELECT active,role,version FROM sec_people WHERE alias='support'")).rows[0],
    { active: false, role: 'unassigned', version: 2 });
  assert.equal((await restored.query("SELECT assignee FROM sec_cases WHERE booking_id=$1", [trip.id])).rows[0].assignee, 'support_peer');
  assert.equal((await restored.query('SELECT 1 FROM sec_sessions')).rowCount, 0);
  await assert.rejects(security.authenticate({
    request: { headers: { authorization: 'Bearer ' + formerToken } }, database: restored, audience: 'staff', now: replayClock,
  }), { code: 'SESSION_UNAVAILABLE' });
  const restoredService = bookingsService(restored, security, config);
  const receipt = await restoredService.trip('traveler_A', trip.id);
  assert.equal(receipt.status, 'confirmed');
  assert.equal(receipt.paymentStatus, 'captured');
  assert.equal(receipt.details.passengerName, canary);
  assert.equal((await restored.query('SELECT 1 FROM sec_accounts WHERE alias=$1', ['traveler_A'])).rowCount, 0);
  assert.equal((await restored.query('SELECT 1 FROM mock_supplier_orders WHERE booking_id=$1', [trip.id])).rowCount, 1);
  assert.equal((await restored.query("SELECT 1 FROM mock_payment_intents WHERE booking_id=$1 AND status='captured'", [trip.id])).rowCount, 1);
  assert.equal((await restored.query('SELECT 1 FROM travel_inbox WHERE id=$1 AND processed_at IS NOT NULL', [callback.id])).rowCount, 1);
  await restored.query('UPDATE mock_audit_sink_state SET available=false');
  assert.equal(await noteAuditHeartbeat(restored, replayClock), false);
  const archivedAlready = (await restored.query('SELECT count(*)::int AS n FROM mock_audit_archive')).rows[0].n;
  await security.writeAudit(restored, {
    actorId: 'local_worker', role: 'service', action: 'operation_review', objectId: trip.id,
    reasonCode: 'synthetic_recovery', outcome: 'allow', now: replayClock,
  });
  const pending=Number((await restored.query('SELECT count(*) AS n FROM sec_audit_outbox')).rows[0].n);
  assert.ok(pending>0);
  assert.equal(await deliverAuditBatch(restored),0);
  await restored.query('UPDATE mock_audit_sink_state SET available=true');
  while(await deliverAuditBatch(restored)) {}
  const archived=Number((await restored.query('SELECT count(*) AS n FROM mock_audit_archive')).rows[0].n);
  assert.equal(archived, archivedAlready + pending);
  // Model loss of the acknowledgement after downstream persistence.
  await restored.query('INSERT INTO sec_audit_outbox SELECT event_id FROM mock_audit_archive LIMIT 1');
  assert.equal(await deliverAuditBatch(restored),1);
  assert.equal(Number((await restored.query('SELECT count(*) AS n FROM mock_audit_archive')).rows[0].n),archived);
  await assert.rejects(restored.query('DELETE FROM mock_audit_archive'),/append_only/);
  const future = new Date('2028-01-01T00:00:00Z');
  await restored.query("INSERT INTO sec_legal_holds VALUES ('traveler_A',$1)",[new Date('2028-02-01T00:00:00Z')]);
  assert.equal((await retainSyntheticData(restored,future)).bookings,0);
  assert.equal((await retainSyntheticData(restored,new Date('2028-03-01T00:00:00Z'))).bookings,1);
  assert.equal((await restoredService.trip('traveler_A',trip.id)).details.passengerName,undefined);
  const monitorClock = new Date('2026-12-04T12:12:00Z');
  const revisedQuote = await restoredService.quote('traveler_A', quoteRequest('flight-risk'), clock);
  const held = await restoredService.purchase('traveler_A', {
    quoteId: revisedQuote.id, acceptedTotalMinor: revisedQuote.totalMinor, paymentToken: 'tok_mock_success',
  }, 'ops-hold-monitor-fixture', clock);
  assert.equal(held.status, 'held');
  await restored.query("UPDATE travel_bookings SET status='pending' WHERE id=$1", [trip.id]);
  await restored.query('UPDATE mock_payment_intents SET amount_minor=amount_minor+1 WHERE booking_id=$1', [trip.id]);
  await restored.query("UPDATE travel_outbox SET status='review' WHERE booking_id=$1", [trip.id]);
  await restored.query(`INSERT INTO travel_refunds(id,booking_id,source,status,amount_minor,currency,beneficiary,created_at)
    VALUES($1,$2,'compensation','review',100,'USD','original_tender',$3)`, [randomUUID(), trip.id, clock]);
  await restored.query("DELETE FROM mock_operation_markers WHERE kind IN ('audit_heartbeat','backup_completed')");
  for (let index = 0; index < 8; index++) {
    await security.writeAudit(restored, {
      actorId: 'local_worker', role: 'service', action: 'operation_review', objectId: trip.id,
      reasonCode: 'SESSION_UNAVAILABLE', outcome: 'deny', now: monitorClock,
    });
  }
  const signalCodes = new Set((await operationSignals(restored, monitorClock, { DJL_MOCK_KEY: '' })).map(signal => signal.code));
  assert.deepEqual(signalCodes, new Set([
    'ORDERS_AGING', 'REFUNDS_AGING', 'HOLDS_NEAR_EXPIRY', 'RECONCILIATION_DRIFT', 'OPERATIONS_NEED_REVIEW',
    'AUDIT_HEARTBEAT_MISSING', 'DENIED_ACCESS_SPIKE', 'WRAPPING_KEY_UNAVAILABLE', 'BACKUP_LAGGING',
  ]));
  const monitorLog = [];
  const monitor = operationMonitor(restored, { warn: message => monitorLog.push(JSON.parse(message)) });
  await monitor(monitorClock);
  const emitted = monitorLog.length;
  assert.ok(emitted > 0);
  await monitor(new Date(monitorClock.getTime() + 15_000));
  assert.equal(monitorLog.length, emitted);
  assert.ok(monitorLog.every(signal => Object.keys(signal).join(',') === 'code,count'));
  assert.ok(!JSON.stringify(monitorLog).includes(canary));
  console.log(JSON.stringify({
    code: 'ISOLATED_RESTORE_VERIFIED', ...result, syntheticSnapshotToLatestReplayedMs: replayClock - clock,
    legalHoldAndExpiry: true, auditDeliveryAfterOutage: archived,
    revocationPreserved: true, sessionsInvalidated: true, tamperedBackupRejected: true, monitorSignalsVerified: signalCodes.size,
  }));
} finally {
  key.fill(0);
  await source.end();
  await restored.end();
  // The encrypted dump and its tampered copy are synthetic and only needed during this run: remove both, pass or fail,
  // so artifacts/local does not collect backend-restore-test-*.dump.enc files.
  for (const file of [artifact, tampered]) await rm(file, { force: true });
  for (const file of [artifact, tampered]) {
    const left = await access(file).then(() => true, () => false);
    if (left) throw new Error('backend-restore left a synthetic dump behind');
  }
}
