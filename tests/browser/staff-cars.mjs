// Car facts in the staff workspace on the RUNNING local stack (staff http://localhost:3001, API :4300,
// PostgreSQL 55439), with additive qa_<run>_* aliases only. Spec: docs/integrations/car-rentals-spec.md.
//
// A fresh qa run (infra/local/qa-staff.mjs provision + addCarRecords) buys two car rentals as the qa traveler
// with a synthetic lead driver, a 21–24 or 25–69 age band and a synthetic contact email:
//   - car-risk-hold: held, in the qa analyst's risk queue
//   - car-refund-outage: confirmed; the qa manager requests a 1.00 refund, the refund processor outage is set
//     with infra/local/scenario.mjs (audited, this booking only), qa finance approves, the refund lands in
//     Review, then refunds are restored and the redrive settles it
// Each queue lists the record; each record (risk, case and refund) shows Booking type 'Car rental', Pick-up and
// Drop-off as counter, human date and 24-hour counter time with the zone as a place ('YYZ · Mon, Jan 11, 2027 ·
// 10:00 (Toronto time)', never an ISO date or an IANA id), Vehicle class and Rental company, and neither the page
// text nor the serialized page data carries the driver name, the age band or the contact. Each record also fits a
// 390 px wide window with no horizontal scroll.
// Denied: the manager cannot open the car risk record, an unassigned support alias cannot open the car
// case, finance cannot open the car case, the risk analyst cannot open the car refund, and a hotel case shows
// Booking type 'Hotel' and no car rows. A before/after tripwire guards seeded rows; teardown retires the run's
// aliases.
//
//   node tests/browser/staff-cars.mjs          provision, walk, tear down
//   node tests/browser/staff-cars.mjs --keep   leave the run's aliases active afterwards
// Run it through infra/local/test-all.py (car group) or with the stack environment from infra/local/stack.py.
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';
import { QA_CAR_DRIVER, addCarRecords, apiClient, provision, qaCarContact, teardown } from '../../infra/local/qa-staff.mjs';
import { launchChromium } from './lib/browser.mjs';
import { createOutput, repoRoot } from './lib/output.mjs';
import { staffOrigin } from './lib/origins.mjs';
import { isQaAlias } from './lib/qa-aliases.mjs';
import { copyProblems, serializedLeaks, staffLeaks } from './lib/cars.mjs';
import { assertStaffAppInteractive, button, enrollAndSignIn, maskedScreenshot, newStaffPage, verifyPasskey } from './lib/staff-session.mjs';
import * as ui from './lib/staff-selectors.mjs';
import { compareSnapshots, describeChanges, snapshotProtected } from './lib/tripwire.mjs';
import { captureWidths } from './lib/layout.mjs';

const { values: options } = parseArgs({ options: { keep: { type: 'boolean', default: false } } });
const origin = staffOrigin();
const config = mockConfig();
const db = openDatabase(config.databaseUrl);
const request = apiClient();
const out = createOutput();
const shots = out.dir('staff-cars');
const secrets = new Set();
const results = [];
const redact = text => [...secrets].reduce((value, secret) => value.split(secret).join('[redacted]'), String(text));
const firstLine = error => redact(error?.message ?? error).split('\n').find(Boolean)?.slice(0, 240) ?? 'error';

async function check(role, step, fn) {
  const started = Date.now();
  try {
    await fn();
    results.push({ role, step, result: 'pass', ms: Date.now() - started });
    console.log(`PASS ${role}: ${step}`);
  } catch (error) {
    results.push({ role, step, result: 'fail', reason: firstLine(error), ms: Date.now() - started });
    console.log(`FAIL ${role}: ${step}: ${firstLine(error)}`);
    throw Object.assign(new Error('role stopped'), { recorded: true });
  }
}

async function role(name, fn) {
  try { await fn(); }
  catch (error) { if (!error.recorded) results.push({ role: name, step: 'unexpected', result: 'fail', reason: firstLine(error) }); }
}

