// Bounded queue growth for QA runs on the shared local stack.
//
// A run that books the risk_hold fixture leaves a held booking in the seeded risk queue, and nothing but a risk
// decision ever moves it. The same goes for a purchase the API held for velocity (high_velocity, security/core.mjs
// evaluateRisk), which a busy car run can trigger on its own account. These helpers make that decision for the run's
// own holds through the same domain transition a risk analyst's "decline" uses (bookings service resolveRisk), inside
// one transaction per booking, with an audit row (actor local_operator, action fixture_qa_cleanup, reason
// fixture_qa_cleanup: the same action and reason as the one-shot sweep in lib/qa-hold-sweep.mjs, both on the API's
// audit allowlist), so every QA cleanup decision is found under one reason.
//
// Traveler runs (cars.mjs, declineRunHolds and cleanupRunHolds) only ever touch:
//   - bookings owned by the run's own fresh traveler account (never a seeded or qa staff traveler),
//   - on the risk_hold fixture, or held for high_velocity (PM decision 52), still held, and not a seeded demo fixture.
// qa staff runs (qa-staff.mjs teardown, used by staff-live, staff-cars and a11y --staff; declineStaffRunHolds) only
// ever touch the held flight risk_hold (PM decision 52) and car risk_hold (PM decision 65) bookings of their own
// qa_<run>_traveler.
// Anything else is skipped with a reason and left alone. Seeded travelers (traveler_A, traveler_B) are refused outright.

import { qaAlias } from './qa-aliases.mjs';

const SEEDED_OWNERS = new Set(['traveler_A', 'traveler_B']);
export const CLEANUP_ACTION = 'fixture_qa_cleanup';
export const CLEANUP_REASON = 'fixture_qa_cleanup';
export const VELOCITY_REASON = 'high_velocity';
const UUID = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i;

// The risk reason a purchase was held for: the purchase audit row (bookings service purchase(), writeAudit) is the only
// place the API records it. Read under the booking's row lock.
export const HOLD_REASON_SQL = `SELECT reason_code FROM sec_audit
  WHERE action='booking_purchase' AND object_id=$1 AND outcome='hold' ORDER BY id LIMIT 1`;

// The car bookings of one traveler that the API held for velocity (PM decision 52), still held.
export const VELOCITY_HOLDS_SQL = `SELECT b.id::text AS id FROM travel_bookings b
  WHERE b.owner_id=$1 AND b.kind='car' AND b.status='held' AND EXISTS (SELECT 1 FROM sec_audit a
    WHERE a.action='booking_purchase' AND a.object_id=b.id::text AND a.reason_code='high_velocity' AND a.outcome='hold')
  ORDER BY b.created_at, b.id`;

// The held flight risk_hold (PM decision 52) and car risk_hold (PM decision 65) bookings of one qa staff run's traveler.
export const STAFF_RUN_HOLDS_SQL = `SELECT id::text AS id FROM travel_bookings
  WHERE owner_id=$1 AND kind IN ('flight','car') AND scenario='risk_hold' AND status='held' ORDER BY created_at, id`;

// The kinds of a qa staff run's own risk_hold booking its teardown declines.
export const STAFF_RUN_KINDS = Object.freeze(['flight', 'car']);

/** Pure: may a traveler run's cleanup act on an owner at all? */
export function cleanableOwner(ownerId) {
  return typeof ownerId === 'string' && ownerId.length > 0 && !SEEDED_OWNERS.has(ownerId) && !/^qa_/.test(ownerId);
}

/** Pure: why a locked booking row may not be declined by this traveler run, or null when it may. */
export function holdRefusal(row, { ownerId, seeded, holdReason }) {
  if (!row) return 'not found';
  if (row.owner_id !== ownerId) return 'owned by another traveler';
  if (seeded) return 'seeded demo fixture';
  const velocity = holdReason === VELOCITY_REASON && row.kind === 'car';
  if (row.scenario !== 'risk_hold' && !velocity) return 'not the risk_hold fixture';
  if (row.status !== 'held') return 'already resolved (' + row.status + ')';
  return null;
}

/** Pure: why a locked booking row may not be declined by a qa staff run's teardown, or null when it may. */
export function staffHoldRefusal(row, { ownerId, seeded }) {
  if (!row) return 'not found';
  if (row.owner_id !== ownerId) return 'owned by another traveler';
  if (seeded) return 'seeded demo fixture';
  if (!STAFF_RUN_KINDS.includes(row.kind) || row.scenario !== 'risk_hold') return 'not a flight or car risk_hold';
  if (row.status !== 'held') return 'already resolved (' + row.status + ')';
  return null;
}

/** Whether a booking is a seeded demo fixture. A database the seed never ran on has no fixture table, so none is. */
async function seededFixture(c, id) {
  const { rows: [table] } = await c.query("SELECT to_regclass('public.local_demo_fixtures') IS NOT NULL AS present");
  return table?.present ? (await c.query('SELECT 1 FROM local_demo_fixtures WHERE booking_id=$1', [id])).rowCount > 0 : false;
}

/**
 * One booking, under its row lock: refuse it with a reason, or decline it through resolveRisk and audit it. With
 * `withKind` the result names the locked row's kind (a qa staff teardown counts its declines per kind).
 */
