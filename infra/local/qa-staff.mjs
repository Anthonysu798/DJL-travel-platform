// Provision additive qa_<run>_* synthetic staff aliases on the RUNNING local stack.
//
// - No migration and no trigger change. Rows are inserted directly into sec_people for a fresh
//   organisation qa_<run>/desk, so seeded aliases, their passkeys and their queues are never touched.
// - Two qa-owned bookings are bought through the public API as the qa traveler (hotel-refund and
//   flight-risk), 35 days after today in UTC, with the offer's own sample length (the API's browse default
//   is also today + 35 days, but in the property or origin zone, so the run sets its dates itself). The existing
//   case trigger files them under qa_<run>/desk. The held flight is
//   added to the qa analyst's risk assignments so the analyst queue has a record.
// - Recovery codes are derived in-process by the browser suites (passkeys.recoveryCodeFor) and are
//   never printed or stored. The state file holds only the run id, aliases and opaque record ids.
// - Teardown first declines the run's own held flight risk_hold (PM decision 52) and car risk_hold (PM decision 65)
//   bookings (the qa traveler's flight-risk purchase and, after `cars`, its car-risk-hold rental, unless a risk analyst
//   already released or declined them), through the bookings service risk decision with an audit row
//   (lib/qa-cleanup.mjs declineStaffRunHolds), then deactivates the run's people (active=false, version+1, which
//   revokes sessions). Rows are kept because of foreign keys and the append-only audit table.
//
// Usage (through infra/local/qa-staff.py, which supplies the stack environment):
// - addCarRecords (command `cars [run]`) adds two qa-owned car rentals to a provisioned run: car-risk-hold
//   (held, assigned to the qa analyst) and car-refund-outage (confirmed). Dates are 35 days ahead.
//
//   provision | cars [run] | status [run] | teardown [run] | list | dry-run
import { chmodSync, existsSync, lstatSync, mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';
import { randomUUID } from 'node:crypto';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import { QA_SLOTS, QA_TEAM, assertRun, isQaAlias, newRunId, qaAliases, qaOrg } from '../../tests/browser/lib/qa-aliases.mjs';
import { apiOrigin } from '../../tests/browser/lib/origins.mjs';
import { carQuoteBody, rentalWindow } from '../../tests/browser/lib/cars.mjs';
import { shiftedDates } from '../../tests/browser/lib/dates.mjs';
import { STAFF_RUN_HOLDS_SQL, STAFF_RUN_KINDS, declineStaffRunHolds } from '../../tests/browser/lib/qa-cleanup.mjs';

const root = fileURLToPath(new URL('../../', import.meta.url));
// DJL_QA_STAFF_STATE_DIR lets unit tests keep state in a temporary folder.
export const stateDir = process.env.DJL_QA_STAFF_STATE_DIR ? resolve(process.env.DJL_QA_STAFF_STATE_DIR) : resolve(root, 'artifacts/local/qa-staff');
const lockName = 'djl_qa_staff_live';
// Days between today and the qa hotel stay and flight (the car rentals use the same lead).
export const QA_TRAVEL_LEAD_DAYS = 35;

function ensureStateDir() {
  for (const path of [resolve(stateDir, '..'), stateDir]) {
    if (existsSync(path) && lstatSync(path).isSymbolicLink()) throw new Error('Refusing redirected QA state directory.');
  }
  mkdirSync(stateDir, { recursive: true, mode: 0o700 });
}

export function statePath(run) {
  return resolve(stateDir, assertRun(run) + '.json');
}

export function writeState(state) {
  ensureStateDir();
  const path = statePath(state.run);
  const temporary = path + '.' + process.pid + '.tmp';
  writeFileSync(temporary, JSON.stringify(state, null, 2) + '\n', { mode: 0o600, flag: 'wx' });
  renameSync(temporary, path);
  writeFileSync(resolve(stateDir, 'current'), state.run + '\n', { mode: 0o600 });
  chmodSync(path, 0o600);
}

export function currentRun() {
  const pointer = resolve(stateDir, 'current');
  if (!existsSync(pointer)) return null;
  const run = readFileSync(pointer, 'utf8').trim();
  return /^[0-9a-f]{6}$/.test(run) ? run : null;
}

export function readState(run = currentRun()) {
  if (!run) return null;
  const path = statePath(run);
  if (!existsSync(path) || lstatSync(path).isSymbolicLink()) return null;
  const state = JSON.parse(readFileSync(path, 'utf8'));
  if (state.run !== run || Object.values(state.aliases ?? {}).some(alias => !isQaAlias(alias, run))) {
    throw new Error('QA state file does not match its run id.');
  }
  return state;
}

// Minimal JSON client for the public API. No browser Origin header is sent (server-side caller).
export function apiClient(origin = apiOrigin()) {
  return async function request(method, path, { token, body, headers = {} } = {}) {
    const response = await fetch(origin + path, {
      method,
      headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}), ...headers },
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: AbortSignal.timeout(15_000),
    });
    const text = await response.text();
    let data = null;
    try { data = text ? JSON.parse(text) : null; } catch { data = null; }
    return { status: response.status, data };
  };
}

