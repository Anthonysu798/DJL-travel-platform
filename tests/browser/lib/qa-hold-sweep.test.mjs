// Unit tests for the one-shot sweep of old QA holds (lib/qa-hold-sweep.mjs), with an in-memory database: car risk_hold
// holds of car QA runs, and since PM decision 52 their car high_velocity holds and the flight risk_hold holds of
// torn-down qa staff runs, and since PM decision 65 the car risk_hold holds of torn-down qa staff runs too. Seeded
// fixtures, seeded and other travelers and active (or --keep) qa staff runs are left alone.
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CANDIDATES_SQL, DEFAULT_MIN_AGE_MINUTES, SWEEP_ACTION, SWEEP_REASON, SWEPT_KINDS, auditRefusal, formatSweep, sweepQaHolds,
  sweepRefusal, sweptKind,
} from './qa-hold-sweep.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const old = new Date('2026-12-01T09:00:00Z');
const id = n => `${String(n).padStart(8, '0')}-0000-4000-8000-${String(n).padStart(12, '0')}`;
const allowAll = { isAuditAction: () => true, isAuditReason: () => true };

function world({ fixturesTable = true, extra = false, staffCars = false } = {}) {
  const people = {
    traveler_A: { audience: 'traveler', role: 'traveler', active: true },
    traveler_B: { audience: 'traveler', role: 'traveler', active: true },
    traveler_QC1: { audience: 'traveler', role: 'traveler', active: true },     // qa-cars run, two old holds
    traveler_QC2: { audience: 'traveler', role: 'traveler', active: true },     // qa-cars run, one old hold
    traveler_SGN: { audience: 'traveler', role: 'traveler', active: true },     // sign-up run that also booked a hotel
    traveler_OFF: { audience: 'traveler', role: 'traveler', active: false },    // deactivated account
    traveler_SED: { audience: 'traveler', role: 'traveler', active: true },     // not self-registered
    qa_r1_traveler: { audience: 'traveler', role: 'traveler', active: true },   // qa staff run traveler
    support: { audience: 'staff', role: 'support', active: true },
    // PM decision 52: qa staff runs (org qa_<run>), torn down (inactive) or still active, and a look-alike.
    qa_a1a1a1_traveler: { audience: 'traveler', role: 'traveler', active: false, org: 'qa_a1a1a1' },
    qa_b2b2b2_traveler: { audience: 'traveler', role: 'traveler', active: true, org: 'qa_b2b2b2' },
    qa_c3c3c3_traveler: { audience: 'traveler', role: 'traveler', active: false, org: 'north' },
    // PM decision 65: a run kept with --keep (still active) and a torn-down run's staff alias (not its traveler).
    qa_d4d4d4_traveler: { audience: 'traveler', role: 'traveler', active: true, org: 'qa_d4d4d4' },
    qa_a1a1a1_support: { audience: 'staff', role: 'support', active: false, org: 'qa_a1a1a1' },
  };
  const credentials = new Set(['traveler_QC1', 'traveler_QC2', 'traveler_SGN', 'traveler_OFF', 'qa_r1_traveler']);
  const booking = (n, owner_id, extra = {}) => ({ id: id(n), owner_id, kind: 'car', scenario: 'risk_hold', status: 'held',
    version: 2, created_at: old, ...extra });
  const bookings = [
    booking(1, 'traveler_QC1'),
    booking(2, 'traveler_QC1', { version: 5 }),
    booking(3, 'traveler_QC1', { kind: 'car', scenario: 'standard', status: 'cancelled' }),
    booking(4, 'traveler_QC2'),
    booking(5, 'traveler_A'),                                                // seeded traveler
    booking(6, 'traveler_QC2', { status: 'declined' }),                       // already resolved: never a candidate
    booking(7, 'traveler_SGN'),
    booking(8, 'traveler_SGN', { kind: 'hotel', scenario: 'standard', status: 'confirmed' }),
    booking(9, 'qa_r1_traveler'),
    booking(10, 'traveler_QC2', { created_at: new Date('2026-12-07T11:50:00Z') }), // a run in progress owns it
    booking(11, 'traveler_QC2'),                                              // a seeded demo fixture
    booking(12, 'traveler_OFF'),
    booking(13, 'traveler_SED'),
    booking(14, 'traveler_B', { kind: 'flight', scenario: 'risk_hold' }),     // flight hold: never a candidate
  ];
  const fixtures = new Set([id(11)]);
  // Purchase audit rows that held a booking for velocity (action booking_purchase, outcome hold, reason high_velocity).
  const velocity = new Set();
  if (extra) {
    const flight = { kind: 'flight', scenario: 'risk_hold' };
    bookings.push(
      booking(20, 'traveler_QC1', { scenario: 'standard' }),                      // car QA run: velocity hold -> declined
      booking(21, 'traveler_QC2', { scenario: 'late_fee' }),                      // car QA run: velocity hold -> declined
      booking(22, 'traveler_QC2', { scenario: 'standard' }),                      // held, but not for velocity
      booking(23, 'traveler_A', { scenario: 'standard' }),                        // seeded traveler's velocity hold
      booking(24, 'traveler_SGN', { scenario: 'standard' }),                      // sign-up traveler (has a hotel)
      booking(25, 'traveler_QC2', { scenario: 'standard', created_at: new Date('2026-12-07T11:55:00Z') }), // too recent
      booking(26, 'traveler_SGN', { scenario: 'standard', kind: 'hotel' }),       // a velocity-held hotel: never a candidate
      booking(30, 'qa_a1a1a1_traveler', flight),                                  // torn-down qa staff run -> declined
      booking(31, 'qa_a1a1a1_traveler', { ...flight, version: 4 }),               // torn-down qa staff run -> declined
      booking(32, 'qa_b2b2b2_traveler', flight),                                  // qa staff run still active
      booking(33, 'qa_a1a1a1_traveler', { ...flight, created_at: new Date('2026-12-07T11:40:00Z') }), // too recent
      booking(34, 'qa_c3c3c3_traveler', flight),                                  // not in its own qa organisation
      booking(35, 'qa_a1a1a1_traveler', { ...flight, status: 'pending' }),        // released: never a candidate
      booking(36, 'qa_a1a1a1_traveler'),                                          // torn-down qa staff car risk_hold -> declined (PM decision 65)
      booking(37, 'qa_a1a1a1_traveler', { ...flight, scenario: 'standard' }),     // qa staff standard flight: never a candidate
      booking(38, 'qa_a1a1a1_traveler', flight),                                  // a seeded demo fixture
      booking(39, 'traveler_B', flight),                                          // a seeded traveler's flight: never a candidate
    );
    for (const n of [20, 21, 23, 24, 25, 26]) velocity.add(id(n));
    fixtures.add(id(38));
  }
  if (staffCars) {
    // PM decision 65: car risk_hold holds owned by qa staff run travelers, the allowed one first, then the refusals.
    bookings.push(
      booking(40, 'qa_a1a1a1_traveler', { version: 7 }),                          // torn-down qa staff run -> declined
      booking(41, 'qa_d4d4d4_traveler'),                                          // run kept with --keep (active)
      booking(42, 'qa_c3c3c3_traveler'),                                          // not in its own qa organisation
      booking(43, 'qa_a1a1a1_traveler'),                                          // a seeded demo fixture
      booking(44, 'qa_a1a1a1_traveler', { scenario: 'standard' }),                // a qa staff car held for velocity
      booking(45, 'qa_a1a1a1_traveler', { created_at: new Date('2026-12-07T11:45:00Z') }), // too recent
      booking(46, 'qa_e5e5e5_traveler'),                                          // no such person
      booking(47, 'qa_a1a1a1_support'),                                           // a qa staff alias, not its traveler
      booking(48, 'traveler_B'),                                                  // a seeded traveler's car risk_hold
      booking(49, 'qa_a1a1a1_traveler', { status: 'pending' }),                   // released: never a candidate
      booking(50, 'qa_a1a1a1_traveler', { kind: 'hotel' }),                       // a hotel: never a candidate
    );
    velocity.add(id(44));
    fixtures.add(id(43));
  }
  const log = [];
  const connection = {
    query: async (sql, params = []) => {
      const text = sql.replace(/\s+/g, ' ').trim();
      log.push(text);
      if (sql === CANDIDATES_SQL) {
        // What the candidate SQL selects: held, old enough, and a car risk_hold, a car velocity hold or a qa staff
        // traveler's flight risk_hold.
        const rows = bookings.filter(b => b.status === 'held' && b.created_at <= params[0] && (
          (b.kind === 'car' && b.scenario === 'risk_hold') || (b.kind === 'car' && velocity.has(b.id)) ||
          (b.kind === 'flight' && b.scenario === 'risk_hold' && /^qa_[0-9a-f]{6}_traveler$/.test(b.owner_id))))
          .sort((a, b) => a.created_at - b.created_at || a.id.localeCompare(b.id)).map(b => ({ id: b.id }));
        return { rows, rowCount: rows.length };
      }
      if (text.includes('FROM sec_audit')) {
        assert.match(text, /action='booking_purchase' AND object_id=\$1 AND outcome='hold'/);
        return { rows: velocity.has(params[0]) ? [{ reason_code: 'high_velocity' }] : [], rowCount: velocity.has(params[0]) ? 1 : 0 };
      }
      if (text.startsWith('SELECT id, owner_id, kind')) {
        const row = bookings.find(b => b.id === params[0]);
        return { rows: row ? [{ ...row }] : [], rowCount: row ? 1 : 0 };
      }
      if (text.includes('to_regclass')) return { rows: [{ present: fixturesTable }], rowCount: 1 };
      if (text.includes('FROM local_demo_fixtures')) {
        if (!fixturesTable) throw new Error('relation "local_demo_fixtures" does not exist');
        return { rows: [], rowCount: fixtures.has(params[0]) ? 1 : 0 };
      }
      if (text.includes('FROM sec_people')) {
        const person = people[params[0]];
        return { rows: person ? [{ org: 'north', ...person, self_registered: credentials.has(params[0]) }] : [], rowCount: person ? 1 : 0 };
      }
      if (text.includes("kind<>'car'")) {
        return { rows: [{ n: bookings.filter(b => b.owner_id === params[0] && b.kind !== 'car').length }], rowCount: 1 };
      }
      throw new Error('unexpected SQL ' + text);
    },
  };
  const decisions = [];
  const audits = [];
  return {
    bookings, log, decisions, audits,
    db: connection,
    transaction: async (db, fn) => fn(connection),
    service: { resolveRisk: async (c, input) => {
      const row = bookings.find(b => b.id === input.bookingId);
      if (row.version !== input.version || row.status !== 'held') throw Object.assign(new Error('The hold has already changed.'), { code: 'STALE_REQUEST' });
      decisions.push(input);
      Object.assign(row, { status: 'declined', version: row.version + 1 });
      return { status: 'declined' };
    } },
    writeAudit: async (c, entry) => { audits.push(entry); },
    audit: allowAll,
  };
}