async function signedIn(browser, alias, module) {
  assert.ok(isQaAlias(alias), 'staff-cars only signs in qa_<run>_* aliases.');
  const { rows: [person] } = await db.query('SELECT * FROM sec_people WHERE alias=$1 AND active', [alias]);
  assert.ok(person, 'QA alias is not active: ' + alias);
  const code = recoveryCodeFor(person);
  secrets.add(code);
  const { page } = await newStaffPage(browser);
  await enrollAndSignIn(page, { origin, alias, recoveryCode: code });
  await page.locator(ui.moduleLink(module)).first().waitFor();
  return page;
}

async function openRecord(page, path, heading = ui.headings.recordDetails) {
  await page.goto(origin + path);
  await page.getByRole('heading', { name: heading }).first().waitFor();
}

async function expectDenied(page, path) {
  await page.goto(origin + path);
  await page.getByRole('heading', { name: ui.headings.unavailable }).first().waitFor();
  assert.equal(await page.locator(ui.hooks.details).count(), 0, 'A denied record shows no field list.');
}

const plain = text => String(text).replace(/[  ]/g, ' ');

// The record's field list shows Booking type 'Car rental' and the four car facts with the expected values, and
// nothing personal.
// 'YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)': counter, human date, 24-hour counter time, zone as a place.
const counterTime = (code, place) => `${code} · [A-Z][a-z]{2}, [A-Z][a-z]{2} \\d{1,2}, \\d{4} · (?:[01]\\d|2[0-3]):[0-5]\\d \\(${place} time\\)`;

async function expectCarFacts(page, { vehicleClass, supplier, pickup = 'YYZ', place = 'Toronto' }, people) {
  const details = plain(await page.locator(ui.hooks.details).first().innerText());
  assert.match(details, new RegExp(`${ui.recordFields.bookingType}\\s*${ui.fieldValues.carRental}`), 'Booking type row: ' + details.replace(/\s+/g, ' ').slice(0, 300));
  assert.match(details, new RegExp(`${ui.recordFields.pickUp}\\s*${counterTime(pickup, place)}\\s*$`, 'm'), 'Pick-up row: ' + details.replace(/\s+/g, ' ').slice(0, 300));
  assert.doesNotMatch(details, new RegExp(`^${ui.forbiddenLabels.pickup}$`, 'm'), 'The pick-up label reads "Pick-up", never "Pickup".');
  assert.match(details, new RegExp(`${ui.recordFields.dropOff}\\s*${counterTime(pickup, place)}\\s*$`, 'm'), 'Drop-off row: ' + details.replace(/\s+/g, ' ').slice(0, 300));
  assert.doesNotMatch(details, /\d{4}-\d{2}-\d{2}|\b[A-Z][a-z]+\/[A-Z][A-Za-z_]+\b| local\b/, 'Car facts show no ISO date, IANA zone id or bare "local".');
  assert.match(details, new RegExp(`${ui.recordFields.vehicleClass}\\s*${vehicleClass}`), 'Vehicle class row');
  assert.match(details, new RegExp(`${ui.recordFields.rentalCompany}\\s*${supplier}`), 'Rental company row');
  // Review: the whole record (not only the car rows) follows the copy rules: no amount without a currency code, no
  // IANA id or UTC label, no ISO date and no 12-hour time.
  const record = plain(await page.locator(ui.hooks.main).innerText());
  const copy = [...copyProblems(record), ...(/\b\d{1,2}:\d{2}\s?(?:AM|PM)\b/i.test(record) ? ['12-hour time'] : [])];
  assert.deepEqual(copy, [], 'Staff car record copy: ' + copy.join('; '));
  await expectNoPersonalData(page, people);
}

// The record at 390 px: no horizontal scroll, captured (references hidden) next to the desktop capture.
async function fitsNarrow(page, name) {
  await captureWidths(page, { name, widths: [{ width: 390, height: 844 }], shoot: shot => maskedScreenshot(page, out.file(shots, shot + '.png')) });
}