function expectStatus(result, status, step) {
  if (result.status !== status) {
    throw new Error(`${step} returned ${result.status} ${result.data?.error?.code ?? ''}`.trim());
  }
  return result.data;
}

async function buy(request, token, offerId, run, now = new Date()) {
  // Quotes require explicit travel dates. The offer's sample dates come from the server clock (today + 35 days in
  // the property or origin zone); the trip is set to 35 days after today in UTC with the sample's length (one-way
  // flights stay one-way), so a qa run never depends on the server's browse default or its zone.
  const offer = expectStatus(await request('GET', `/v1/offers/${encodeURIComponent(offerId)}`, { token }), 200, 'Offer ' + offerId);
  const { startDate, endDate } = shiftedDates(offer.details ?? {}, { now, lead: QA_TRAVEL_LEAD_DAYS });
  const quote = expectStatus(await request('POST', '/v1/quotes', {
    token, body: { offerId, startDate, ...(endDate ? { endDate } : {}) },
  }), 201, 'Quote ' + offerId);
  return expectStatus(await request('POST', '/v1/bookings', {
    token, headers: { 'Idempotency-Key': randomUUID() },
    body: {
      quoteId: quote.id, acceptedTotalMinor: quote.totalMinor, paymentToken: 'tok_mock_success',
      passengerName: 'QA Synthetic Guest', contactEmail: `qa-${run}@example.invalid`,
    },
  }), 202, 'Purchase ' + offerId);
}

async function waitFor(request, token, id, accept, step, attempts = 80) {
  let trip;
  for (let attempt = 0; attempt < attempts; attempt++) {
    trip = expectStatus(await request('GET', '/v1/trips/' + id, { token }), 200, step);
    if (accept(trip)) return trip;
    await new Promise(done => setTimeout(done, 400));
  }
  throw new Error(step + ' did not reach the expected state (last status ' + trip?.status + ').');
}

export async function checkPreconditions(db) {
  const { rows } = await db.query(`SELECT to_regclass('sec_people') people, to_regclass('sec_cases') cases,
    to_regclass('sec_risk_assignments') risk, to_regclass('sec_passkeys') passkeys`);
  const missing = Object.entries(rows[0]).filter(([, value]) => !value).map(([key]) => key);
  if (missing.length) throw new Error('Migrations missing on this database: ' + missing.join(', '));
}

