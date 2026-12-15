// Unit tests for infra/local/qa-staff.mjs with an in-memory database and API double.
import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, readFileSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { QA_ALIAS_PATTERN } from './qa-aliases.mjs';

process.env.DJL_QA_STAFF_STATE_DIR = join(mkdtempSync(join(tmpdir(), 'djl-qa-state-')), 'qa-staff');
const qa = await import('../../../infra/local/qa-staff.mjs');

function fakeDb({ taken = 0, filed = 2, teardownRows } = {}) {
  const log = [];
  const query = async (sql, params = []) => {
    log.push({ sql: sql.replace(/\s+/g, ' ').trim(), params });
    if (sql.includes('to_regclass')) return { rows: [{ people: 'sec_people', cases: 'sec_cases', risk: 'sec_risk_assignments', passkeys: 'sec_passkeys' }] };
    if (sql.includes('count(*)::int n FROM sec_people WHERE alias = ANY')) return { rows: [{ n: taken }] };
    if (sql.includes('SELECT id FROM sec_cases')) return { rowCount: filed, rows: [] };
    if (sql.startsWith('UPDATE sec_people')) {
      const rows = teardownRows ?? [{ alias: `qa_${params[1]}_support` }];
      return { rowCount: rows.length, rows };
    }
    return { rowCount: 1, rows: [] };
  };
  return { log, query, connect: async () => ({ query, release() {} }) };
}

// Sample dates per offer, as GET /v1/offers/:id returns them in details (flights have no endDate).
const offerDates = { 'hotel-refund': { startDate: '2027-02-06', endDate: '2027-02-07' }, 'flight-risk': { startDate: '2027-02-07' } };

function fakeApi() {
  const calls = [];
  let booking = 0;
  const request = async (method, path, options = {}) => {
    calls.push({ method, path, body: options.body, token: options.token });
    if (path === '/v1/session' && method === 'POST') return { status: 200, data: { token: 't'.repeat(64) } };
    if (path === '/v1/session') return { status: 204, data: null };
    const offer = /^\/v1\/offers\/([a-z-]+)$/.exec(path);
    if (offer && method === 'GET') {
      return offerDates[offer[1]] ? { status: 200, data: { id: offer[1], details: offerDates[offer[1]] } } : { status: 404, data: null };
    }
    if (path === '/v1/quotes') {
      // Like the API since Wave 1: quotes need startDate, and hotels need endDate too.
      const { offerId, startDate, endDate } = options.body ?? {};
      if (!startDate || (offerId.startsWith('hotel') && !endDate)) return { status: 400, data: { error: { code: 'INVALID_DATES' } } };
      return { status: 201, data: { id: 'q' + booking, totalMinor: 1000 } };
    }
    if (path === '/v1/bookings') return { status: 202, data: { id: `00000000-0000-4000-8000-00000000000${++booking}` } };
    if (path.startsWith('/v1/trips/')) return { status: 200, data: { status: path.endsWith('1') ? 'confirmed' : 'held' } };
    return { status: 404, data: null };
  };
  return { calls, request };
}

