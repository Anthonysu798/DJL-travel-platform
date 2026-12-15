// Unit tests for the QA runs' own cleanup of held bookings (lib/qa-cleanup.mjs), with an in-memory database: the car
// run's risk_hold and (PM decision 52) high_velocity holds, and a qa staff run's flight risk_hold (PM decision 52) and
// car risk_hold (PM decision 65) at teardown.
import test from 'node:test';
import assert from 'node:assert/strict';
import {
  CLEANUP_ACTION, CLEANUP_REASON, HOLD_REASON_SQL, STAFF_RUN_HOLDS_SQL, STAFF_RUN_KINDS, VELOCITY_HOLDS_SQL, cleanableOwner,
  cleanupRunHolds, declineRunHolds, declineStaffRunHolds, holdRefusal, staffHoldRefusal,
} from './qa-cleanup.mjs';
import { SWEEP_ACTION, SWEEP_REASON } from './qa-hold-sweep.mjs';
import { isAuditAction, isAuditReason } from '../../../services/api/src/security/core.mjs';

const ids = {
  hold: '11111111-1111-4111-8111-111111111111',
  other: '22222222-2222-4222-8222-222222222222',
  seeded: '33333333-3333-4333-8333-333333333333',
  done: '44444444-4444-4444-8444-444444444444',
  standard: '55555555-5555-4555-8555-555555555555',
  velocity: '66666666-6666-4666-8666-666666666666',
  velocityOther: '77777777-7777-4777-8777-777777777777',
  manual: '88888888-8888-4888-8888-888888888888',
  flight: '99999999-9999-4999-8999-999999999999',
  staffFlight: 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa',
  staffCar: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb',
  staffDone: 'cccccccc-cccc-4ccc-8ccc-cccccccccccc',
  velocityHotel: 'dddddddd-dddd-4ddd-8ddd-dddddddddddd',
  // PM decision 65: more of the qa staff run's own bookings, and another run's car hold.
  staffCarDone: 'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee',
  staffCarVelocity: 'ffffffff-ffff-4fff-8fff-ffffffffffff',
  staffCarSeeded: '12121212-1212-4121-8121-121212121212',
  staffHotel: '13131313-1313-4131-8131-131313131313',
  otherRunCar: '14141414-1414-4141-8141-141414141414',
};