export async function provision({ db, request = apiClient(), run = newRunId(), now = new Date(), log = console.log } = {}) {
  assertRun(run);
  await checkPreconditions(db);
  const org = qaOrg(run);
  const aliases = qaAliases(run);
  await transaction(db, async c => {
    await c.query('SELECT pg_advisory_xact_lock(hashtext($1))', [lockName]);
    const taken = await c.query('SELECT count(*)::int n FROM sec_people WHERE alias = ANY($1::text[]) OR org=$2', [Object.values(aliases), org]);
    if (taken.rows[0].n) throw new Error('QA run id already in use; retry for a new run id.');
    for (const [slot, alias] of Object.entries(aliases)) {
      const { role, audience } = QA_SLOTS[slot];
      if (!isQaAlias(alias, run)) throw new Error('Refusing a non-qa alias.');
      await c.query(`INSERT INTO sec_people(alias,person_id,audience,role,org,team) VALUES ($1,$1,$2,$3,$4,$5)`,
        [alias, audience, role, org, QA_TEAM]);
    }
  });
  log(`Provisioned ${Object.keys(aliases).length} qa aliases for run ${run} in organisation ${org}/${QA_TEAM}.`);

  let state;
  try {
    const records = await createRecords({ request, aliases, run, now });
    await transaction(db, async c => {
      await c.query('SELECT pg_advisory_xact_lock(hashtext($1))', [lockName]);
      const cases = await c.query('SELECT id FROM sec_cases WHERE id = ANY($1::text[]) AND org=$2 AND team=$3',
        [[records.hotelCase, records.riskCase], org, QA_TEAM]);
      if (cases.rowCount !== 2) throw new Error('QA bookings were not filed under the qa organisation.');
      await c.query('INSERT INTO sec_risk_assignments(case_id,analyst) VALUES ($1,$2) ON CONFLICT DO NOTHING',
        [records.riskCase, aliases.risk_analyst]);
    });
    state = { run, org, team: QA_TEAM, createdAt: new Date().toISOString(), aliases, records, tornDown: null };
    writeState(state);
  } catch (error) {
    // Never leave active qa staff accounts behind without a state file that names them.
    const retired = await deactivate(db, run).catch(() => null);
    error.message += retired === null
      ? ` (qa run ${run} could not be deactivated; run: python3 infra/local/qa-staff.py teardown ${run})`
      : ` (qa run ${run} deactivated)`;
    throw error;
  }
  log('Created a confirmed qa hotel case and a held qa flight case through the public API.');
  return state;
}

// The qa traveler buys two synthetic offers through the public API; the session is always closed.
async function createRecords({ request, aliases, run, now }) {
  const session = expectStatus(await request('POST', '/v1/session', { body: { audience: 'traveler', alias: aliases.traveler } }), 200, 'Traveler session');
  const token = session.token;
  try {
    const hotel = await buy(request, token, 'hotel-refund', run, now);
    const risk = await buy(request, token, 'flight-risk', run, now);
    await waitFor(request, token, hotel.id, trip => trip.status === 'confirmed', 'Hotel confirmation');
    await waitFor(request, token, risk.id, trip => trip.status === 'held', 'Risk hold');
    return { hotelCase: hotel.id, riskCase: risk.id };
  } finally {
    await request('DELETE', '/v1/session', { token }).catch(() => {});
  }
}

// Synthetic lead driver and contact for qa car rentals. Staff surfaces must never show either.
export const QA_CAR_DRIVER = 'Qa Synthetic Driver';
export const qaCarContact = run => `qa-${assertRun(run)}@example.invalid`;

// Buy one car offer as the qa traveler. The server rebuilds the price from the rental fields.
export async function buyCar(request, token, offerId, run, rental) {
  const quote = expectStatus(await request('POST', '/v1/quotes', { token, body: carQuoteBody(offerId, rental) }), 201, 'Quote ' + offerId);
  return expectStatus(await request('POST', '/v1/bookings', {
    token, headers: { 'Idempotency-Key': randomUUID() },
    body: { quoteId: quote.id, acceptedTotalMinor: quote.totalMinor, paymentToken: 'tok_mock_success',
      passengerName: QA_CAR_DRIVER, contactEmail: qaCarContact(run) },
  }), 202, 'Purchase ' + offerId);
}