test('provision inserts only qa aliases for one fresh organisation and buys through the public API', async () => {
  const db = fakeDb();
  const api = fakeApi();
  const state = await qa.provision({ db, request: api.request, run: 'a1b2c3', now: new Date('2026-12-07T12:00:00Z'), log: () => {} });
  const inserts = db.log.filter(entry => entry.sql.startsWith('INSERT INTO sec_people'));
  assert.equal(inserts.length, 9);
  for (const { params } of inserts) {
    assert.match(params[0], QA_ALIAS_PATTERN);
    assert.ok(params[0].startsWith('qa_a1b2c3_') && params[0].length <= 40);
    assert.equal(params[3], 'qa_a1b2c3');
    assert.equal(params[4], 'desk');
  }
  assert.deepEqual(new Set(inserts.map(i => i.params[2])), new Set(['support', 'manager', 'risk_analyst', 'finance', 'admin', 'auditor', 'traveler']));
  assert.ok(db.log.some(entry => entry.sql.includes('pg_advisory_xact_lock') && entry.params[0] === 'djl_qa_staff_live'));
  const assignment = db.log.find(entry => entry.sql.startsWith('INSERT INTO sec_risk_assignments'));
  assert.deepEqual(assignment.params, [state.records.riskCase, 'qa_a1b2c3_risk_analyst']);
  assert.deepEqual(api.calls.filter(c => c.path === '/v1/quotes').map(c => c.body.offerId), ['hotel-refund', 'flight-risk']);
  // Quotes move each offer's sample dates to 35 days after today, keeping the sample's length (the offer is read
  // first; POST /v1/quotes requires dates). A one-way flight sample stays one-way.
  assert.deepEqual(api.calls.filter(c => c.path === '/v1/quotes').map(c => c.body),
    [{ offerId: 'hotel-refund', startDate: '2027-01-11', endDate: '2027-01-12' }, { offerId: 'flight-risk', startDate: '2027-01-11' }]);
  const order = api.calls.map(c => c.method + ' ' + c.path);
  assert.ok(order.indexOf('GET /v1/offers/hotel-refund') < order.indexOf('POST /v1/quotes'), 'The offer is read before quoting.');
  assert.ok(api.calls.filter(c => c.path.startsWith('/v1/offers/')).every(c => c.token === 't'.repeat(64)));
  assert.equal(api.calls.at(-1).method, 'DELETE', 'The traveler session is closed.');
  assert.ok(!db.log.some(entry => /UPDATE sec_passkeys|DELETE FROM|ALTER |CREATE /i.test(entry.sql)), 'No schema or passkey writes.');
});

test('the state file is private and holds no recovery material', () => {
  const state = qa.readState('a1b2c3');
  assert.equal(state.run, 'a1b2c3');
  assert.equal(qa.currentRun(), 'a1b2c3');
  const path = qa.statePath('a1b2c3');
  assert.equal(statSync(path).mode & 0o777, 0o600);
  assert.doesNotMatch(readFileSync(path, 'utf8'), /recovery|token|t{64}/i);
});

test('provision refuses a run id or organisation already present', async () => {
  await assert.rejects(qa.provision({ db: fakeDb({ taken: 1 }), request: fakeApi().request, run: 'ffffff', log: () => {} }), /already in use/);
  await assert.rejects(qa.provision({ db: fakeDb(), request: fakeApi().request, run: 'XYZ', log: () => {} }), /6 lowercase hex/);
});

test('provision fails when the bookings were not filed under the qa organisation', async () => {
  await assert.rejects(qa.provision({ db: fakeDb({ filed: 1 }), request: fakeApi().request, run: 'abcabc', log: () => {} }), /not filed under the qa organisation/);
});

test('API failures surface their status and code', async () => {
  const request = async () => ({ status: 503, data: { error: { code: 'MOCK_DISABLED' } } });
  await assert.rejects(qa.provision({ db: fakeDb(), request, run: 'bcdbcd', log: () => {} }), /Traveler session returned 503 MOCK_DISABLED/);
});

test('a failed provision deactivates the aliases it inserted and writes no state', async () => {
  const db = fakeDb({ teardownRows: [{ alias: 'qa_cdecde_support' }] });
  const request = async () => ({ status: 503, data: { error: { code: 'MOCK_DISABLED' } } });
  await assert.rejects(qa.provision({ db, request, run: 'cdecde', log: () => {} }), /503 MOCK_DISABLED \(qa run cdecde deactivated\)/);
  const update = db.log.find(entry => entry.sql.startsWith('UPDATE sec_people'));
  assert.ok(update, 'The run is deactivated after a failure.');
  assert.deepEqual(update.params, ['qa_cdecde', 'cdecde']);
  assert.equal(qa.readState('cdecde'), null);

  const filed = fakeDb({ filed: 1, teardownRows: [{ alias: 'qa_dedede_support' }] });
  await assert.rejects(qa.provision({ db: filed, request: fakeApi().request, run: 'dedede', log: () => {} }), /deactivated/);
  assert.ok(filed.log.some(entry => entry.sql.startsWith('UPDATE sec_people')));
});