function fixture({ fixturesTable = true } = {}) {
  const car = { kind: 'car' };
  const staff = 'qa_a1b2c3_traveler';
  const rows = {
    [ids.hold]: { id: ids.hold, owner_id: 'traveler_RV7', ...car, scenario: 'risk_hold', status: 'held', version: 3 },
    [ids.other]: { id: ids.other, owner_id: 'traveler_KBA', ...car, scenario: 'risk_hold', status: 'held', version: 1 },
    [ids.seeded]: { id: ids.seeded, owner_id: 'traveler_RV7', ...car, scenario: 'risk_hold', status: 'held', version: 1 },
    [ids.done]: { id: ids.done, owner_id: 'traveler_RV7', ...car, scenario: 'risk_hold', status: 'declined', version: 2 },
    [ids.standard]: { id: ids.standard, owner_id: 'traveler_RV7', ...car, scenario: 'standard', status: 'confirmed', version: 2 },
    // PM decision 52: purchases the API held for velocity, one of another traveler, and one held for manual review.
    [ids.velocity]: { id: ids.velocity, owner_id: 'traveler_RV7', ...car, scenario: 'standard', status: 'held', version: 1 },
    [ids.velocityOther]: { id: ids.velocityOther, owner_id: 'traveler_KBA', ...car, scenario: 'standard', status: 'held', version: 1 },
    [ids.manual]: { id: ids.manual, owner_id: 'traveler_RV7', ...car, scenario: 'standard', status: 'held', version: 1 },
    [ids.velocityHotel]: { id: ids.velocityHotel, owner_id: 'traveler_RV7', kind: 'hotel', scenario: 'standard', status: 'held', version: 1 },
    [ids.flight]: { id: ids.flight, owner_id: 'traveler_RV7', kind: 'flight', scenario: 'risk_hold', status: 'held', version: 1 },
    // A qa staff run's own traveler: its flight hold, a car hold and a flight a risk analyst already released.
    [ids.staffFlight]: { id: ids.staffFlight, owner_id: staff, kind: 'flight', scenario: 'risk_hold', status: 'held', version: 2 },
    [ids.staffCar]: { id: ids.staffCar, owner_id: staff, ...car, scenario: 'risk_hold', status: 'held', version: 1 },
    [ids.staffDone]: { id: ids.staffDone, owner_id: staff, kind: 'flight', scenario: 'risk_hold', status: 'pending', version: 3 },
    // PM decision 65: a car hold a risk analyst released, a car held for velocity, a seeded car fixture, a hotel, and
    // another qa staff run's car hold.
    [ids.staffCarDone]: { id: ids.staffCarDone, owner_id: staff, ...car, scenario: 'risk_hold', status: 'pending', version: 2 },
    [ids.staffCarVelocity]: { id: ids.staffCarVelocity, owner_id: staff, ...car, scenario: 'standard', status: 'held', version: 1 },
    [ids.staffCarSeeded]: { id: ids.staffCarSeeded, owner_id: staff, ...car, scenario: 'risk_hold', status: 'held', version: 1 },
    [ids.staffHotel]: { id: ids.staffHotel, owner_id: staff, kind: 'hotel', scenario: 'risk_hold', status: 'held', version: 1 },
    [ids.otherRunCar]: { id: ids.otherRunCar, owner_id: 'qa_ffffff_traveler', ...car, scenario: 'risk_hold', status: 'held', version: 1 },
  };
  const velocity = new Set([ids.velocity, ids.velocityOther, ids.velocityHotel, ids.staffCarVelocity]);
  const seededIds = new Set([ids.seeded, ids.staffCarSeeded]);
  const log = [];
  const connection = { query: async (sql, params) => {
    log.push(sql.replace(/\s+/g, ' ').trim());
    if (sql.startsWith('SELECT id, owner_id')) return { rows: rows[params[0]] ? [rows[params[0]]] : [], rowCount: rows[params[0]] ? 1 : 0 };
    if (sql.includes('to_regclass')) return { rows: [{ present: fixturesTable }], rowCount: 1 };
    if (sql.includes('local_demo_fixtures')) return { rows: [], rowCount: seededIds.has(params[0]) ? 1 : 0 };
    if (sql === HOLD_REASON_SQL) {
      const reason = velocity.has(params[0]) ? 'high_velocity' : params[0] === ids.manual ? 'manual_review' : null;
      return { rows: reason ? [{ reason_code: reason }] : [], rowCount: reason ? 1 : 0 };
    }
    if (sql === VELOCITY_HOLDS_SQL) {
      const found = Object.values(rows).filter(row => row.owner_id === params[0] && row.kind === 'car' && row.status === 'held' && velocity.has(row.id));
      return { rows: found.map(row => ({ id: row.id })), rowCount: found.length };
    }
    if (sql === STAFF_RUN_HOLDS_SQL) {
      // What the SQL selects: the owner's held flight or car bookings on the risk_hold fixture, oldest first.
      const found = Object.values(rows).filter(row => row.owner_id === params[0] && ['flight', 'car'].includes(row.kind) && row.scenario === 'risk_hold' && row.status === 'held');
      return { rows: found.map(row => ({ id: row.id })), rowCount: found.length };
    }
    throw new Error('unexpected SQL ' + sql);
  } };
  const decisions = [];
  const audits = [];
  return {
    rows, log, decisions, audits,
    db: {},
    transaction: async (db, fn) => fn(connection),
    connection,
    service: { resolveRisk: async (c, input) => { decisions.push(input); rows[input.bookingId].status = 'declined'; return { status: 'declined' }; } },
    writeAudit: async (c, entry) => { audits.push(entry); },
  };
}

test('owners: seeded travelers and qa staff runs are never cleanable', () => {
  assert.equal(cleanableOwner('traveler_RV7'), true);
  for (const owner of ['traveler_A', 'traveler_B', 'qa_53a185_traveler', '', null, undefined]) assert.equal(cleanableOwner(owner), false);
});