async function expectNoPersonalData(page, people) {
  const visible = staffLeaks(plain(await page.locator(ui.hooks.body).innerText()), people);
  assert.deepEqual(visible, [], 'Staff page shows personal car data: ' + visible.join(', '));
  const serialized = serializedLeaks(await page.content(), people);
  assert.deepEqual(serialized, [], 'Staff page data carries personal car data: ' + serialized.join(', '));
}

function scenario(action, tripId) {
  execFileSync('node', ['infra/local/scenario.mjs', action, tripId], { cwd: repoRoot, env: process.env, stdio: 'pipe', timeout: 60_000 });
}

async function waitUntil(fn, seconds, what) {
  const deadline = Date.now() + seconds * 1000;
  do { if (await fn()) return; await new Promise(done => setTimeout(done, 500)); } while (Date.now() < deadline);
  throw new Error(`${what} did not happen within ${seconds}s.`);
}

const before = await snapshotProtected(db);
let state;
let browser;
try {
  browser = await launchChromium();
  {
    const { page, context } = await newStaffPage(browser);
    try { await check('preflight', 'staff app is interactive', () => assertStaffAppInteractive(page, origin)); }
    finally { await context.close(); }
  }
  state = await provision({ db, request, log: () => {} });
  await check('setup', 'qa traveler books a held car and a refund-outage car through the public API', async () => {
    state = await addCarRecords({ db, request, state, log: () => {} });
  });
  const { aliases, records, run } = state;
  const people = { driverName: QA_CAR_DRIVER, contactEmail: qaCarContact(run) };
  const riskPath = '/staff/risk/' + encodeURIComponent(records.carRiskCase);
  const casePath = '/staff/cases/' + encodeURIComponent(records.carCase);
  const hotelPath = '/staff/cases/' + encodeURIComponent(records.hotelCase);

  let analystPage;
  await role('risk_analyst', async () => {
    let page;
    await check('risk_analyst', 'registers a passkey and signs in', async () => { page = analystPage = await signedIn(browser, aliases.risk_analyst, 'risk'); });
    await check('risk_analyst', 'risk queue lists the held car rental', async () => {
      await page.goto(origin + '/staff/risk');
      await page.getByRole('heading', { name: ui.headings.riskReviews, exact: true }).waitFor();
      await page.locator(ui.linkTo(riskPath)).waitFor();
      await maskedScreenshot(page, out.file(shots, 'risk-queue.png'));
    });
    await check('risk_analyst', 'car risk record shows Car rental, Pick-up, Drop-off, Vehicle class and Rental company only', async () => {
      await openRecord(page, riskPath);
      await expectCarFacts(page, { vehicleClass: 'Midsize', supplier: 'Maple Drive' }, people);
      await maskedScreenshot(page, out.file(shots, 'risk-record.png'));
    });
    await check('risk_analyst', 'car risk record fits 390 px with no horizontal scroll', async () => { await fitsNarrow(page, 'risk-record'); });
    await check('risk_analyst', 'releases the car hold', async () => {
      await verifyPasskey(page);
      await button(page, ui.buttons.resolveHold).first().click();
      const form = page.locator(ui.hooks.form).filter({ has: button(page, ui.buttons.resolveHold) });
      await form.locator(ui.hooks.decisionSelect).selectOption('release');
      await form.getByLabel(ui.labels.decisionReason).fill('payment_verified');
      await button(form, ui.buttons.resolveHold).click();
      await page.getByText(ui.messages.riskDecision).waitFor();
    });
  });

  let refundId;
  await role('manager', async () => {
    let page;
    await check('manager', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.manager, 'cases'); });
    await check('manager', 'cases queue lists the car rental case', async () => {
      await page.goto(origin + '/staff/cases');
      await page.getByRole('heading', { name: ui.headings.cases, exact: true }).waitFor();
      await page.locator(ui.linkTo(casePath)).waitFor();
    });
    await check('manager', 'car case shows Booking type Car rental, the car facts, a masked contact and no driver data', async () => {
      await openRecord(page, casePath);
      assert.match(plain(await page.locator(ui.hooks.details).first().innerText()), new RegExp(`${ui.recordFields.contactDetails}\\s*${ui.fieldValues.masked}`));
      await expectCarFacts(page, { vehicleClass: 'Compact', supplier: 'Harbour Car Hire' }, people);
      await maskedScreenshot(page, out.file(shots, 'case-record.png'));
    });
    await check('manager', 'car case record fits 390 px with no horizontal scroll', async () => { await fitsNarrow(page, 'case-record'); });
    await check('manager', 'hotel case shows Booking type Hotel and no car rows', async () => {
      await openRecord(page, hotelPath);
      const details = plain(await page.locator(ui.hooks.details).first().innerText());
      assert.match(details, new RegExp(`${ui.recordFields.bookingType}\\s*${ui.fieldValues.hotel}`), 'Hotel case Booking type row.');
      assert.doesNotMatch(details, new RegExp(ui.fieldValues.carRental), 'A hotel case is not labelled as a car rental.');
      for (const row of [ui.recordFields.pickUp, ui.forbiddenLabels.pickup, ui.recordFields.dropOff, ui.recordFields.vehicleClass, ui.recordFields.rentalCompany]) assert.ok(!new RegExp(`^${row}$`, 'm').test(details), row + ' must not appear on a hotel case.');
    });
    await check('manager', 'car risk record is unavailable to a manager', async () => { await expectDenied(page, riskPath); });
    await check('manager', 'requests a 1.00 refund on the car case', async () => {
      await openRecord(page, casePath);
      await verifyPasskey(page);
      await button(page, ui.buttons.requestRefund).first().click();
      const form = page.locator(ui.hooks.form).filter({ has: button(page, ui.buttons.requestRefund) });
      await form.getByLabel(ui.labels.refundAmount).fill('1.00');
      await form.getByLabel(ui.labels.refundReason).fill('supplier_disruption');
      await button(form, ui.buttons.requestRefund).click();
      await page.getByText(ui.messages.refundRequested).waitFor();
      const { rows: [row] } = await db.query('SELECT id FROM sec_refund_requests WHERE case_id=$1 AND maker=$2 ORDER BY id LIMIT 1',
        [records.carCase, aliases.manager]);
      assert.ok(row, 'Refund request was not recorded.');
      refundId = row.id;
    });
  });

  await role('support', async () => {
    let page;
    await check('support', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.support, 'cases'); });
    await check('support', 'unassigned car case is unavailable to support', async () => { await expectDenied(page, casePath); });
  });

  await role('finance', async () => {
    let page;
    const refundPath = () => '/staff/refunds/' + refundId;
    await check('finance', 'refund processor outage set on the qa car booking only (audited fixture)', async () => {
      assert.ok(refundId, 'No car refund request (manager step failed).');
      scenario('refund-outage', records.carCase);
    });
    await check('finance', 'registers a passkey and signs in', async () => { page = await signedIn(browser, aliases.finance, 'refunds'); });
    await check('finance', 'refunds queue lists the car refund request', async () => {
      await page.goto(origin + '/staff/refunds');
      await page.getByRole('heading', { name: ui.headings.refunds, exact: true }).waitFor();
      await page.locator(ui.linkTo(refundPath())).waitFor();
      await maskedScreenshot(page, out.file(shots, 'refunds-queue.png'));
    });
    await check('finance', 'car refund record shows Booking type Car rental, the car facts and no driver data', async () => {
      await openRecord(page, refundPath(), ui.headings.refundAndSettlement);
      await expectCarFacts(page, { vehicleClass: 'Compact', supplier: 'Harbour Car Hire' }, people);
    });
    await check('finance', 'car refund record fits 390 px with no horizontal scroll', async () => { await fitsNarrow(page, 'refund-record'); });
    await check('finance', 'approves; the processor outage leaves the car refund in Review', async () => {
      await verifyPasskey(page);
      await button(page, ui.buttons.reviewRefund).first().click();
      const form = page.locator(ui.hooks.form).filter({ has: button(page, ui.buttons.reviewRefund) });
      await form.locator(ui.hooks.decisionSelect).selectOption('approve');
      await button(form, ui.buttons.reviewRefund).click();
      await page.getByText(ui.messages.refundDecision).waitFor();
      await waitUntil(async () => (await db.query("SELECT 1 FROM travel_outbox WHERE booking_id=$1 AND kind='refund' AND status='review'",
        [records.carCase])).rowCount === 1, 90, 'The refund reaching review after the outage retries');
      await button(page, ui.buttons.refreshStatus).click();
      await page.waitForFunction(({ details, pattern }) => new RegExp(pattern).test(document.querySelector(details)?.innerText ?? ''),
        { details: ui.hooks.details, pattern: `${ui.recordFields.processingStatus}\\s*${ui.fieldValues.review}` }, { timeout: 15_000 });
      await expectCarFacts(page, { vehicleClass: 'Compact', supplier: 'Harbour Car Hire' }, people);
      await maskedScreenshot(page, out.file(shots, 'refund-outage-review.png'));
    });
    await check('finance', 'car case is unavailable to finance', async () => { await expectDenied(page, casePath); });
    await check('finance', 'restoring refunds redrives and settles the 1.00 car refund', async () => {
      scenario('restore-refunds', records.carCase);
      await waitUntil(async () => (await db.query('SELECT count(*)::int n FROM mock_payment_refunds WHERE booking_id=$1', [records.carCase])).rows[0].n === 1,
        30, 'The redriven refund settling');
      const session = await request('POST', '/v1/session', { body: { audience: 'traveler', alias: aliases.traveler } });
      try {
        const trip = await request('GET', '/v1/trips/' + records.carCase, { token: session.data.token });
        assert.equal(trip.data?.refundedMinor, 100, 'The traveler sees 1.00 refunded.');
      } finally { await request('DELETE', '/v1/session', { token: session.data?.token }).catch(() => {}); }
    });
  });

  await role('risk_analyst', async () => {
    await check('risk_analyst', 'car refund record is unavailable to the risk analyst', async () => {
      assert.ok(analystPage && refundId, 'No analyst session or car refund (an earlier step failed).');
      await expectDenied(analystPage, '/staff/refunds/' + refundId);
      assert.doesNotMatch(plain(await analystPage.locator(ui.hooks.main).innerText()), new RegExp(`${ui.recordFields.rentalCompany}|${ui.recordFields.vehicleClass}`), 'No car facts on a denied page.');
    });
  });
} catch (error) {
  if (!error.recorded) {
    results.push({ role: 'setup', step: 'provision or launch', result: 'fail', reason: firstLine(error) });
    console.log('FAIL setup: ' + firstLine(error));
  }
} finally {
  await browser?.close();
  if (state && !options.keep && !state.tornDown) {
    try { await teardown({ db, run: state.run, log: () => {} }); }
    catch (error) { results.push({ role: 'teardown', step: 'deactivate qa aliases', result: 'fail', reason: firstLine(error) }); }
  }
  try {
    const changes = compareSnapshots(before, await snapshotProtected(db));
    results.push({ role: 'tripwire', step: 'seeded aliases, passkeys, cases and fixtures unchanged',
      result: changes.length ? 'fail' : 'pass', ...(changes.length ? { reason: describeChanges(changes).join('; ') } : {}) });
    console.log((changes.length ? 'FAIL' : 'PASS') + ' tripwire: ' + (changes.length ? describeChanges(changes).join('; ') : `${before.size} protected rows unchanged`));
  } finally {
    await db.end();
  }
  const failed = results.filter(r => r.result === 'fail');
  writeFileSync(out.file(shots, 'summary.json'), JSON.stringify({ suite: 'staff-cars', qaRun: state?.run ?? null, kept: options.keep,
    passed: results.length - failed.length, failed: failed.length, steps: results }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} staff-cars: ${results.length - failed.length}/${results.length} checks passed. Output: ${shots}`);
  process.exitCode = failed.length ? 1 : 0;
}