test('a failed provision names the teardown command when deactivation also fails', async () => {
  const db = fakeDb();
  const inner = db.query;
  db.query = async (sql, params) => { if (sql.startsWith('UPDATE sec_people')) throw new Error('db down'); return inner(sql, params); };
  db.connect = async () => ({ query: db.query, release() {} });
  const request = async () => ({ status: 500, data: null });
  await assert.rejects(qa.provision({ db, request, run: 'efefef', log: () => {} }), /qa-staff\.py teardown efefef/);
});

test('teardown deactivates only the run organisation and rejects anything else', async () => {
  const db = fakeDb();
  assert.equal(await qa.teardown({ db, run: 'a1b2c3', log: () => {} }), 1);
  const update = db.log.find(entry => entry.sql.startsWith('UPDATE sec_people'));
  assert.match(update.sql, /SET active=false, version=version\+1 WHERE org=\$1 AND alias ~/);
  assert.deepEqual(update.params, ['qa_a1b2c3', 'a1b2c3']);
  assert.ok(qa.readState('a1b2c3').tornDown);
  await assert.rejects(qa.teardown({ db: fakeDb({ teardownRows: [{ alias: 'support' }] }), run: 'a1b2c3', log: () => {} }), /non-qa alias/);
});

// PM decisions 52 and 65: teardown declines the run's own held flight and car risk_hold before it deactivates the aliases.
test('teardown declines the run\'s held flight risk_hold first, then deactivates (allowed)', async () => {
  const db = fakeDb();
  const deactivated = () => db.log.some(entry => entry.sql.startsWith('UPDATE sec_people'));
  const seen = [];
  const lines = [];
  const declineHolds = async ({ run }) => { seen.push([run, deactivated()]); return [{ id: 'aaaaaaaa', outcome: 'declined', kind: 'flight' }]; };
  assert.equal(await qa.teardown({ db, run: 'b1b2b3', log: line => lines.push(line), declineHolds }), 1);
  assert.deepEqual(seen, [['b1b2b3', false]], 'the hold is declined while the run is still active');
  assert.ok(deactivated());
  assert.match(lines.join('\n'), /Declined 1 held risk_hold booking\(s\) of the run \(flight: 1, car: 0\)\./);
  // A hold a risk analyst already released is not a failure.
  const released = async () => [{ id: 'aaaaaaaa', outcome: 'skipped', reason: 'already resolved (pending)' }];
  assert.equal(await qa.teardown({ db: fakeDb(), run: 'b1b2b3', log: () => {}, declineHolds: released }), 1);
});

test('teardown still deactivates when the decline fails or leaves a hold, then reports it (denied)', async () => {
  for (const declineHolds of [
    async () => { throw new Error('Only the isolated synthetic provider configuration is implemented.'); },
    async () => [{ id: 'aaaaaaaa', outcome: 'skipped', reason: 'seeded demo fixture' }],
  ]) {
    const db = fakeDb();
    await assert.rejects(qa.teardown({ db, run: 'c1c2c3', log: () => {}, declineHolds }),
      /qa run c1c2c3 was deactivated, but its held flight or car risk_hold booking\(s\) were not declined: .*qa-cleanup-holds/);
    assert.ok(db.log.some(entry => entry.sql.startsWith('UPDATE sec_people')), 'the aliases are deactivated anyway');
  }
});

test('the default hold decline lists the run traveler\'s held flight and car risk_hold only, and builds nothing when there is none', async () => {
  const db = fakeDb();
  assert.deepEqual(await qa.declineRunRiskHolds({ db, run: 'd1d2d3' }), []);
  const listing = db.log.find(entry => entry.sql.includes('FROM travel_bookings'));
  assert.match(listing.sql, /WHERE owner_id=\$1 AND kind IN \('flight','car'\) AND scenario='risk_hold' AND status='held'/);
  assert.deepEqual(listing.params, ['qa_d1d2d3_traveler']);
  // The real teardown path uses it: with no hold it needs no stack configuration at all.
  const lines = [];
  assert.equal(await qa.teardown({ db: fakeDb(), run: 'd1d2d3', log: line => lines.push(line) }), 1);
  assert.match(lines.join('\n'), /Declined 0 held risk_hold booking\(s\) of the run \(flight: 0, car: 0\)\./);
  await assert.rejects(qa.declineRunRiskHolds({ db, run: 'not-a-run' }), /6 lowercase hex/);
});