test('refusals: seeded travelers, qa staff runs, seeded fixtures and anything that is not an old car QA hold', () => {
  const cutoff = new Date('2026-12-07T11:30:00Z');
  const row = { id: id(1), owner_id: 'traveler_QC1', kind: 'car', scenario: 'risk_hold', status: 'held', created_at: old };
  const facts = { seeded: false, otherKinds: 0, owner: { audience: 'traveler', role: 'traveler', active: true, selfRegistered: true } };
  assert.equal(sweepRefusal(row, facts, { cutoff }), null);
  assert.equal(sweepRefusal(null, facts, { cutoff }), 'not found');
  for (const owner_id of ['traveler_A', 'traveler_B', 'qa_r1_traveler', '', undefined]) {
    assert.equal(sweepRefusal({ ...row, owner_id }, facts, { cutoff }), 'seeded or qa staff traveler', String(owner_id));
  }
  assert.equal(sweepRefusal({ ...row, kind: 'flight' }, facts, { cutoff }), 'not a car rental');
  assert.equal(sweepRefusal({ ...row, scenario: 'standard' }, facts, { cutoff }), 'not the risk_hold fixture');
  assert.equal(sweepRefusal({ ...row, scenario: 'standard' }, { ...facts, holdReason: 'manual_review' }, { cutoff }), 'not the risk_hold fixture');
  assert.equal(sweepRefusal({ ...row, status: 'pending' }, facts, { cutoff }), 'already resolved');
  assert.equal(sweepRefusal(row, { ...facts, seeded: true }, { cutoff }), 'seeded demo fixture');
  assert.equal(sweepRefusal(row, { ...facts, owner: null }, { cutoff }), 'not a traveler account');
  assert.equal(sweepRefusal(row, { ...facts, owner: { ...facts.owner, audience: 'staff' } }, { cutoff }), 'not a traveler account');
  assert.equal(sweepRefusal(row, { ...facts, owner: { ...facts.owner, active: false } }, { cutoff }), 'not a traveler account');
  assert.equal(sweepRefusal(row, { ...facts, owner: { ...facts.owner, selfRegistered: false } }, { cutoff }), 'not a self-registered traveler');
  assert.equal(sweepRefusal(row, { ...facts, otherKinds: 1 }, { cutoff }), 'traveler also has hotel or flight bookings');
  assert.equal(sweepRefusal({ ...row, created_at: new Date('2026-12-07T11:45:00Z') }, facts, { cutoff }), 'too recent');
  assert.throws(() => sweepRefusal(row, facts, {}), /cutoff/);
});

