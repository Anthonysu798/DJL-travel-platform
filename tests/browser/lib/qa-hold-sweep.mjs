// One-shot, idempotent sweep of held bookings that earlier QA runs left in the seeded risk queue.
//
// tests/browser/cars.mjs signs up a fresh traveler per run (qa-cars-<hex>@example.invalid) and, since it learned to,
// declines its own held car bookings at the end (lib/qa-cleanup.mjs). The qa staff runs (staff-live, staff-cars and
// a11y --staff, through infra/local/qa-staff.mjs) buy a held flight risk_hold as their qa_<run>_traveler (staff-cars
// adds a held car risk_hold, which its journey normally releases) and decline the ones still held at teardown (flight
// since PM decision 52, car since PM decision 65). Runs from before that, or whose teardown could not decline, left
// their holds behind. This sweep declines them once, through the same domain transition a risk analyst's "decline"
// uses (bookings service resolveRisk), one transaction per booking, each with an audit row: actor local_operator,
// action fixture_qa_cleanup, reason fixture_qa_cleanup.
//
// Four kinds of held booking are swept (PM decisions 52 and 65), each re-checked under a row lock, all at least
// `minAgeMinutes` old (a running suite owns its own fresh holds and cleans them itself), none a seeded demo fixture
// (local_demo_fixtures):
//   - car risk_hold and car high_velocity holds of a car QA run's traveler. The API never stores an email (only a
//     keyed lookup token, see services/api/src/security/travelers.mjs), so the qa-cars-* address cannot be read back.
//     The owner must be an active self-registered traveler account (sec_traveler_credentials), never a seeded traveler
//     (traveler_A, traveler_B), and have no hotel or flight booking at all: car QA travelers only ever book cars, while
//     sign-up and manual hotel or flight journeys do not. A high_velocity hold is one whose purchase audit row says
//     so (action booking_purchase, outcome hold, reason high_velocity): the API holds a purchase for velocity when its
//     owner already has 12 bookings in the last minute.
//   - flight risk_hold and car risk_hold bookings of a qa staff run's traveler (qa_<6 hex>_traveler in its own
//     organisation qa_<run>), only once that run is torn down (the alias is inactive): a run still in use, or kept
//     with --keep for a manual journey, keeps its holds. Its hotel bookings and its car or flight bookings off the
//     risk_hold fixture (a car held for velocity included) are never swept.
// Anything else is skipped with a reason and left untouched. Run it again and it finds nothing to do.

import { STAFF_RUN_KINDS, cleanableOwner, VELOCITY_REASON } from './qa-cleanup.mjs';

export const SWEEP_ACTION = 'fixture_qa_cleanup';
export const SWEEP_REASON = 'fixture_qa_cleanup';
export const DEFAULT_MIN_AGE_MINUTES = 30;
const QA_STAFF_TRAVELER = /^qa_([0-9a-f]{6})_traveler$/;

// The kinds of hold the sweep declines, as the report counts them.
export const SWEPT_KINDS = Object.freeze(['car risk_hold', 'car high_velocity', 'qa staff flight risk_hold', 'qa staff car risk_hold']);

// A qa staff run's own bookings are swept only on the risk_hold fixture and only for STAFF_RUN_KINDS (flight since PM
// decision 52, car since PM decision 65), the kinds its teardown declines too (lib/qa-cleanup.mjs).
//
// Coarse candidate list; every row is re-checked under lock by sweepRefusal before anything changes. A qa staff run's
// car risk_hold is listed by the first branch (every held car risk_hold), its flight risk_hold by the last.
export const CANDIDATES_SQL = `SELECT b.id FROM travel_bookings b
  WHERE b.status='held' AND b.created_at <= $1 AND (
    (b.kind='car' AND b.scenario='risk_hold')
    OR (b.kind='car' AND EXISTS (SELECT 1 FROM sec_audit a WHERE a.action='booking_purchase' AND a.object_id=b.id::text
      AND a.reason_code='high_velocity' AND a.outcome='hold'))
    OR (b.kind='flight' AND b.scenario='risk_hold' AND b.owner_id ~ '^qa_[0-9a-f]{6}_traveler$'))
  ORDER BY b.created_at, b.id`;