// Two qa-owned car rentals for a provisioned run: a held car (assigned to the qa analyst) and a confirmed
// car on the refund-outage fixture. The state file gains records.carRiskCase and records.carCase.
export async function addCarRecords({ db, request = apiClient(), state, now = new Date(), log = console.log }) {
  assert(state && !state.tornDown, 'QA run is not provisioned or was torn down.');
  const { run, aliases, org } = state;
  const rental = { pickup: 'YYZ', ...rentalWindow(now, { zone: 'America/Toronto', lead: QA_TRAVEL_LEAD_DAYS }) };
  const session = expectStatus(await request('POST', '/v1/session', { body: { audience: 'traveler', alias: aliases.traveler } }), 200, 'Traveler session');
  let records;
  try {
    const risk = await buyCar(request, session.token, 'car-risk-hold', run, { ...rental, driverAge: '21_24' });
    const refund = await buyCar(request, session.token, 'car-refund-outage', run, { ...rental, driverAge: '25_69' });
    await waitFor(request, session.token, risk.id, trip => trip.status === 'held', 'Car risk hold');
    await waitFor(request, session.token, refund.id, trip => trip.status === 'confirmed', 'Car confirmation');
    records = { carRiskCase: risk.id, carCase: refund.id };
  } finally {
    await request('DELETE', '/v1/session', { token: session.token }).catch(() => {});
  }
  await transaction(db, async c => {
    await c.query('SELECT pg_advisory_xact_lock(hashtext($1))', [lockName]);
    const cases = await c.query('SELECT id FROM sec_cases WHERE id = ANY($1::text[]) AND org=$2 AND team=$3',
      [[records.carRiskCase, records.carCase], org, QA_TEAM]);
    if (cases.rowCount !== 2) throw new Error('QA car rentals were not filed under the qa organisation.');
    await c.query('INSERT INTO sec_risk_assignments(case_id,analyst) VALUES ($1,$2) ON CONFLICT DO NOTHING',
      [records.carRiskCase, aliases.risk_analyst]);
  });
  const next = { ...state, records: { ...state.records, ...records } };
  writeState(next);
  log('Created a held qa car rental (assigned to the qa analyst) and a confirmed qa car rental on the refund-outage fixture.');
  return next;
}

function assert(condition, message) {
  if (!condition) throw new Error(message);
}

async function deactivate(db, run) {
  const result = await transaction(db, async c => {
    await c.query('SELECT pg_advisory_xact_lock(hashtext($1))', [lockName]);
    return c.query(`UPDATE sec_people SET active=false, version=version+1
      WHERE org=$1 AND alias ~ ('^qa_' || $2::text || '_[a-z_]+$') AND active RETURNING alias`, [qaOrg(run), run]);
  });
  if (result.rows.some(row => !isQaAlias(row.alias, run))) throw new Error('Teardown matched a non-qa alias.');
  return result.rowCount;
}

/**
 * The run's own held flight and car risk_hold bookings (normally the flight its qa traveler bought at provisioning and,
 * after `cars`, the car-risk-hold rental), declined through the bookings service (PM decisions 52 and 65). The service
 * is built only when there is something to decline, so a run whose holds a risk analyst already released needs nothing
 * more. Returns one { id, outcome, kind, reason? } per hold.
 */
export async function declineRunRiskHolds({ db, run }) {
  const { rows } = await db.query(STAFF_RUN_HOLDS_SQL, [qaAliases(run).traveler]);
  if (!rows.length) return [];
  const config = mockConfig();
  const security = await import('../../services/api/src/security/index.mjs');
  const { bookingsService } = await import('../../services/api/src/modules/bookings/service.mjs');
  return declineStaffRunHolds({ db, transaction, service: bookingsService(db, security, config), writeAudit: security.writeAudit,
    run, ids: rows.map(row => row.id), now: config.now() });
}

/** "2 held risk_hold booking(s) of the run (flight: 1, car: 1)": the declines, in total and per kind. Counts only. */
export function declinedByKind(holds) {
  const declined = holds.filter(hold => hold.outcome === 'declined');
  const kinds = STAFF_RUN_KINDS.map(kind => `${kind}: ${declined.filter(hold => hold.kind === kind).length}`).join(', ');
  return `${declined.length} held risk_hold booking(s) of the run (${kinds})`;
}

/**
 * Retire a qa run: decline its own held flight and car risk_hold bookings, then deactivate its people. The aliases are
 * deactivated even when the decline fails; the failure is then thrown (after the state file records the teardown), so
 * the calling suite records it instead of leaving a hold behind unnoticed. `declineHolds` is replaceable for tests.
 */