test('only the run owner\'s own held risk_hold booking may be declined', () => {
  const row = { owner_id: 'traveler_RV7', kind: 'car', scenario: 'risk_hold', status: 'held' };
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', seeded: false }), null);
  assert.equal(holdRefusal(undefined, { ownerId: 'traveler_RV7' }), 'not found');
  assert.equal(holdRefusal(row, { ownerId: 'traveler_KBA' }), 'owned by another traveler');
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', seeded: true }), 'seeded demo fixture');
  assert.equal(holdRefusal({ ...row, scenario: 'standard' }, { ownerId: 'traveler_RV7' }), 'not the risk_hold fixture');
  assert.equal(holdRefusal({ ...row, status: 'pending' }, { ownerId: 'traveler_RV7' }), 'already resolved (pending)');
});

test('declines the run\'s hold through resolveRisk with its version and audits it; everything else is skipped', async () => {
  const f = fixture();
  const now = new Date('2026-12-07T12:00:00Z');
  const results = await declineRunHolds({ ...f, ids: [ids.hold, ids.other, ids.seeded, ids.done, ids.standard, ids.hold, 'not-a-uuid'], ownerId: 'traveler_RV7', now });
  assert.deepEqual(f.decisions, [{ bookingId: ids.hold, version: 3, decision: 'decline', now }]);
  assert.equal(f.audits.length, 1);
  assert.deepEqual(f.audits[0], { actorId: 'local_operator', role: 'service', action: 'fixture_qa_cleanup', objectId: ids.hold,
    reasonCode: 'fixture_qa_cleanup', outcome: 'allow', now, details: { decision: 'decline' } });
  assert.deepEqual(results.map(r => [r.outcome, r.reason]), [
    ['declined', undefined], ['skipped', 'owned by another traveler'], ['skipped', 'seeded demo fixture'],
    ['skipped', 'already resolved (declined)'], ['skipped', 'not the risk_hold fixture'], ['skipped', 'not a trip id']]);
  assert.ok(results.every(r => r.id.length <= 8), 'Results carry short id prefixes only.');
  assert.equal(f.rows[ids.other].status, 'held', 'Another traveler\'s hold is untouched.');
  assert.ok(f.log.filter(sql => sql.startsWith('SELECT id, owner_id')).every(sql => sql.endsWith('FOR UPDATE')), 'Rows are locked before deciding.');
});

test('refuses to run for a seeded or qa staff traveler, before any query', async () => {
  for (const ownerId of ['traveler_A', 'traveler_B', 'qa_abcabc_traveler']) {
    const f = fixture();
    await assert.rejects(declineRunHolds({ ...f, ids: [ids.hold], ownerId }), /Refusing/);
    assert.deepEqual(f.log, []);
    assert.deepEqual(f.decisions, []);
  }
});

// The end-of-run wrapper must never throw (cars.mjs writes its summary after it) and must close the database.
function session(f, ownerId = 'traveler_RV7') {
  let ended = 0;
  // The anchor's owner; any other query (the velocity listing) goes to the in-memory tables.
  const db = { query: async (sql, params) => sql.startsWith('SELECT owner_id') ? { rows: ownerId ? [{ owner_id: ownerId }] : [] } : f.connection.query(sql, params),
    end: async () => { ended++; } };
  return { connect: () => ({ ...f, db, now: new Date('2026-12-07T12:00:00Z') }), ended: () => ended };
}

test('cleanupRunHolds: nothing to do without holds, and connect is not called', async () => {
  let called = false;
  assert.equal(await cleanupRunHolds({ holds: [undefined], anchorId: ids.hold, connect: () => { called = true; } }), null);
  assert.equal(called, false);
});

test('cleanupRunHolds: declines the run\'s hold, reports a pass and closes the database', async () => {
  const f = fixture();
  const s = session(f);
  assert.deepEqual(await cleanupRunHolds({ holds: [ids.hold], anchorId: ids.hold, connect: s.connect }), { result: 'pass', count: 1 });
  assert.equal(f.decisions.length, 1);
  assert.equal(s.ended(), 1);
});