// PM decision 65: the car risk_hold a `cars` run bought (when its journey did not release it) is declined at teardown too.
test('teardown declines the run\'s held car risk_hold too and counts the declines per kind (allowed)', async () => {
  const lines = [];
  const declineHolds = async () => [{ id: 'aaaaaaaa', outcome: 'declined', kind: 'flight' }, { id: 'bbbbbbbb', outcome: 'declined', kind: 'car' },
    { id: 'cccccccc', outcome: 'skipped', kind: 'car', reason: 'already resolved (pending)' }];
  assert.equal(await qa.teardown({ db: fakeDb(), run: 'e1e2e3', log: line => lines.push(line), declineHolds }), 1);
  assert.match(lines.join('\n'), /Declined 2 held risk_hold booking\(s\) of the run \(flight: 1, car: 1\)\./);
  assert.doesNotMatch(lines.join('\n'), /aaaaaaaa|bbbbbbbb|qa_e1e2e3_traveler/, 'the line carries counts only');
  assert.equal(qa.declinedByKind([{ outcome: 'declined', kind: 'car' }, { outcome: 'declined', kind: 'car' }, { outcome: 'skipped', kind: 'flight' }]),
    '2 held risk_hold booking(s) of the run (flight: 0, car: 2)');
});

test('teardown reports a car risk_hold it could not decline, after deactivating the run (denied)', async () => {
  for (const left of [
    { id: 'bbbbbbbb', outcome: 'skipped', kind: 'car', reason: 'seeded demo fixture' },
    { id: 'bbbbbbbb', outcome: 'skipped', kind: 'car', reason: 'not a flight or car risk_hold' },
  ]) {
    const db = fakeDb();
    const lines = [];
    const declineHolds = async () => [{ id: 'aaaaaaaa', outcome: 'declined', kind: 'flight' }, left];
    await assert.rejects(qa.teardown({ db, run: 'f1f2f3', log: line => lines.push(line), declineHolds }),
      new RegExp(`its held flight or car risk_hold booking\\(s\\) were not declined: .*${left.reason}.*qa-cleanup-holds`));
    assert.ok(db.log.some(entry => entry.sql.startsWith('UPDATE sec_people')), 'the aliases are deactivated anyway');
    assert.match(lines.join('\n'), /Declined 1 held risk_hold booking\(s\) of the run \(flight: 1, car: 0\)\./);
  }
});

test('state files that do not match their run are rejected', () => {
  assert.equal(qa.readState('000000'), null);
  assert.throws(() => qa.writeState({ run: '../x' }), /6 lowercase hex/);
});

test('a missing offer stops provisioning with the offer step named, before any quote', async () => {
  const api = fakeApi();
  const request = (method, path, options) => path === '/v1/offers/flight-risk' ? Promise.resolve({ status: 404, data: null }) : api.request(method, path, options);
  await assert.rejects(qa.provision({ db: fakeDb(), request, run: 'cdcdcd', log: () => {} }), /Offer flight-risk returned 404 \(qa run cdcdcd deactivated\)/);
  assert.equal(api.calls.filter(c => c.path === '/v1/quotes').length, 1, 'Only the hotel was quoted before the missing flight offer.');
});

function carApi({ held = 'held' } = {}) {
  const calls = [];
  let booking = 0;
  const request = async (method, path, options = {}) => {
    calls.push({ method, path, body: options.body, token: options.token });
    if (path === '/v1/session' && method === 'POST') return { status: 200, data: { token: 'c'.repeat(64) } };
    if (path === '/v1/session') return { status: 204, data: null };
    if (path === '/v1/quotes') {
      const { pickup, pickupDate, pickupTime, dropoffDate, dropoffTime, driverAge } = options.body ?? {};
      if (!pickup || !pickupDate || !pickupTime || !dropoffDate || !dropoffTime || !driverAge) return { status: 400, data: { error: { code: 'INVALID_DATES' } } };
      return { status: 201, data: { id: 'cq' + booking, totalMinor: 16272 } };
    }
    if (path === '/v1/bookings') return { status: 202, data: { id: `00000000-0000-4000-8000-0000000001${++booking}0` } };
    if (path.startsWith('/v1/trips/')) return { status: 200, data: { status: path.endsWith('110') ? held : 'confirmed' } };
    return { status: 404, data: null };
  };
  return { calls, request };
}