export async function teardown({ db, run, log = console.log, declineHolds = declineRunRiskHolds }) {
  assertRun(run);
  let holds = [];
  let holdError = null;
  try { holds = await declineHolds({ db, run }); }
  catch (error) { holdError = error; }
  const rowCount = await deactivate(db, run);
  const state = readState(run);
  if (state) writeState({ ...state, tornDown: new Date().toISOString() });
  log(`Deactivated ${rowCount} qa aliases for run ${run}; their sessions are revoked. Declined ${declinedByKind(holds)}.`);
  // A hold a risk analyst resolved meanwhile is not left behind; anything else that was not declined is.
  const left = holds.filter(hold => hold.outcome !== 'declined' && !/^already resolved/.test(hold.reason ?? ''));
  if (holdError || left.length) {
    const why = holdError ? String(holdError.message ?? holdError).split('\n')[0].slice(0, 200) : JSON.stringify(left);
    throw new Error(`qa run ${run} was deactivated, but its held flight or car risk_hold booking(s) were not declined: ${why}` +
      ' (python3 infra/local/stack.py qa-cleanup-holds declines them later).');
  }
  return rowCount;
}

export async function status({ db, run }) {
  assertRun(run);
  const { rows } = await db.query(`SELECT role, active, (SELECT count(*)::int FROM sec_passkeys k WHERE k.alias=p.alias) passkeys
    FROM sec_people p WHERE org=$1 ORDER BY alias`, [qaOrg(run)]);
  return { run, people: rows.length, active: rows.filter(r => r.active).length, enrolled: rows.filter(r => r.passkeys).length,
    roles: [...new Set(rows.filter(r => r.active).map(r => r.role))].sort() };
}

export async function listRuns(db) {
  const { rows } = await db.query(`SELECT substr(org,4) run, count(*)::int people, count(*) FILTER (WHERE active)::int active
    FROM sec_people WHERE org ~ '^qa_[0-9a-f]{6}$' GROUP BY org ORDER BY org`);
  return rows;
}

export async function dryRun({ db, log = console.log }) {
  await checkPreconditions(db);
  const sample = qaAliases('000000');
  const { rows } = await db.query("SELECT count(*)::int n FROM sec_people WHERE org ~ '^qa_[0-9a-f]{6}$'");
  log('Dry run: configuration is synthetic and the database is reachable. No rows written.');
  log('Would insert, for a fresh 6-hex run id, organisation qa_<run>/' + QA_TEAM + ' with aliases:');
  for (const [slot, alias] of Object.entries(sample)) log(`  ${alias.replace('000000', '<run>')}  role=${QA_SLOTS[slot].role}`);
  log(`Would buy hotel-refund and flight-risk ${QA_TRAVEL_LEAD_DAYS} days ahead through the public API as the qa traveler, then assign the hold to the qa analyst.`);
  log(`Existing qa people on this database: ${rows[0].n}.`);
}

async function main(argv) {
  const [command = 'status', argument] = argv;
  const config = mockConfig();
  const db = openDatabase(config.databaseUrl);
  try {
    if (command === 'dry-run') return await dryRun({ db });
    if (command === 'provision') {
      const state = await provision({ db });
      console.log(JSON.stringify({ run: state.run, org: state.org, aliases: Object.keys(state.aliases).length }));
      return;
    }
    if (command === 'list') return console.log(JSON.stringify(await listRuns(db), null, 2));
    const run = argument ?? currentRun();
    if (!run) throw new Error('No QA run recorded. Run: python3 infra/local/qa-staff.py provision');
    if (command === 'teardown') return void await teardown({ db, run });
    if (command === 'cars') {
      const state = await addCarRecords({ db, state: readState(run) });
      return console.log(JSON.stringify({ run: state.run, cars: 2 }));
    }
    if (command === 'status') return console.log(JSON.stringify(await status({ db, run }), null, 2));
    throw new Error('Unknown command. Use provision, cars, status, teardown, list or dry-run.');
  } finally {
    await db.end();
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  main(process.argv.slice(2)).catch(error => { console.error(error.message); process.exitCode = 1; });
}