test('cleanupRunHolds: a missing stack environment is a failed row, not an exception', async () => {
  const outcome = await cleanupRunHolds({ holds: [ids.hold], anchorId: ids.hold,
    connect: () => { throw new Error('Only the isolated synthetic provider configuration is implemented.'); } });
  assert.deepEqual(outcome, { result: 'fail', count: 0, reason: 'Only the isolated synthetic provider configuration is implemented.' });
});

test('cleanupRunHolds: an undeclined hold or an unknown owner fails, and the database is still closed', async () => {
  const f = fixture();
  const other = session(f);
  const left = await cleanupRunHolds({ holds: [ids.other], anchorId: ids.hold, connect: other.connect });
  assert.equal(left.result, 'fail');
  assert.match(left.reason, /Holds not declined: .*owned by another traveler/);
  assert.equal(other.ended(), 1);
  const nobody = session(fixture(), null);
  const refused = await cleanupRunHolds({ holds: [ids.hold], anchorId: ids.hold, connect: nobody.connect });
  assert.equal(refused.result, 'fail');
  assert.match(refused.reason, /Refusing/);
  assert.equal(nobody.ended(), 1);
});

test('the per-run cleanup audits under the same action and reason as the one-shot sweep, both on the API allowlist', () => {
  assert.equal(CLEANUP_ACTION, 'fixture_qa_cleanup');
  assert.equal(CLEANUP_REASON, 'fixture_qa_cleanup');
  assert.equal(CLEANUP_ACTION, SWEEP_ACTION);
  assert.equal(CLEANUP_REASON, SWEEP_REASON);
  assert.equal(isAuditAction(CLEANUP_ACTION), true, 'writeAudit would refuse an action off the allowlist.');
  assert.equal(isAuditReason(CLEANUP_REASON), true, 'writeAudit would refuse a reason off the allowlist.');
  // Denied: an unknown reason is off the allowlist, so the check above can fail.
  assert.equal(isAuditReason('qa_cleanup_unlisted'), false);
});

// ---------------------------------------------------------------------------------------------------------------
// PM decision 52: the car run's own velocity holds, and the qa staff run's own flight risk_hold at teardown.

test('decision 52: a car run may decline its own velocity-held car booking; nothing else off the risk_hold fixture', () => {
  const row = { owner_id: 'traveler_RV7', kind: 'car', scenario: 'standard', status: 'held' };
  // Allowed.
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', holdReason: 'high_velocity' }), null);
  // Denied: held for another reason or none, not a car, another owner, a seeded fixture, resolved.
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', holdReason: 'manual_review' }), 'not the risk_hold fixture');
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', holdReason: null }), 'not the risk_hold fixture');
  assert.equal(holdRefusal({ ...row, kind: 'hotel' }, { ownerId: 'traveler_RV7', holdReason: 'high_velocity' }), 'not the risk_hold fixture');
  assert.equal(holdRefusal(row, { ownerId: 'traveler_KBA', holdReason: 'high_velocity' }), 'owned by another traveler');
  assert.equal(holdRefusal(row, { ownerId: 'traveler_RV7', holdReason: 'high_velocity', seeded: true }), 'seeded demo fixture');
  assert.equal(holdRefusal({ ...row, status: 'declined' }, { ownerId: 'traveler_RV7', holdReason: 'high_velocity' }), 'already resolved (declined)');
});

test('decision 52: declineRunHolds declines the velocity hold, reads the reason under the row lock, and skips the rest', async () => {
  const f = fixture();
  const now = new Date('2026-12-09T15:30:00Z');
  const results = await declineRunHolds({ ...f, ids: [ids.velocity, ids.manual, ids.velocityOther, ids.velocityHotel], ownerId: 'traveler_RV7', now });
  assert.deepEqual(results.map(r => [r.outcome, r.reason, r.velocity]), [
    ['declined', undefined, true], ['skipped', 'not the risk_hold fixture', undefined],
    ['skipped', 'owned by another traveler', undefined], ['skipped', 'not the risk_hold fixture', undefined]]);
  assert.deepEqual(f.decisions, [{ bookingId: ids.velocity, version: 1, decision: 'decline', now }]);
  assert.equal(f.audits.length, 1);
  assert.equal(f.rows[ids.velocityOther].status, 'held');
  assert.equal(f.rows[ids.manual].status, 'held');
  // The reason is read after the lock, inside the same transaction, and only for bookings off the risk_hold fixture.
  const order = f.log.filter(sql => /FOR UPDATE|FROM sec_audit/.test(sql));
  assert.ok(order[0].endsWith('FOR UPDATE') && order[1].includes('FROM sec_audit'));
  const plain = fixture();
  await declineRunHolds({ ...plain, ids: [ids.hold], ownerId: 'traveler_RV7' });
  assert.ok(!plain.log.some(sql => sql.includes('FROM sec_audit')), 'a risk_hold needs no reason lookup');
});