test('addCarRecords buys a held and a refund-outage car with rental fields, files them and assigns the hold', async () => {
  const db = fakeDb();
  const base = await qa.provision({ db, request: fakeApi().request, run: 'ca2ca2', log: () => {} });
  const api = carApi();
  const state = await qa.addCarRecords({ db, request: api.request, state: base, now: new Date('2026-12-07T12:00:00Z'), log: () => {} });
  const quotes = api.calls.filter(c => c.path === '/v1/quotes').map(c => c.body);
  assert.deepEqual(quotes.map(q => [q.offerId, q.driverAge]), [['car-risk-hold', '21_24'], ['car-refund-outage', '25_69']]);
  for (const quote of quotes) {
    assert.deepEqual({ pickup: quote.pickup, pickupDate: quote.pickupDate, dropoffDate: quote.dropoffDate, pickupTime: quote.pickupTime },
      { pickup: 'YYZ', pickupDate: '2027-01-11', dropoffDate: '2027-01-14', pickupTime: '10:00' });
    assert.ok(!('totalMinor' in quote), 'No client price is sent.');
  }
  const bookings = api.calls.filter(c => c.path === '/v1/bookings').map(c => c.body);
  assert.ok(bookings.every(b => b.passengerName === qa.QA_CAR_DRIVER && b.contactEmail === 'qa-ca2ca2@example.invalid'));
  assert.equal(state.records.carRiskCase, '00000000-0000-4000-8000-000000000110');
  assert.equal(state.records.carCase, '00000000-0000-4000-8000-000000000120');
  assert.equal(state.records.hotelCase, base.records.hotelCase, 'Existing records are kept.');
  const assignment = db.log.filter(entry => entry.sql.startsWith('INSERT INTO sec_risk_assignments')).at(-1);
  assert.deepEqual(assignment.params, [state.records.carRiskCase, 'qa_ca2ca2_risk_analyst']);
  assert.equal(api.calls.at(-1).method, 'DELETE', 'The traveler session is closed.');
  assert.deepEqual(qa.readState('ca2ca2').records.carCase, state.records.carCase);
});

test('addCarRecords refuses a torn-down run and car rentals filed outside the qa organisation', async () => {
  await assert.rejects(qa.addCarRecords({ db: fakeDb(), request: carApi().request, state: { run: 'ca3ca3', tornDown: 'x' }, log: () => {} }), /torn down/);
  const base = await qa.provision({ db: fakeDb(), request: fakeApi().request, run: 'ca4ca4', log: () => {} });
  await assert.rejects(qa.addCarRecords({ db: fakeDb({ filed: 1 }), request: carApi().request, state: base, log: () => {} }), /car rentals were not filed/);
});

test('qa travel dates follow the clock: no fixed sample date is ever quoted, and a later clock moves them', async () => {
  for (const [now, start] of [['2026-12-07T12:00:00Z', '2027-01-11'], ['2027-06-30T23:30:00Z', '2027-08-04']]) {
    const api = fakeApi();
    await qa.provision({ db: fakeDb(), request: api.request, run: 'dadada', now: new Date(now), log: () => {} });
    const bodies = api.calls.filter(c => c.path === '/v1/quotes').map(c => c.body);
    assert.deepEqual(bodies.map(b => b.startDate), [start, start]);
    assert.ok(bodies.every(b => !['2027-02-06', '2027-02-07'].includes(b.startDate) && b.endDate !== '2027-02-07'), 'Sample dates are never sent.');
    assert.equal(bodies[1].endDate, undefined, 'The one-way flight sample stays one-way.');
  }
});