async function declineOne({ db, transaction, service, writeAudit, id, now, refusal, withKind = false }) {
  return transaction(db, async c => {
    const { rows: [row] } = await c.query('SELECT id, owner_id, kind, scenario, status, version FROM travel_bookings WHERE id=$1 FOR UPDATE', [id]);
    const seeded = row ? await seededFixture(c, id) : false;
    // The risk reason is read only where it decides anything: a booking off the risk_hold fixture.
    const holdReason = row && row.scenario !== 'risk_hold' ? (await c.query(HOLD_REASON_SQL, [id])).rows[0]?.reason_code ?? null : null;
    const reason = refusal(row, { seeded, holdReason });
    const kind = withKind && row ? { kind: row.kind } : {};
    if (reason) return { outcome: 'skipped', reason, ...kind };
    const changed = await service.resolveRisk(c, { bookingId: id, version: row.version, decision: 'decline', now });
    await writeAudit(c, { actorId: 'local_operator', role: 'service', action: CLEANUP_ACTION, objectId: id,
      reasonCode: CLEANUP_REASON, outcome: 'allow', now, details: { decision: 'decline' } });
    return { outcome: changed?.status ?? 'declined', ...kind, ...(holdReason === VELOCITY_REASON ? { velocity: true } : {}) };
  });
}

/**
 * Decline the run's held risk_hold and high_velocity car bookings. `transaction(db, fn)` and `writeAudit(c, entry)`
 * are the API's own helpers; `service` is a bookings service (resolveRisk). Returns one { id, outcome, reason? } per id.
 */
export async function declineRunHolds({ db, transaction, service, writeAudit, ids, ownerId, now = new Date() }) {
  if (!cleanableOwner(ownerId)) throw new Error('Refusing to clean up bookings of a seeded or qa staff traveler.');
  const results = [];
  for (const id of new Set(ids)) {
    if (!UUID.test(String(id))) { results.push({ id: String(id).slice(0, 8), outcome: 'skipped', reason: 'not a trip id' }); continue; }
    const result = await declineOne({ db, transaction, service, writeAudit, id, now,
      refusal: (row, facts) => holdRefusal(row, { ownerId, ...facts }) });
    results.push({ id: id.slice(0, 8), ...result });
  }
  return results;
}

/**
 * A qa staff run's own held flight and car risk_hold bookings (`ids`, normally STAFF_RUN_HOLDS_SQL for its traveler),
 * declined like declineRunHolds does. The owner is always qa_<run>_traveler, so no other traveler's booking can be
 * reached. Each result names the booking's kind ({ id, outcome, kind, reason? }; no kind when the id was not found).
 */
export async function declineStaffRunHolds({ db, transaction, service, writeAudit, run, ids, now = new Date() }) {
  const ownerId = qaAlias(run, 'traveler');
  const results = [];
  for (const id of new Set(ids)) {
    if (!UUID.test(String(id))) { results.push({ id: String(id).slice(0, 8), outcome: 'skipped', reason: 'not a trip id' }); continue; }
    const result = await declineOne({ db, transaction, service, writeAudit, id, now, withKind: true,
      refusal: (row, facts) => staffHoldRefusal(row, { ownerId, ...facts }) });
    results.push({ id: id.slice(0, 8), ...result });
  }
  return results;
}

/**
 * The end-of-run step around declineRunHolds. It never throws: a missing stack environment (mockConfig refuses
 * to build), an unreachable database or a hold left undeclined comes back as a failed row, so the suite still
 * records it and writes its summary. `connect()` returns { db, transaction, service, writeAudit, now }; the
 * owner is read from `anchorId`, a trip this run created. With `velocity` the owner's car bookings the API held for
 * high_velocity are declined too (PM decision 52), so a run that made any trip connects even without a risk_hold.
 * Returns null when there was nothing to decline.
 */
export async function cleanupRunHolds({ holds = [], anchorId, connect, velocity = false }) {
  const ids = holds.filter(Boolean);
  if (!ids.length && !(velocity && anchorId)) return null;
  let session;
  try {
    session = await connect();
    const { rows: [owner] } = await session.db.query('SELECT owner_id FROM travel_bookings WHERE id=$1', [anchorId]);
    const ownerId = owner?.owner_id;
    let velocityIds = [];
    if (velocity && cleanableOwner(ownerId)) {
      velocityIds = (await session.db.query(VELOCITY_HOLDS_SQL, [ownerId])).rows.map(row => row.id).filter(id => !ids.includes(id));
    }
    if (!ids.length && !velocityIds.length) return null;
    const outcomes = await declineRunHolds({ ...session, ids: [...ids, ...velocityIds], ownerId });
    const left = outcomes.filter(outcome => outcome.outcome !== 'declined');
    // With `velocity`, how many of the declined holds were velocity holds (counts only, never ids).
    const counted = velocity ? { velocity: outcomes.filter(outcome => outcome.velocity && outcome.outcome === 'declined').length } : {};
    if (left.length) return { result: 'fail', count: outcomes.length, ...counted, reason: 'Holds not declined: ' + JSON.stringify(left) };
    return { result: 'pass', count: outcomes.length, ...counted };
  } catch (error) {
    return { result: 'fail', count: 0, reason: String(error?.message ?? error).split('\n')[0].slice(0, 240) };
  } finally {
    try { await session?.db?.end?.(); } catch { /* already closed */ }
  }
}