test('decision 52: cleanupRunHolds with velocity finds the owner\'s velocity holds itself, even without a risk_hold', async () => {
  const f = fixture();
  const s = session(f);
  assert.deepEqual(await cleanupRunHolds({ holds: [ids.hold], anchorId: ids.hold, velocity: true, connect: s.connect }),
    { result: 'pass', count: 2, velocity: 1 });
  assert.deepEqual(f.decisions.map(d => d.bookingId), [ids.hold, ids.velocity]);
  assert.equal(f.rows[ids.velocityOther].status, 'held', 'another traveler\'s velocity hold is untouched');
  assert.equal(s.ended(), 1);
  // No risk_hold this run: the velocity hold is still found from the run's own trip.
  const g = fixture();
  assert.deepEqual(await cleanupRunHolds({ holds: [], anchorId: ids.standard, velocity: true, connect: session(g).connect }),
    { result: 'pass', count: 1, velocity: 1 });
  // Nothing held at all: no row, and the database is closed.
  const h = fixture();
  h.rows[ids.velocity].status = 'declined';
  const quiet = session(h);
  assert.equal(await cleanupRunHolds({ holds: [], anchorId: ids.standard, velocity: true, connect: quiet.connect }), null);
  assert.equal(quiet.ended(), 1);
  // Denied: without the velocity option nothing beyond the listed holds is looked up, and a run that made no trip
  // never connects.
  const k = fixture();
  assert.deepEqual(await cleanupRunHolds({ holds: [ids.hold], anchorId: ids.hold, connect: session(k).connect }), { result: 'pass', count: 1 });
  assert.equal(k.rows[ids.velocity].status, 'held');
  let called = false;
  assert.equal(await cleanupRunHolds({ holds: [], anchorId: undefined, velocity: true, connect: () => { called = true; } }), null);
  assert.equal(called, false);
  // A seeded or qa staff owner never gets a velocity lookup.
  const seeded = fixture();
  assert.equal(await cleanupRunHolds({ holds: [], anchorId: ids.hold, velocity: true, connect: session(seeded, 'traveler_A').connect }), null);
  assert.ok(!seeded.log.some(sql => sql.includes('sec_audit')));
});