/** Pure: which swept kind a booking row would be, or null. Says nothing about whether it may be swept. */
export function sweptKind(row, facts = {}) {
  if (!row) return null;
  if (QA_STAFF_TRAVELER.test(String(row.owner_id ?? ''))) {
    return STAFF_RUN_KINDS.includes(row.kind) && row.scenario === 'risk_hold' ? `qa staff ${row.kind} risk_hold` : null;
  }
  if (row.kind !== 'car') return null;
  if (row.scenario === 'risk_hold') return 'car risk_hold';
  return facts.holdReason === VELOCITY_REASON ? 'car high_velocity' : null;
}

/** Pure: why a locked qa staff run booking may not be swept, or null when it may. */
function staffRunRefusal(row, facts, run) {
  if (!STAFF_RUN_KINDS.includes(row.kind) || row.scenario !== 'risk_hold') return 'qa staff traveler: not a flight or car risk_hold';
  if (row.status !== 'held') return 'already resolved';
  if (facts.seeded) return 'seeded demo fixture';
  const owner = facts.owner;
  if (!owner || owner.audience !== 'traveler' || owner.role !== 'traveler' || owner.org !== 'qa_' + run) return 'not a qa staff run traveler';
  if (owner.active !== false) return 'qa staff run still active';
  return null;
}

/** Pure: why this locked booking may not be swept, or null when it may. */
export function sweepRefusal(row, facts = {}, { cutoff } = {}) {
  if (!row) return 'not found';
  const staff = QA_STAFF_TRAVELER.exec(String(row.owner_id ?? ''));
  let refusal;
  if (staff) refusal = staffRunRefusal(row, facts, staff[1]);
  else {
    if (!cleanableOwner(row.owner_id)) return 'seeded or qa staff traveler';
    if (row.kind !== 'car') return 'not a car rental';
    if (row.scenario !== 'risk_hold' && facts.holdReason !== VELOCITY_REASON) return 'not the risk_hold fixture';
    if (row.status !== 'held') return 'already resolved';
    if (facts.seeded) return 'seeded demo fixture';
    const owner = facts.owner;
    if (!owner || owner.audience !== 'traveler' || owner.role !== 'traveler' || owner.active === false) return 'not a traveler account';
    if (!owner.selfRegistered) return 'not a self-registered traveler';
    if (facts.otherKinds > 0) return 'traveler also has hotel or flight bookings';
  }
  if (refusal) return refusal;
  if (!(cutoff instanceof Date) || Number.isNaN(+cutoff)) throw new Error('A cutoff instant is required.');
  if (!(new Date(row.created_at) <= cutoff)) return 'too recent';
  return null;
}

/**
 * The audit row must keep its action and reason. writeAudit stores an action or reason it does not know as
 * 'staff_request' / 'redacted', which would hide what this sweep did, so refuse to run until both are allowlisted.
 */
export function auditRefusal({ isAuditAction, isAuditReason } = {}) {
  const missing = [];
  if (typeof isAuditAction !== 'function' || !isAuditAction(SWEEP_ACTION)) missing.push('action ' + SWEEP_ACTION);
  if (typeof isAuditReason !== 'function' || !isAuditReason(SWEEP_REASON)) missing.push('reason ' + SWEEP_REASON);
  return missing.length ? 'The API audit allowlist does not accept ' + missing.join(' and ') +
    ' (services/api/src/security/core.mjs auditActions and auditReasons); nothing was changed.' : null;
}

async function lockedFacts(c, id) {
  const { rows: [row] } = await c.query(
    'SELECT id, owner_id, kind, scenario, status, version, created_at FROM travel_bookings WHERE id=$1 FOR UPDATE', [id]);
  if (!row) return { row: null, facts: {} };
  const { rows: [fixtures] } = await c.query("SELECT to_regclass('public.local_demo_fixtures') IS NOT NULL AS present");
  const seeded = fixtures?.present
    ? (await c.query('SELECT 1 FROM local_demo_fixtures WHERE booking_id=$1', [id])).rowCount > 0 : false;
  const { rows: [owner] } = await c.query(
    `SELECT p.audience, p.role, p.active, p.org, (k.alias IS NOT NULL) AS self_registered
       FROM sec_people p LEFT JOIN sec_traveler_credentials k ON k.alias=p.alias WHERE p.alias=$1`, [row.owner_id]);
  const { rows: [other] } = await c.query(
    "SELECT count(*)::int AS n FROM travel_bookings WHERE owner_id=$1 AND kind<>'car'", [row.owner_id]);
  // The risk reason is read only where it decides anything: a car booking off the risk_hold fixture.
  const holdReason = row.kind === 'car' && row.scenario !== 'risk_hold'
    ? (await c.query(`SELECT reason_code FROM sec_audit WHERE action='booking_purchase' AND object_id=$1 AND outcome='hold'
        ORDER BY id LIMIT 1`, [String(row.id)])).rows[0]?.reason_code ?? null
    : null;
  return { row, facts: { seeded, otherKinds: other?.n ?? 0, holdReason,
    owner: owner ? { audience: owner.audience, role: owner.role, active: owner.active, org: owner.org, selfRegistered: owner.self_registered } : null } };
}