test('the audit row keeps its name: refuse while the API allowlist lacks the action or reason', () => {
  assert.equal(auditRefusal(allowAll), null);
  assert.match(auditRefusal({ isAuditAction: () => false, isAuditReason: () => true }), /action fixture_qa_cleanup \(/);
  assert.match(auditRefusal({ isAuditAction: () => true, isAuditReason: () => false }), /reason fixture_qa_cleanup \(/);
  assert.match(auditRefusal({}), /action fixture_qa_cleanup and reason fixture_qa_cleanup/);
  assert.match(auditRefusal(undefined), /nothing was changed/);
});

test('declines only old car QA holds through resolveRisk, one audited decision each, and a second run does nothing', async () => {
  const w = world();
  const report = await sweepQaHolds({ ...w, now });
  assert.deepEqual(report, {
    candidates: 9, declined: 3, wouldDecline: 0, skipped: 6, failed: 0, errors: {}, kinds: { 'car risk_hold': 3 },
    reasons: { 'seeded or qa staff traveler': 2, 'traveler also has hotel or flight bookings': 1, 'seeded demo fixture': 1,
      'not a traveler account': 1, 'not a self-registered traveler': 1 },
  });
  assert.deepEqual(w.decisions.map(d => [d.bookingId, d.version, d.decision, +d.now]),
    [[id(1), 2, 'decline', +now], [id(2), 5, 'decline', +now], [id(4), 2, 'decline', +now]]);
  assert.deepEqual(w.audits.map(a => [a.objectId, a.actorId, a.role, a.action, a.reasonCode, a.outcome, a.details]), [
    [id(1), 'local_operator', 'service', SWEEP_ACTION, SWEEP_REASON, 'allow', { decision: 'decline', version: 2 }],
    [id(2), 'local_operator', 'service', SWEEP_ACTION, SWEEP_REASON, 'allow', { decision: 'decline', version: 5 }],
    [id(4), 'local_operator', 'service', SWEEP_ACTION, SWEEP_REASON, 'allow', { decision: 'decline', version: 2 }],
  ]);
  assert.equal(SWEEP_REASON, 'fixture_qa_cleanup');
  // Seeded travelers, the qa staff run, the seeded fixture, the sign-up traveler and the recent hold are untouched.
  for (const n of [5, 7, 9, 10, 11, 12, 13, 14]) assert.equal(w.bookings.find(b => b.id === id(n)).status, 'held', id(n));
  // Every change happened under a row lock.
  assert.ok(w.log.filter(sql => sql.endsWith('FOR UPDATE')).length >= 9);
  const again = await sweepQaHolds({ ...w, now });
  assert.equal(again.declined, 0);
  assert.equal(again.candidates, 6);
  assert.equal(w.decisions.length, 3);
  assert.equal(w.audits.length, 3);
});

test('a dry run changes nothing and reports what it would decline', async () => {
  const w = world();
  const report = await sweepQaHolds({ ...w, now, dryRun: true });
  assert.equal(report.wouldDecline, 3);
  assert.equal(report.declined, 0);
  assert.equal(w.decisions.length + w.audits.length, 0);
  assert.match(formatSweep(report, { dryRun: true }), /^DRY RUN 9 held .*; 3 would be declined; 6 left alone; 0 failed \(would decline: car risk_hold: 3\)/);
});

test('a hold that changed meanwhile fails alone; the others are still declined', async () => {
  const w = world();
  const resolve = w.service.resolveRisk;
  w.service.resolveRisk = async (c, input) => {
    if (input.bookingId === id(2)) throw Object.assign(new Error('The hold has already changed.'), { code: 'STALE_REQUEST' });
    return resolve(c, input);
  };
  const report = await sweepQaHolds({ ...w, now });
  assert.equal(report.declined, 2);
  assert.equal(report.failed, 1);
  assert.deepEqual(report.errors, { STALE_REQUEST: 1 });
  assert.equal(w.audits.length, 2);
  assert.ok(!w.audits.some(a => a.objectId === id(2)));
  assert.match(formatSweep(report), /\(failed: STALE_REQUEST: 1\)/);
});

test('a database without the local fixture table still works; the minimum age is honoured', async () => {
  const w = world({ fixturesTable: false });
  const report = await sweepQaHolds({ ...w, now, minAgeMinutes: 0 });
  // Without the fixture table hold 11 is not known as seeded, and with no minimum age hold 10 is in reach too.
  assert.equal(report.declined, 5);
  assert.equal(DEFAULT_MIN_AGE_MINUTES, 30);
  for (const bad of [-1, 1.5, 10_081, '30']) {
    await assert.rejects(sweepQaHolds({ ...world(), now, minAgeMinutes: bad }), /minimum age/);
  }
});

test('nothing is read or written while the audit allowlist would rename the entry', async () => {
  const w = world();
  w.audit = { isAuditAction: () => false, isAuditReason: () => false };
  await assert.rejects(sweepQaHolds({ ...w, now }), /audit allowlist/);
  assert.deepEqual(w.log, []);
  assert.equal(w.decisions.length, 0);
});

test('the candidate query lists held, old enough bookings of the four swept kinds only', () => {
  const sql = CANDIDATES_SQL.replace(/\s+/g, ' ');
  for (const clause of ["b.status='held'", 'b.created_at <= $1', "(b.kind='car' AND b.scenario='risk_hold')",
    "a.action='booking_purchase' AND a.object_id=b.id::text AND a.reason_code='high_velocity' AND a.outcome='hold'",
    "(b.kind='flight' AND b.scenario='risk_hold' AND b.owner_id ~ '^qa_[0-9a-f]{6}_traveler$')"]) assert.ok(sql.includes(clause), clause);
  // Every branch is ANDed with held and old enough; there is no hotel branch. The car risk_hold branch names no owner,
  // so it also lists a qa staff run's car risk_hold (PM decision 65), which sweepRefusal then checks under lock.
  assert.match(sql, /WHERE b\.status='held' AND b\.created_at <= \$1 AND \(/);
  assert.doesNotMatch(sql, /hotel/);
});

test('the report line carries counts only, never booking ids or owners', async () => {
  const w = world();
  const line = formatSweep(await sweepQaHolds({ ...w, now }));
  assert.match(line, /^9 held QA booking\(s\) old enough to check \(car risk_hold, car high_velocity, qa staff flight risk_hold, qa staff car risk_hold\); 3 declined; 6 left alone; 0 failed \(declined: car risk_hold: 3\) \(left alone: /);
  assert.doesNotMatch(line, /[0-9a-f]{8}-0000|traveler_|qa_r1/);
});

// ---------------------------------------------------------------------------------------------------------------
// PM decision 52: car high_velocity holds of car QA runs and flight risk_hold holds of torn-down qa staff runs.

test('decision 52 refusals: velocity holds of car QA runs only; qa staff runs only for their flight risk_hold once torn down', () => {
  const cutoff = new Date('2026-12-07T11:30:00Z');
  const car = { id: id(20), owner_id: 'traveler_QC1', kind: 'car', scenario: 'standard', status: 'held', created_at: old };
  const carFacts = { seeded: false, otherKinds: 0, holdReason: 'high_velocity',
    owner: { audience: 'traveler', role: 'traveler', active: true, org: 'north', selfRegistered: true } };
  // Allowed: a car QA run's velocity hold, whatever its scenario.
  assert.equal(sweepRefusal(car, carFacts, { cutoff }), null);
  assert.equal(sweepRefusal({ ...car, scenario: 'late_fee' }, carFacts, { cutoff }), null);
  assert.equal(sweptKind(car, carFacts), 'car high_velocity');
  // Denied: not held for velocity, a hotel, a seeded traveler, other bookings, not self-registered, a fixture, too recent.
  assert.equal(sweepRefusal(car, { ...carFacts, holdReason: null }, { cutoff }), 'not the risk_hold fixture');
  assert.equal(sweepRefusal({ ...car, kind: 'hotel' }, carFacts, { cutoff }), 'not a car rental');
  assert.equal(sweepRefusal({ ...car, owner_id: 'traveler_A' }, carFacts, { cutoff }), 'seeded or qa staff traveler');
  assert.equal(sweepRefusal(car, { ...carFacts, otherKinds: 2 }, { cutoff }), 'traveler also has hotel or flight bookings');
  assert.equal(sweepRefusal(car, { ...carFacts, owner: { ...carFacts.owner, selfRegistered: false } }, { cutoff }), 'not a self-registered traveler');
  assert.equal(sweepRefusal(car, { ...carFacts, seeded: true }, { cutoff }), 'seeded demo fixture');
  assert.equal(sweepRefusal({ ...car, status: 'declined' }, carFacts, { cutoff }), 'already resolved');
  assert.equal(sweepRefusal({ ...car, created_at: new Date('2026-12-07T11:45:00Z') }, carFacts, { cutoff }), 'too recent');

  const flight = { id: id(30), owner_id: 'qa_a1a1a1_traveler', kind: 'flight', scenario: 'risk_hold', status: 'held', created_at: old };
  const staffFacts = { seeded: false, otherKinds: 1, holdReason: null,
    owner: { audience: 'traveler', role: 'traveler', active: false, org: 'qa_a1a1a1', selfRegistered: false } };
  // Allowed: the torn-down run's own flight risk_hold, even though its traveler also has a hotel.
  assert.equal(sweepRefusal(flight, staffFacts, { cutoff }), null);
  assert.equal(sweptKind(flight, staffFacts), 'qa staff flight risk_hold');
  // Denied: an active run, another organisation, a staff alias, a seeded fixture, a hotel, not risk_hold. (A car
  // risk_hold of the run is allowed since PM decision 65; see the decision 65 tests below.)
  assert.equal(sweepRefusal(flight, { ...staffFacts, owner: { ...staffFacts.owner, active: true } }, { cutoff }), 'qa staff run still active');
  assert.equal(sweepRefusal(flight, { ...staffFacts, owner: { ...staffFacts.owner, org: 'qa_b2b2b2' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(flight, { ...staffFacts, owner: { ...staffFacts.owner, audience: 'staff' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(flight, { ...staffFacts, owner: null }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(flight, { ...staffFacts, seeded: true }, { cutoff }), 'seeded demo fixture');
  for (const change of [{ kind: 'hotel' }, { scenario: 'standard' }, { kind: 'car', scenario: 'standard' }]) {
    assert.equal(sweepRefusal({ ...flight, ...change }, staffFacts, { cutoff }), 'qa staff traveler: not a flight or car risk_hold', JSON.stringify(change));
  }
  assert.equal(sweepRefusal({ ...flight, status: 'pending' }, staffFacts, { cutoff }), 'already resolved');
  assert.equal(sweepRefusal({ ...flight, created_at: new Date('2026-12-07T11:45:00Z') }, staffFacts, { cutoff }), 'too recent');
  // Only a well-formed qa_<6 hex>_traveler alias takes this path; any other qa_ owner is refused outright.
  for (const owner_id of ['qa_a1a1a1_support', 'qa_r1_traveler', 'qa_A1A1A1_traveler', 'qa_a1a1a1_traveler_x']) {
    assert.equal(sweepRefusal({ ...flight, owner_id }, staffFacts, { cutoff }), 'seeded or qa staff traveler', owner_id);
  }
  assert.deepEqual(SWEPT_KINDS, ['car risk_hold', 'car high_velocity', 'qa staff flight risk_hold', 'qa staff car risk_hold']);
});

test('decision 52: declines velocity holds of car QA runs and flight holds of torn-down qa staff runs; everything else stays held', async () => {
  const w = world({ extra: true });
  const report = await sweepQaHolds({ ...w, now });
  // Hold 36, the torn-down run's car risk_hold, was left alone under decision 52 and is declined since decision 65.
  assert.deepEqual(report, {
    candidates: 19, declined: 8, wouldDecline: 0, skipped: 11, failed: 0, errors: {},
    kinds: { 'car risk_hold': 3, 'car high_velocity': 2, 'qa staff flight risk_hold': 2, 'qa staff car risk_hold': 1 },
    reasons: { 'seeded or qa staff traveler': 3, 'traveler also has hotel or flight bookings': 2, 'seeded demo fixture': 2,
      'not a traveler account': 1, 'not a self-registered traveler': 1, 'qa staff run still active': 1,
      'not a qa staff run traveler': 1 },
  });
  assert.deepEqual(w.decisions.map(d => d.bookingId).sort(), [1, 2, 4, 20, 21, 30, 31, 36].map(id).sort());
  assert.deepEqual(w.decisions.find(d => d.bookingId === id(31)), { bookingId: id(31), version: 4, decision: 'decline', now });
  // One audit row per decision, under the sweep's own actor, action and reason.
  assert.equal(w.audits.length, 8);
  for (const audit of w.audits) assert.deepEqual([audit.actorId, audit.action, audit.reasonCode], ['local_operator', SWEEP_ACTION, SWEEP_REASON]);
  // Denied: every other booking keeps its status (seeded travelers and fixtures, the active qa run, the recent holds,
  // the sign-up traveler, the look-alike organisation, the velocity-held hotel, flights of others).
  for (const n of [5, 7, 9, 10, 11, 12, 13, 14, 22, 23, 24, 25, 26, 32, 33, 34, 37, 38, 39]) {
    assert.equal(w.bookings.find(b => b.id === id(n)).status, 'held', id(n));
  }
  assert.equal(w.bookings.find(b => b.id === id(35)).status, 'pending');
  // Idempotent: a second run declines nothing.
  const again = await sweepQaHolds({ ...w, now });
  assert.equal(again.declined, 0);
  assert.equal(again.candidates, 11);
  assert.equal(w.decisions.length, 8);
  const line = formatSweep(report);
  assert.match(line, /; 8 declined; 11 left alone; 0 failed \(declined: car risk_hold: 3, car high_velocity: 2, qa staff flight risk_hold: 2, qa staff car risk_hold: 1\)/);
  assert.doesNotMatch(line, /[0-9a-f]{8}-0000|traveler_|qa_[0-9a-f]{6}/);
});

test('decision 52: a dry run counts the velocity and qa staff holds it would decline and changes nothing', async () => {
  const w = world({ extra: true });
  const report = await sweepQaHolds({ ...w, now, dryRun: true });
  assert.equal(report.wouldDecline, 8);
  assert.deepEqual(report.kinds, { 'car risk_hold': 3, 'car high_velocity': 2, 'qa staff flight risk_hold': 2, 'qa staff car risk_hold': 1 });
  assert.equal(w.decisions.length + w.audits.length, 0);
  assert.match(formatSweep(report, { dryRun: true }), /^DRY RUN 19 held QA booking\(s\) .*; 8 would be declined; .*\(would decline: car risk_hold: 3, car high_velocity: 2, qa staff flight risk_hold: 2, qa staff car risk_hold: 1\)/);
});

// ---------------------------------------------------------------------------------------------------------------
// PM decision 65: car risk_hold holds of torn-down qa staff runs, with the same eligibility as their flight risk_hold.

test('decision 65 refusals: a torn-down qa staff run\'s car risk_hold may be swept; active or --keep runs, fixtures and other travelers may not', () => {
  const cutoff = new Date('2026-12-07T11:30:00Z');
  const car = { id: id(40), owner_id: 'qa_a1a1a1_traveler', kind: 'car', scenario: 'risk_hold', status: 'held', created_at: old };
  const facts = { seeded: false, otherKinds: 2, holdReason: null,
    owner: { audience: 'traveler', role: 'traveler', active: false, org: 'qa_a1a1a1', selfRegistered: false } };
  // Allowed: inactive qa_<6 hex>_traveler in org qa_<run>, older than the minimum age, even with a hotel and a flight.
  assert.equal(sweepRefusal(car, facts, { cutoff }), null);
  assert.equal(sweptKind(car, facts), 'qa staff car risk_hold');
  // Denied: a run still in use or kept with --keep, another organisation, a staff audience or role, no such person.
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, active: true } }, { cutoff }), 'qa staff run still active');
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, active: undefined } }, { cutoff }), 'qa staff run still active');
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, org: 'qa_b2b2b2' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, org: 'north' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, audience: 'staff' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(car, { ...facts, owner: { ...facts.owner, role: 'support' } }, { cutoff }), 'not a qa staff run traveler');
  assert.equal(sweepRefusal(car, { ...facts, owner: null }, { cutoff }), 'not a qa staff run traveler');
  // Denied: a seeded demo fixture, a resolved hold, a hold younger than the minimum age.
  assert.equal(sweepRefusal(car, { ...facts, seeded: true }, { cutoff }), 'seeded demo fixture');
  assert.equal(sweepRefusal({ ...car, status: 'pending' }, facts, { cutoff }), 'already resolved');
  assert.equal(sweepRefusal({ ...car, created_at: new Date('2026-12-07T11:31:00Z') }, facts, { cutoff }), 'too recent');
  assert.equal(sweepRefusal({ ...car, created_at: cutoff }, facts, { cutoff }), null, 'exactly the minimum age is old enough');
  // Denied: the run's car off the risk_hold fixture (held for velocity or not) and its hotel.
  for (const change of [{ scenario: 'standard' }, { scenario: 'late_fee' }, { kind: 'hotel' }]) {
    assert.equal(sweepRefusal({ ...car, ...change }, { ...facts, holdReason: 'high_velocity' }, { cutoff }),
      'qa staff traveler: not a flight or car risk_hold', JSON.stringify(change));
    assert.equal(sweptKind({ ...car, ...change }, { ...facts, holdReason: 'high_velocity' }), null, JSON.stringify(change));
  }
  // Denied: seeded travelers and every owner that is not a well-formed qa_<6 hex>_traveler take the other path.
  for (const owner_id of ['traveler_A', 'traveler_B', 'qa_a1a1a1_support', 'qa_r1_traveler', 'qa_A1A1A1_traveler', 'qa_a1a1a1_traveler_x']) {
    assert.equal(sweepRefusal({ ...car, owner_id }, facts, { cutoff }), 'seeded or qa staff traveler', owner_id);
  }
});

test('decision 65: declines the car risk_hold of torn-down qa staff runs and counts it per kind; every refusal stays held', async () => {
  const w = world({ extra: true, staffCars: true });
  const report = await sweepQaHolds({ ...w, now });
  assert.deepEqual(report, {
    candidates: 27, declined: 9, wouldDecline: 0, skipped: 18, failed: 0, errors: {},
    kinds: { 'car risk_hold': 3, 'car high_velocity': 2, 'qa staff flight risk_hold': 2, 'qa staff car risk_hold': 2 },
    reasons: { 'seeded or qa staff traveler': 5, 'traveler also has hotel or flight bookings': 2, 'seeded demo fixture': 3,
      'not a traveler account': 1, 'not a self-registered traveler': 1, 'qa staff run still active': 2,
      'not a qa staff run traveler': 3, 'qa staff traveler: not a flight or car risk_hold': 1 },
  });
  // Allowed: holds 36 and 40 of the torn-down run qa_a1a1a1, each at its own version, each with one audit row.
  assert.deepEqual(w.decisions.filter(d => [36, 40].map(id).includes(d.bookingId)),
    [{ bookingId: id(36), version: 2, decision: 'decline', now }, { bookingId: id(40), version: 7, decision: 'decline', now }]);
  assert.deepEqual(w.audits.filter(a => [36, 40].map(id).includes(a.objectId)).map(a => [a.actorId, a.role, a.action, a.reasonCode, a.details]),
    [['local_operator', 'service', SWEEP_ACTION, SWEEP_REASON, { decision: 'decline', version: 2 }],
      ['local_operator', 'service', SWEEP_ACTION, SWEEP_REASON, { decision: 'decline', version: 7 }]]);
  for (const n of [36, 40]) assert.equal(w.bookings.find(b => b.id === id(n)).status, 'declined', id(n));
  // Denied: the --keep run, the look-alike organisation, the fixture, the velocity-held car, the recent hold, the
  // unknown person, the staff alias, the seeded traveler; the released car and the hotel were never candidates.
  for (const n of [41, 42, 43, 44, 45, 46, 47, 48, 50]) assert.equal(w.bookings.find(b => b.id === id(n)).status, 'held', id(n));
  assert.equal(w.bookings.find(b => b.id === id(49)).status, 'pending');
  // The report line counts the declines per kind, with no ids or owners.
  const line = formatSweep(report);
  assert.match(line, /; 9 declined; 18 left alone; 0 failed \(declined: car risk_hold: 3, car high_velocity: 2, qa staff flight risk_hold: 2, qa staff car risk_hold: 2\)/);
  assert.match(line, /qa staff run still active: 2/);
  assert.doesNotMatch(line, /[0-9a-f]{8}-0000|traveler_|qa_[0-9a-f]{6}/);
  // Idempotent: a second run declines nothing more.
  const again = await sweepQaHolds({ ...w, now });
  assert.deepEqual([again.candidates, again.declined, again.failed], [18, 0, 0]);
  assert.equal(w.decisions.length, 9);
});

test('decision 65: a dry run counts the qa staff car holds it would decline and changes nothing; a shorter minimum age reaches the recent one', async () => {
  const w = world({ extra: true, staffCars: true });
  const report = await sweepQaHolds({ ...w, now, dryRun: true });
  assert.equal(report.wouldDecline, 9);
  assert.equal(report.kinds['qa staff car risk_hold'], 2);
  assert.equal(w.decisions.length + w.audits.length, 0);
  assert.match(formatSweep(report, { dryRun: true }), /\(would decline: car risk_hold: 3, car high_velocity: 2, qa staff flight risk_hold: 2, qa staff car risk_hold: 2\)/);
  // Hold 45 (11:45) is too recent at the default 30 minutes and in reach at 10; hold 33 (11:40) too.
  const younger = await sweepQaHolds({ ...world({ extra: true, staffCars: true }), now, minAgeMinutes: 10, dryRun: true });
  assert.deepEqual([younger.kinds['qa staff car risk_hold'], younger.kinds['qa staff flight risk_hold']], [3, 3]);
});