test('decision 52: a qa staff run declines only its own held flight risk_hold (allowed and denied)', async () => {
  const row = { owner_id: 'qa_a1b2c3_traveler', kind: 'flight', scenario: 'risk_hold', status: 'held' };
  const ownerId = 'qa_a1b2c3_traveler';
  assert.equal(staffHoldRefusal(row, { ownerId }), null);
  assert.equal(staffHoldRefusal(undefined, { ownerId }), 'not found');
  assert.equal(staffHoldRefusal(row, { ownerId: 'qa_ffffff_traveler' }), 'owned by another traveler');
  assert.equal(staffHoldRefusal(row, { ownerId, seeded: true }), 'seeded demo fixture');
  assert.equal(staffHoldRefusal({ ...row, kind: 'hotel' }, { ownerId }), 'not a flight or car risk_hold');
  assert.equal(staffHoldRefusal({ ...row, scenario: 'standard' }, { ownerId }), 'not a flight or car risk_hold');
  assert.equal(staffHoldRefusal({ ...row, status: 'pending' }, { ownerId }), 'already resolved (pending)');

  const f = fixture();
  const now = new Date('2026-12-09T16:00:00Z');
  const listed = (await f.connection.query(STAFF_RUN_HOLDS_SQL, ['qa_a1b2c3_traveler'])).rows.map(r => r.id);
  assert.ok(listed.includes(ids.staffFlight) && !listed.includes(ids.staffDone), 'the listing names the run\'s held flight risk_hold');
  // Even when handed other ids, only the run's own holds are declined.
  const results = await declineStaffRunHolds({ ...f, run: 'a1b2c3', ids: [ids.staffFlight, ids.staffDone, ids.flight, ids.hold, 'x'], now });
  assert.deepEqual(results.map(r => [r.outcome, r.reason, r.kind]), [['declined', undefined, 'flight'],
    ['skipped', 'already resolved (pending)', 'flight'], ['skipped', 'owned by another traveler', 'flight'],
    ['skipped', 'owned by another traveler', 'car'], ['skipped', 'not a trip id', undefined]]);
  assert.deepEqual(f.decisions, [{ bookingId: ids.staffFlight, version: 2, decision: 'decline', now }]);
  assert.deepEqual(f.audits.map(a => [a.actorId, a.action, a.reasonCode, a.objectId]), [['local_operator', CLEANUP_ACTION, CLEANUP_REASON, ids.staffFlight]]);
  for (const id of [ids.flight, ids.hold]) assert.equal(f.rows[id].status, 'held');
  // A malformed run id is refused before any query.
  const g = fixture();
  await assert.rejects(declineStaffRunHolds({ ...g, run: 'traveler_A', ids: [ids.staffFlight] }), /6 lowercase hex/);
  assert.deepEqual(g.log, []);
});