/**
 * Decline every eligible held booking an earlier QA run left behind (see the top of this file).
 * `transaction(db, fn)` and `writeAudit(c, entry)` are the API's own helpers, `service` a bookings service
 * (resolveRisk), `audit` exposes isAuditAction/isAuditReason. With dryRun nothing changes; the counts say what would.
 * Returns counts only: { candidates, declined, wouldDecline, skipped, failed, kinds: {kind: count}, reasons: {reason:
 * count}, errors: {code: count} }, where kinds counts the declined (or, in a dry run, would-be declined) holds by kind.
 */
export async function sweepQaHolds({ db, transaction, service, writeAudit, audit, now = new Date(),
  minAgeMinutes = DEFAULT_MIN_AGE_MINUTES, dryRun = false }) {
  if (!Number.isInteger(minAgeMinutes) || minAgeMinutes < 0 || minAgeMinutes > 10_080) {
    throw new Error('Choose a minimum age of 0 to 10080 minutes.');
  }
  const refused = auditRefusal(audit);
  if (refused) throw new Error(refused);
  const cutoff = new Date(+new Date(now) - minAgeMinutes * 60_000);
  const { rows } = await db.query(CANDIDATES_SQL, [cutoff]);
  const report = { candidates: rows.length, declined: 0, wouldDecline: 0, skipped: 0, failed: 0, kinds: {}, reasons: {}, errors: {} };
  for (const { id } of rows) {
    try {
      const outcome = await transaction(db, async c => {
        const { row, facts } = await lockedFacts(c, id);
        const reason = sweepRefusal(row, facts, { cutoff });
        if (reason) return { skipped: reason };
        const kind = sweptKind(row, facts);
        if (dryRun) return { wouldDecline: true, kind };
        await service.resolveRisk(c, { bookingId: row.id, version: row.version, decision: 'decline', now });
        await writeAudit(c, { actorId: 'local_operator', role: 'service', action: SWEEP_ACTION, objectId: row.id,
          reasonCode: SWEEP_REASON, outcome: 'allow', now, details: { decision: 'decline', version: row.version } });
        return { declined: true, kind };
      });
      if (outcome.skipped) {
        report.skipped += 1;
        report.reasons[outcome.skipped] = (report.reasons[outcome.skipped] ?? 0) + 1;
      } else {
        if (outcome.wouldDecline) report.wouldDecline += 1;
        else report.declined += 1;
        report.kinds[outcome.kind] = (report.kinds[outcome.kind] ?? 0) + 1;
      }
    } catch (error) {
      // A concurrent decision (STALE_REQUEST) or a database error leaves this booking as it was; the rest go on.
      const code = /^[A-Z][A-Z_]{2,40}$/.test(String(error?.code ?? '')) ? error.code : 'ERROR';
      report.failed += 1;
      report.errors[code] = (report.errors[code] ?? 0) + 1;
    }
  }
  return report;
}

/** One line of counts for the operator; no booking ids, owners or personal data. */
export function formatSweep(report, { dryRun = false } = {}) {
  const parts = [`${report.candidates} held QA booking(s) old enough to check (${SWEPT_KINDS.join(', ')})`,
    dryRun ? `${report.wouldDecline} would be declined` : `${report.declined} declined`,
    `${report.skipped} left alone`, `${report.failed} failed`];
  const kinds = SWEPT_KINDS.filter(kind => report.kinds?.[kind]).map(kind => `${kind}: ${report.kinds[kind]}`).join(', ');
  const reasons = Object.entries(report.reasons).map(([reason, n]) => `${reason}: ${n}`).join(', ');
  const errors = Object.entries(report.errors).map(([code, n]) => `${code}: ${n}`).join(', ');
  return (dryRun ? 'DRY RUN ' : '') + parts.join('; ') + (kinds ? ` (${dryRun ? 'would decline' : 'declined'}: ${kinds})` : '') +
    (reasons ? ` (left alone: ${reasons})` : '') + (errors ? ` (failed: ${errors})` : '') + '.';
}