// The suites use these helpers as decision 52 needs (read from their source: they are browser journeys on the live
// stack, so this is the unit-level check that the wiring stays).
test('decision 52 wiring: the car journey declines its velocity holds; every qa staff suite tears down through qa-staff.mjs', async () => {
  const { readFileSync } = await import('node:fs');
  const source = path => readFileSync(new URL(path, import.meta.url), 'utf8');
  assert.match(source('../cars.mjs'), /cleanupRunHolds\(\{ holds: created\.holds, anchorId: created\.all\.find\(Boolean\), velocity: true,/);
  for (const suite of ['../staff-live.mjs', '../staff-cars.mjs', '../a11y.mjs']) {
    assert.match(source(suite), /teardown\(\{ db, run: state\.run/, suite);
    assert.doesNotMatch(source(suite), /declineStaffRunHolds|resolveRisk/, `${suite} declines through teardown only`);
  }
  // a11y reports a failed decline after its tripwire and database close, instead of skipping them.
  assert.match(source('../a11y.mjs'), /try \{ await qa\.qaStaff\.teardown\(\{ db, run: state\.run, log: \(\) => \{\} \}\); \} catch \(error\) \{ teardownError = error; \}/);
  assert.match(source('../../../infra/local/qa-staff.mjs'), /let holds = \[\];\n  let holdError = null;\n  try \{ holds = await declineHolds\(\{ db, run \}\); \}/);
});

test('a database the seed never ran on (no fixture table) is cleaned up the same way, never queried for fixtures', async () => {
  const f = fixture({ fixturesTable: false });
  const results = await declineRunHolds({ ...f, ids: [ids.hold, ids.seeded], ownerId: 'traveler_RV7' });
  // Without the table nothing is known as seeded: both of the run's own holds are declined.
  assert.deepEqual(results.map(r => r.outcome), ['declined', 'declined']);
  assert.ok(!f.log.some(sql => sql.startsWith('SELECT 1 FROM local_demo_fixtures')), 'the missing table is never queried');
});

// ---------------------------------------------------------------------------------------------------------------
// PM decision 65: a qa staff run's teardown also declines its own held car risk_hold.

test('decision 65: a qa staff run\'s teardown may decline its own held car risk_hold; nothing else of the run, and nothing of another run', () => {
  const ownerId = 'qa_a1b2c3_traveler';
  const car = { owner_id: ownerId, kind: 'car', scenario: 'risk_hold', status: 'held' };
  assert.deepEqual(STAFF_RUN_KINDS, ['flight', 'car']);
  // Allowed.
  assert.equal(staffHoldRefusal(car, { ownerId }), null);
  // Denied: another run's car, a seeded fixture, a car off the risk_hold fixture (velocity or not), a hotel, resolved.
  assert.equal(staffHoldRefusal({ ...car, owner_id: 'qa_ffffff_traveler' }, { ownerId }), 'owned by another traveler');
  assert.equal(staffHoldRefusal({ ...car, owner_id: 'traveler_A' }, { ownerId }), 'owned by another traveler');
  assert.equal(staffHoldRefusal(car, { ownerId, seeded: true }), 'seeded demo fixture');
  assert.equal(staffHoldRefusal({ ...car, scenario: 'standard' }, { ownerId, holdReason: 'high_velocity' }), 'not a flight or car risk_hold');
  assert.equal(staffHoldRefusal({ ...car, kind: 'hotel' }, { ownerId }), 'not a flight or car risk_hold');
  assert.equal(staffHoldRefusal({ ...car, status: 'pending' }, { ownerId }), 'already resolved (pending)');
  assert.equal(staffHoldRefusal({ ...car, status: 'declined' }, { ownerId }), 'already resolved (declined)');
});

test('decision 65: the teardown listing names the run\'s held flight and car risk_hold; declineStaffRunHolds declines both and names their kinds', async () => {
  const f = fixture();
  const now = new Date('2026-12-09T16:30:00Z');
  const sql = STAFF_RUN_HOLDS_SQL.replace(/\s+/g, ' ');
  assert.match(sql, /WHERE owner_id=\$1 AND kind IN \('flight','car'\) AND scenario='risk_hold' AND status='held' ORDER BY created_at, id/);
  const listed = (await f.connection.query(STAFF_RUN_HOLDS_SQL, ['qa_a1b2c3_traveler'])).rows.map(r => r.id);
  // The seeded car fixture is listed (the listing is coarse) and refused under its row lock below.
  assert.deepEqual(listed, [ids.staffFlight, ids.staffCar, ids.staffCarSeeded]);
  const results = await declineStaffRunHolds({ ...f, run: 'a1b2c3', now,
    ids: [...listed, ids.staffCarDone, ids.staffCarVelocity, ids.staffHotel, ids.otherRunCar] });
  assert.deepEqual(results.map(r => [r.outcome, r.kind, r.reason]), [
    ['declined', 'flight', undefined], ['declined', 'car', undefined], ['skipped', 'car', 'seeded demo fixture'],
    ['skipped', 'car', 'already resolved (pending)'], ['skipped', 'car', 'not a flight or car risk_hold'],
    ['skipped', 'hotel', 'not a flight or car risk_hold'], ['skipped', 'car', 'owned by another traveler']]);
  assert.ok(results.every(r => r.id.length <= 8), 'Results carry short id prefixes only.');
  assert.deepEqual(f.decisions, [{ bookingId: ids.staffFlight, version: 2, decision: 'decline', now },
    { bookingId: ids.staffCar, version: 1, decision: 'decline', now }]);
  assert.deepEqual(f.audits.map(a => [a.actorId, a.role, a.action, a.reasonCode, a.objectId]), [
    ['local_operator', 'service', CLEANUP_ACTION, CLEANUP_REASON, ids.staffFlight],
    ['local_operator', 'service', CLEANUP_ACTION, CLEANUP_REASON, ids.staffCar]]);
  // Denied: everything else keeps its status.
  for (const id of [ids.staffCarSeeded, ids.staffCarVelocity, ids.staffHotel, ids.otherRunCar]) assert.equal(f.rows[id].status, 'held', id);
  assert.equal(f.rows[ids.staffCarDone].status, 'pending');
  // Another run's listing names only that run's car.
  assert.deepEqual((await f.connection.query(STAFF_RUN_HOLDS_SQL, ['qa_ffffff_traveler'])).rows.map(r => r.id), [ids.otherRunCar]);
  // The car runs' own cleanup still refuses a qa staff owner outright.
  await assert.rejects(declineRunHolds({ ...fixture(), ids: [ids.staffCar], ownerId: 'qa_a1b2c3_traveler' }), /Refusing/);
});
