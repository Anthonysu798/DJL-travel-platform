// Car rental traveler journey on the RUNNING local stack (web :3000, API :4300), at 1440 and 390 px.
// Spec: docs/integrations/car-rentals-spec.md (contract v1.2). Synthetic data only: a fresh synthetic traveler
// account per run (qa-cars-<hex>@example.invalid, generated password, never printed). Every booking the run makes
// carries the lead driver "QA Synthetic Driver", so it reads as synthetic QA data wherever it is listed.
//
// Per width:
//   - /cars counter prompt; the 1440 run uses reduced motion (items shown at once), the 390 run allows
//     motion (items start hidden and reveal on scroll)
//   - search refused inline, with focus on the field and no request: empty, past pick-up, more than 30
//     days, pick-up outside counter hours and a cross-country one-way (the last two also from a hand-made
//     link, where the server's refusal is shown); 30 days exactly is accepted
//   - search (keyboard only at 1440: Tab, typeahead, the calendar's arrow keys one per frame, Enter and Space; no
//     pointer event reaches the page from search to cancellation), results filters, empty state and sort.
//     Every search and Clear filters must commit its navigation (URL, heading); a hang is a failed check, never
//     retried away. Clear filters must reset every control (class, transmission, company, seats, free
//     cancellation, sort) so the next Apply cannot silently re-send old choices
//   - detail: price card lines add up to the online total; the deposit is a separate counter hold; young
//     driver and one-way fees appear only when they apply
//   - checkout: server quote, lead driver's name required (empty and hidden-character names refused),
//     booking, trip with the car facts and the online payment equal to the quote (no deposit), free-tier
//     cancellation, trips list
//   - trip page clock (a second context with a Playwright clock, after hydration): once the free deadline passes,
//     the free-tier wording switches to "These cancellation terms ended … Refresh status …"
//   - pending and held trips (car-timeout, car-risk-hold) show no cancellation tier line
//   - wave 2f (PM decisions 8-13): past the free deadline (page clock) the detail and checkout also drop the
//     Refundable chip and the generic terms (ended counts as late); the detail's steps sit in a polite live region;
//     a "sleep" case jumps the page clock past the deadline with setSystemTime (no timer fires) and a visibilitychange
//     must show the ended state at once; a result card shown again after the deadline (View car, deadline, back)
//     reads "Free cancellation has ended." with no chip and no generic terms; the quote expiry reads "Quote expires
//     <date · HH:MM> (<place> time)" and no page says UTC; the late checkout summary follows the quote; and, on the
//     API, the default drop-off is pick-up + 72 h (3 days) across the next Toronto DST changes (decision 12)
//   - review additions: the sleep case resumes by each signal decision 10 names (hidden then visible, with no re-check
//     on a focus while hidden; window focus; pageshow); the ended step must sit in the SAME polite live region as the
//     free step; the exact boundary (1 s before the server's deadlineAt still free with Pay, 0.5 s after it ended);
//     and the none-tier car-nonrefundable detail and quoted checkout show no Refundable chip, no "Free cancellation
//     until", no "Get a fresh quote" and the place-labelled quote expiry
//   - detail and checkout left open past the free deadline (Playwright clock, no reload): the dated free step is
//     replaced by "Free cancellation ended at <date · HH:MM> (<place> time). Get a fresh quote to see the current
//     terms." (PM decision 1); a checkout quote taken before the deadline expires at it (expired-quote alert focused,
//     no Pay button, "Check again"). The real-time version, with the server's fresh late quote, is cars-deadline.mjs
//     (manual: it waits for a deadline a few minutes away)
//   - late tier: a rental picked up under 24 hours from now (counter time); before purchase its results, detail page
//     and checkout must not show ANY "Free cancellation until" text (the generic terms sentence is hidden while the
//     tier is late or none, PM decision 2) nor the Refundable chip, and must show "Free cancellation ended" with
//     the USD 15.00 fee (contract v1.2.2 details.cancellation); GET /v1/cars?refundable=true ("Free cancellation
//     only") returns no late or none offer for that window and only free offers for the journey's window (PM
//     decision 3), and the web filter lists no late card; after booking the trip shows the late terms before a quote;
//     Review cancellation shows the late fee, the quote's fee is USD 15.00 and its refund the total less 15.00;
//     confirming changes the trip status to Cancelled
//   - fixtures: car-sold-out (refused, way back keeps the search), car-reprice (new total to accept),
//     car-timeout (Pending supplier confirmation), car-risk-hold (Under review)
//   - refund settlement (PM decision 42, V11-CAR-API.1): after each cancellation (free and late tier, both widths) the
//     trip is refreshed with its own Refresh status control until the refund settles, at most REFUND_SETTLE_MS; then
//     the receipt shows the settled refund and the API trip (GET /v1/trips/{id} through the web gateway) has status
//     cancelled, details.refundStatus settled, refundedMinor equal to the cancellation quote's refund and the
//     paymentStatus the API's refund rule gives (refunded for the free tier's full refund)
//   - checkout conflicts (PM decision 44), real server answers only: a quote on screen bought over HTTP under another
//     key makes Pay a 409 QUOTE_USED; a lost connection (request aborted in the browser) keeps the stored attempt and
//     reopening restores it; that key bought over HTTP with another driver name makes the same-key retry a 409
//     IDEMPOTENCY_CONFLICT. Each 409 shows only the server's message, "Check My Trips" and the header's "Back to
//     results" (no quote, no Pay, no fresh quote), leaves no stored attempt, and reopening the checkout starts fresh.
//     PM decision 51(e) adds the fourth combination: Pay aborted (attempt kept), the restored quote bought over HTTP under
//     another key, and the same-key retry refused 409 QUOTE_USED: terminal state, nothing stored, no second booking
//   - the trips list card of the cancelled car carries the Cancelled status label (PM decision 51e)
//   - no horizontal scroll on any captured page; no personal value in any request URL
//   - cleanup, so shared queues stay bounded: the car-timeout booking is cancelled once the supplier confirms
//     it, and the run's own car-risk-hold bookings are declined through the bookings service's risk decision
//     with an audit row (tests/browser/lib/qa-cleanup.mjs); every other booking of the run ends cancelled
//
//   node tests/browser/cars.mjs            both widths
//   node tests/browser/cars.mjs --width 390
// Screenshots and summary.json go to the run folder (tests/browser/lib/output.mjs), never docs/qa.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { parseArgs } from 'node:util';
import { launchChromium } from './lib/browser.mjs';
import { output } from './lib/output.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { overflowFacts, overflowProblem } from './lib/layout.mjs';
import { addDays, cancellationPromise, cardCancellation, cardTotal, carQuery, copyProblems, endedCardProblems, freeCancellationEnded, genericCarTerms, isSorted, lateWindow, minorFrom, navigationCommitted, personalDataInUrl, quoteExpiry, refundableChip, refundableFilterProblems, refundSettlementProblems, rentalWindow, zonedInstant, zoneDate, zoneShifts } from './lib/cars.mjs';
import { cleanupRunHolds } from './lib/qa-cleanup.mjs';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { paymentStateAfterRefund } from '../../services/api/src/workers/decisions.mjs';
import { POINTER_COUNTER_SCRIPT, pointerCount, pressRepeated, resetPointerCount, tabTo } from './lib/keyboard.mjs';

const { values: options } = parseArgs({ options: { width: { type: 'string' } } });
const origin = webOrigin();
const out = output();
const summaryDir = out.dir('cars');

// Synthetic, single-use values. Inputs and the driver name are masked in every capture.
const email = `qa-cars-${randomBytes(4).toString('hex')}@example.invalid`;
const password = `${randomBytes(6).toString('hex')} harbour lantern`;
const driverName = 'QA Synthetic Driver';
const secrets = [email, password, driverName];
const canada = ['YYZ', 'YVR', 'YYC', 'YUL'];

// Arrow keys in the calendar go back to back, with no gap at all (faster than any OS key auto-repeat, about 30 a
// second). The popover steps from a ref updated on every key press, so no press may be lost; a probe of 5 runs at
// 0 ms moved exactly 35 days down and 3 right each time (see docs/qa/testing-strategy.md).
const KEY_REPEAT_MS = 0;
// Bounded wait for a cancelled car's refund to settle (PM decision 42). The order worker posts the refund
// refundAfterCancelMs (1.4 s) after the supplier cancels; 45 s leaves room for the worker's poll and retries.
const REFUND_SETTLE_MS = 45_000;

const runs = [
  { width: 1440, height: 900, folder: 'desktop_web', keyboard: true, motion: 'reduce', pickup: 'YYZ', pickupCity: 'Toronto',
    dropoff: 'YUL', dropoffCity: 'Mon', driverAge: '21_24', ageKeys: '21', zone: 'America/Toronto', place: 'Toronto',
    heading: 'One-way cars from Toronto to Montréal' },
  { width: 390, height: 844, folder: 'mobile_web', keyboard: false, motion: 'no-preference', pickup: 'YVR', dropoff: '',
    driverAge: '25_69', zone: 'America/Vancouver', place: 'Vancouver', heading: 'Cars at Vancouver International Airport' },
].filter(run => !options.width || String(run.width) === options.width);
assert.ok(runs.length, '--width is 1440 or 390');

const results = [];
let accountReady = false;
// Trip ids this run created, for the cleanup at the end (opaque ids; never printed in full).
const created = { all: [], holds: [] };
const TRIP_REFERENCE = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const tripIdOf = url => /\/trips\/([0-9a-f-]{36})$/.exec(new URL(url).pathname)?.[1];
const firstLine = error => String(error?.message ?? error).split('\n').find(Boolean)?.slice(0, 240) ?? 'error';

// Every offer GET /v1/cars returns for a query string (public catalog, no session), following nextCursor.
async function carItems(query) {
  const items = [];
  let cursor = '';
  for (let page = 0; page < 10; page++) {
    const response = await fetch(`${apiOrigin()}/v1/cars?${query}${cursor ? '&cursor=' + encodeURIComponent(cursor) : ''}`);
    assert.equal(response.status, 200, `GET /v1/cars answered HTTP ${response.status}`);
    const body = await response.json();
    items.push(...(body.items ?? []));
    if (!body.nextCursor) return items;
    cursor = body.nextCursor;
  }
  throw new Error('GET /v1/cars paged more than 10 times.');
}

// One recorded step. A failure keeps a screenshot of the page (inputs masked) and stops that width.
async function check(width, step, fn, failure) {
  const started = Date.now();
  try {
    await fn();
    results.push({ width, step, result: 'pass', ms: Date.now() - started });
    console.log(`PASS ${width}: ${step}`);
  } catch (error) {
    let screenshot;
    if (failure) {
      screenshot = out.file(failure.dir, `failure-${results.length + 1}.png`);
      // Masked like every capture: inputs, the driver name and trip references (wave 2k review: failure shots showed them).
      await failure.page.screenshot({ path: screenshot, fullPage: true, maskColor: '#171715', mask: [failure.page.locator('input:not([type=checkbox])'),
        failure.page.getByText(driverName), failure.page.getByText(TRIP_REFERENCE)] }).catch(() => { screenshot = undefined; });
    }
    results.push({ width, step, result: 'fail', reason: firstLine(error), ms: Date.now() - started, ...(screenshot ? { screenshot } : {}) });
    console.log(`FAIL ${width}: ${step}: ${firstLine(error)}`);
    throw Object.assign(new Error('width stopped'), { recorded: true });
  }
}

async function journey(browser, run) {
  const { width } = run;
  const dir = out.dir(run.folder, 'cars-' + width);
  const window = rentalWindow(new Date(), { zone: run.zone });
  const context = await browser.newContext({ viewport: { width, height: run.height }, reducedMotion: run.motion,
    timezoneId: 'America/Toronto', locale: 'en-US', ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) });
  await context.addInitScript(POINTER_COUNTER_SCRIPT);
  const urls = [];
  context.on('request', request => urls.push(request.url()));
  const page = await context.newPage();
  page.setDefaultTimeout(20_000);
  const button = name => page.getByRole('button', { name, exact: typeof name === 'string' });
  const searchForm = () => page.locator('form').filter({ has: button('Search cars') });
  const keyboardTargets = [];
  const step = (name, fn) => check(width, name, fn, { page, dir });
  // A recorded check whose failure (with its screenshot) does not stop the width, so later coverage still runs.
  const softStep = (name, fn) => step(name, fn).catch(error => { if (!error.recorded) throw error; });
  // Every control focus passes through on the way counts as reached, not only the target.
  const tab = async matcher => { const stops = []; const facts = await tabTo(page, matcher, { stops });
    keyboardTargets.push(...stops.filter(stop => stop.tag !== 'BODY')); return facts; };

  async function capture(name, expected) {
    if (expected) await expected.first().waitFor({ state: 'visible' });
    const problem = overflowProblem(await page.evaluate(overflowFacts));
    assert.equal(problem, null, `Horizontal overflow on ${name} at ${width}px: ${problem}`);
    // Copy rules (PM): amounts with an ISO code, zones as places, human dates. Recorded on its own row per page.
    const copy = copyProblems(await page.locator('main').innerText());
    if (copy.length) defect(`${name} page follows the copy rules (currency code, zone as a place, human date)`, copy.join('; ').slice(0, 240));
    // Trip references (booking ids) are masked like the driver name.
    await page.screenshot({ path: out.file(dir, name + '.png'), animations: 'disabled', maskColor: '#171715',
      mask: [page.locator('input:not([type=checkbox]):not([type=date]):not([type=hidden])'), page.getByText(driverName), page.getByText(TRIP_REFERENCE)] });
  }

  // A refused search: the message under the bar, focus on the named field, no navigation and no search request.
  async function expectRefused(submit, { message, field }) {
    const before = page.url();
    const sent = [];
    // A search navigation fetches /cars?pickup=… (document or RSC); link prefetches are not searches.
    const watch = request => {
      const url = new URL(request.url());
      if (url.pathname !== '/cars' || !url.searchParams.get('pickup') || request.headers()['next-router-prefetch']) return;
      url.searchParams.delete('_rsc');
      const current = new URL(before);
      if (url.searchParams.toString() !== current.searchParams.toString()) sent.push(url.search);
    };
    page.on('request', watch);
    try {
      await submit();
      const alert = searchForm().getByRole('alert').filter({ hasText: message });
      await alert.waitFor();
      await page.waitForTimeout(300);
      const focus = await page.evaluate(() => {
        const element = document.activeElement;
        const described = (element?.getAttribute('aria-describedby') ?? '').split(/\s+/).filter(Boolean);
        return { name: element?.getAttribute('name'), invalid: element?.getAttribute('aria-invalid'),
          describedText: described.map(id => document.getElementById(id)?.textContent ?? '').join(' ') };
      });
      assert.equal(focus.name, field, `Focus must move to ${field} (was ${focus.name}).`);
      assert.equal(focus.invalid, 'true', `${field} must be marked invalid.`);
      assert.ok(focus.describedText.replace(/[’‘]/g, "'").includes(message), `${field} must reference the message "${message}".`);
      assert.equal(page.url(), before, 'A refused search must not navigate.');
      assert.deepEqual(sent, [], 'A refused search must not send a search request.');
    } finally { page.off('request', watch); }
  }

  async function fillSearch({ pickup = run.pickup, dropoff = '', pickupDate, dropoffDate, pickupTime, driverAge }) {
    const form = searchForm();
    await form.getByLabel('Pick-up location').selectOption(pickup);
    await form.getByLabel('Drop-off', { exact: true }).selectOption(dropoff);
    await form.getByLabel('Pick-up date').fill(pickupDate);
    await form.getByLabel('Drop-off date').fill(dropoffDate);
    if (pickupTime) await form.getByLabel('Pick-up time').selectOption(pickupTime);
    if (driverAge) await form.getByLabel('Driver age').selectOption(driverAge);
  }

  // A product defect seen during a step: recorded as its own failed check (so the suite fails and names
  // it) while the journey goes on, so one defect does not hide the coverage after it.
  function defect(name, reason) {
    results.push({ width, step: name, result: 'fail', reason });
    console.log(`FAIL ${width}: ${name}: ${reason}`);
  }

  // A client navigation within /cars must commit. When it does not (the RSC response arrives but the URL
  // and page stay put; a search form stays in "Searching", body[data-searching]), record that as a failed
  // check, then load the expected URL directly so the rest of the journey still runs. Any committed
  // navigation counts here, so a form that submitted the wrong values fails the caller's own assertions
  // instead of being reported as a navigation hang. `before` is the URL read BEFORE the action: a prefetched
  // navigation can commit before click() or press() returns, so reading it afterwards would wait for a second
  // change that never comes and report a false "did not commit" (on 2026-12-07 the URL had already changed when
  // click() returned in 5 of 40 Clear filters clicks at 390 px, and one suite run failed that way).
  async function navigationCommits(what, expectedUrl, before, timeout = 15_000) {
    assert.ok(before, 'navigationCommits needs the URL from before the action.');
    const committed = url => navigationCommitted(before, url);
    try { await page.waitForURL(committed, { timeout }); return true; }
    catch {
      const searching = await page.evaluate(() => 'searching' in document.body.dataset).catch(() => false);
      defect(`car ${what} navigation commits`,
        `navigation from ${new URL(before).pathname} did not commit within ${timeout / 1000}s` + (searching ? ' (form stayed in "Searching")' : ''));
    }
    await page.goto(expectedUrl);
    return false;
  }
  const searchNavigated = (expectedUrl, before) => navigationCommits('search', expectedUrl, before);

  async function waitForStatus(label, attempts = 12) {
    for (let attempt = 0; attempt < attempts; attempt++) {
      if (await page.getByText(label, { exact: true }).first().isVisible().catch(() => false)) return;
      await page.waitForTimeout(1000);
      await page.reload();
    }
    await page.getByText(label, { exact: true }).first().waitFor({ timeout: 2000 });
  }

  // Page text with no-break and narrow spaces (from currency and date formatting) as plain spaces.
  const plain = text => String(text).replace(/[\u00a0\u202f]/g, ' ');
  const mainText = async () => plain(await page.locator('main').innerText());

  // PM decision 42: after a cancellation, refresh the trip with its Refresh status control (keyboard on the keyboard
  // run) until the API trip reports the refund settled, at most REFUND_SETTLE_MS. Then the API trip and the receipt
  // must both show the quote's refund, settled, with the payment status the API's refund rule gives.
  const paymentLabels = { refunded: 'Refunded', captured: 'Payment captured' };
  async function refundSettles(id, { refundMinor, totalMinor, cancelledAt }) {
    const expectedPayment = paymentStateAfterRefund(refundMinor, totalMinor);
    const expected = { refundMinor, expectedPayment, paymentLabel: paymentLabels[expectedPayment] };
    const apiTrip = async () => {
      const response = await page.request.get(`${origin}/backend/v1/trips/${id}`);
      assert.equal(response.status(), 200, `GET /v1/trips/{id} through the web gateway answered HTTP ${response.status()}`);
      return response.json();
    };
    // Refresh status on the trip page: the gateway's GET answers and the control is usable again.
    const refreshTrip = async () => {
      const refresh = button('Refresh status');
      const answered = page.waitForResponse(response => new URL(response.url()).pathname === `/backend/v1/trips/${id}`
        && response.request().method() === 'GET', { timeout: 15_000 });
      if (run.keyboard) { await refresh.focus(); await page.keyboard.press('Enter'); }
      else await refresh.click();
      assert.equal((await answered).status(), 200, 'Refresh status reads the trip.');
      await page.waitForFunction(element => !element.disabled, await refresh.elementHandle(), { timeout: 10_000 });
    };
    // At least one refresh, then one a second until the API trip shows the refund settled or the bound passes.
    let refreshes = 0;
    let trip;
    for (;;) {
      await refreshTrip();
      refreshes += 1;
      trip = await apiTrip();
      if (!refundSettlementProblems(trip, expected).length || Date.now() - cancelledAt >= REFUND_SETTLE_MS) break;
      await page.waitForTimeout(1000);
    }
    const settledMs = Date.now() - cancelledAt;
    const apiProblems = refundSettlementProblems(trip, expected);
    assert.deepEqual(apiProblems, [], `The refund did not settle within ${REFUND_SETTLE_MS / 1000}s of the cancellation: ${apiProblems.join('; ')}`);
    // The refreshed receipt shows it too (one more refresh if the last one raced the worker).
    let receiptProblems = refundSettlementProblems(trip, expected, await mainText());
    if (receiptProblems.length) {
      await refreshTrip();
      refreshes += 1;
      receiptProblems = refundSettlementProblems(trip, expected, await mainText());
    }
    assert.deepEqual(receiptProblems, [], `The receipt does not show the settled refund: ${receiptProblems.join('; ')}`);
    assert.equal(plain(await page.locator('.status[data-status="settled"]').first().innerText()).trim(), 'Refunded', 'The refund badge reads Refunded.');
    return { ms: settledMs, refreshes };
  }
  const cards = () => page.getByRole('article');
  async function cardTotals() {
    await cards().first().waitFor();
    return (await cards().allInnerTexts()).map(cardTotal);
  }
  async function applyFilters(set) {
    for (const [label, value] of Object.entries(set)) await page.getByLabel(label, { exact: true }).selectOption(value);
    await button('Apply').click();
  }
  // Every filter control that does not show its default (any / Recommended / unchecked), as "label=value".
  const filterSelects = ['Vehicle class', 'Transmission', 'Rental company', 'Seats', 'Sort by'];
  async function staleFilters() {
    const stale = [];
    for (const label of filterSelects) {
      const value = await page.getByLabel(label, { exact: true }).inputValue();
      if (value) stale.push(`${label}=${value}`);
    }
    if (await page.getByRole('checkbox', { name: 'Free cancellation only' }).isChecked()) stale.push('Free cancellation only=checked');
    return stale;
  }

  // The API holds a purchase for review once its owner already has `limit` bookings in the last minute (security/core.mjs
  // evaluateRisk, high_velocity; 12 by default). Both widths book on one account, and since PM decision 51e added a
  // booking per width, the 390 run's late-tier purchase landed 12th within a minute and was held (run 20261209T150100Z).
  // Every purchase that must not be held first waits, at most 65 s, until the account's last minute has room. Read-only.
  async function velocityRoom() {
    const anchor = created.all.find(Boolean);
    if (!anchor) return;
    const config = mockConfig();
    const { limit } = security.riskSettings(process.env, config);
    const db = openDatabase(config.databaseUrl);
    try {
      for (const started = Date.now(); ;) {
        const { rows: [{ n }] } = await db.query(`SELECT count(*)::int n FROM travel_bookings WHERE created_at > now() - interval '1 minute'
          AND owner_id=(SELECT owner_id FROM travel_bookings WHERE id::text=$1)`, [anchor]);
        if (n < limit - 1 || Date.now() - started > 65_000) return;
        await new Promise(done => setTimeout(done, 1000));
      }
    } finally { await db.end(); }
  }

  async function checkoutFixture(offerId) {
    await page.goto(`${origin}/checkout?kind=cars&offer=${offerId}&${carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' })}`);
    await button('Check final price').click();
  }

  async function bookFixture(offerId) {
    await velocityRoom();
    await checkoutFixture(offerId);
    await page.getByRole('heading', { name: 'Review final price' }).waitFor();
    await page.getByLabel("Lead driver's name").fill(driverName);
    await page.getByRole('checkbox', { name: /I accept the total/ }).check();
    await button(/^Pay USD/).click();
    await page.waitForURL(/\/trips\/[0-9a-f-]{36}$/);
    const id = tripIdOf(page.url());
    created.all.push(id);
    return id;
  }

  // The trip's status badge changed (not any text that merely mentions a refund).
  const tripStatus = status => page.locator(`.status[data-status="${status}"]`).first();
  // Trips this width booked that should end cancelled; a trip leaves the set once the journey cancels it.
  const openTrips = new Set();
  let timeoutTrip;
  // The trip and quoted refund of each cancellation, for the refund settlement checks (PM decision 42).
  let freeRefund;
  let lateRefund;

  try {
    await step(accountReady ? 'signs in with the synthetic email account' : 'creates a fresh synthetic traveler account', async () => {
      if (!accountReady) {
        await page.goto(origin + '/account?mode=create');
        await page.getByLabel('Email').fill(email);
        await page.getByLabel('Password', { exact: true }).fill(password);
        await button('Create account').click();
        await page.getByRole('heading', { name: 'Your account is ready' }).waitFor();
        accountReady = true;
      } else {
        await page.goto(origin + '/account');
        await page.getByLabel('Email').fill(email);
        await page.getByLabel('Password', { exact: true }).fill(password);
        await button('Sign in with email').click();
        await page.getByRole('button',{name:/^Account menu,/}).first().waitFor();
      }
    });

    await step(`counter prompt honours ${run.motion === 'reduce' ? 'reduced motion' : 'motion allowed'}`, async () => {
      await page.goto(origin + '/cars');
      await page.getByRole('heading', { name: 'Pick up at the airport' }).waitFor();
      const counters = page.getByRole('list', { name: 'Rental counters' }).getByRole('link');
      assert.equal(await counters.count(), 8, 'All 8 rental counters are offered.');
      const items = page.locator('[data-car-reveal]');
      if (run.motion === 'reduce') {
        assert.equal(await page.evaluate(() => matchMedia('(prefers-reduced-motion: reduce)').matches), true);
        await page.waitForTimeout(500);
        const styles = await items.evaluateAll(nodes => nodes.map(node => ({ opacity: getComputedStyle(node).opacity, transform: getComputedStyle(node).transform })));
        assert.ok(styles.every(style => style.opacity === '1' && style.transform === 'none'), 'With reduced motion every counter is shown at once, unmoved.');
      } else {
        assert.equal(await page.evaluate(() => matchMedia('(prefers-reduced-motion: no-preference)').matches), true);
        const last = items.last();
        await page.waitForFunction(element => Number(getComputedStyle(element).opacity) < 1, await last.elementHandle(), { timeout: 5000 });
        await last.scrollIntoViewIfNeeded();
        await page.waitForFunction(element => getComputedStyle(element).opacity === '1', await last.elementHandle(), { timeout: 5000 });
        await page.evaluate(() => scrollTo(0, 0));
      }
      await capture('prompt');
    });

    await step('refuses an empty search inline', async () => {
      await expectRefused(() => button('Search cars').click(), { message: 'Choose a pick-up location', field: 'pickup' });
    });

    await step('refuses a past pick-up inline', async () => {
      const today = zoneDate(new Date(), run.zone);
      await fillSearch({ pickupDate: addDays(today, -2), dropoffDate: addDays(today, 1) });
      await expectRefused(() => button('Search cars').click(), { message: 'Choose a pick-up time in the future.', field: 'pickupDate' });
      await capture('refused-past');
    });

    await step('refuses a rental longer than 30 days inline and accepts exactly 30', async () => {
      await fillSearch({ pickupDate: window.pickupDate, dropoffDate: addDays(window.pickupDate, 31) });
      await expectRefused(() => button('Search cars').click(), { message: 'Choose a rental of 1 to 30 days.', field: 'dropoffDate' });
      await searchForm().getByLabel('Drop-off date').fill(addDays(window.pickupDate, 30));
      const beforeThirty = page.url();
      await button('Search cars').click();
      await searchNavigated(`${origin}/cars?${carQuery({ pickup: run.pickup, ...window, dropoffDate: addDays(window.pickupDate, 30), driverAge: '25_69' })}`, beforeThirty);
      assert.equal(new URL(page.url()).searchParams.get('dropoffDate'), addDays(window.pickupDate, 30), 'A 30-day rental is searched.');
      await page.getByRole('heading', { name: /^\d+ cars?$/ }).waitFor();
    });

    await step('refuses a pick-up outside counter hours (server message, then inline)', async () => {
      await page.goto(`${origin}/cars?${carQuery({ pickup: run.pickup, ...window, pickupTime: '06:30' })}`);
      await page.getByRole('alert').filter({ hasText: 'counters are open 07:00–23:00 local time' }).first().waitFor();
      assert.equal(await cards().count(), 0, 'No results are listed for a refused search.');
      await expectRefused(() => button('Search cars').click(), { message: 'Pick-up counters are open 07:00–23:00 local time.', field: 'pickupTime' });
      await capture('refused-hours');
    });

    await step('refuses a cross-country one-way (only same-country drop-offs offered, server message, then inline)', async () => {
      await page.goto(origin + '/cars');
      await searchForm().getByLabel('Pick-up location').selectOption(run.pickup);
      const offered = await searchForm().getByLabel('Drop-off', { exact: true }).locator('option').evaluateAll(nodes => nodes.map(node => node.value));
      assert.deepEqual(offered, ['', ...canada.filter(code => code !== run.pickup)], 'Only same-country drop-off counters are offered.');
      await page.goto(`${origin}/cars?${carQuery({ pickup: run.pickup, dropoff: 'JFK', ...window })}`);
      await page.getByRole('alert').filter({ hasText: 'Return the car in the same country as pick-up.' }).first().waitFor();
      // PM decision 40: the inline refusal uses the API's wording too (it named the country before).
      await expectRefused(() => button('Search cars').click(), { message: 'Return the car in the same country as pick-up.', field: 'dropoff' });
      await capture('refused-country');
    });

    await step(run.keyboard ? 'searches with the keyboard only (typeahead, calendar arrows, Enter)' : 'searches by touch', async () => {
      await page.goto(origin + '/cars');
      await page.getByRole('heading', { name: 'Pick up at the airport' }).waitFor();
      const beforeSearch = page.url();
      if (run.keyboard) {
        await resetPointerCount(page);
        await tab({ name: 'pickup' });
        await page.keyboard.type(run.pickupCity);
        if (run.dropoff) { await tab({ name: 'dropoff' }); await page.keyboard.type(run.dropoffCity); }
        await tab({ name: 'pickupDate' });
        await page.keyboard.press('Alt+ArrowDown');
        await page.getByRole('dialog', { name: 'Choose dates' }).waitFor();
        await tab({ day: true });
        const lead = Math.round((Date.parse(window.pickupDate) - Date.parse(zoneDate(new Date(), 'America/Toronto'))) / 86_400_000);
        await pressRepeated(page, 'ArrowDown', Math.floor(lead / 7), KEY_REPEAT_MS);
        await pressRepeated(page, 'ArrowRight', lead % 7, KEY_REPEAT_MS);
        await page.keyboard.press('Enter');
        await pressRepeated(page, 'ArrowRight', 3, KEY_REPEAT_MS);
        await page.keyboard.press('Enter');
        await page.getByRole('dialog', { name: 'Choose dates' }).waitFor({ state: 'detached' }).catch(() => {});
        const picked = { pickup: await searchForm().getByLabel('Pick-up date').inputValue(), dropoff: await searchForm().getByLabel('Drop-off date').inputValue() };
        assert.equal(picked.pickup, window.pickupDate, `Calendar sets the pick-up date (expected ${window.pickupDate}, got ${picked.pickup || 'none'}).`);
        assert.equal(picked.dropoff, window.dropoffDate, `Calendar sets the drop-off date (expected ${window.dropoffDate}, got ${picked.dropoff || 'none'}).`);
        await tab({ name: 'driverAge' });
        await page.keyboard.type(run.ageKeys);
        await tab({ text: 'Search cars' });
        await page.keyboard.press('Enter');
      } else {
        await fillSearch({ dropoff: run.dropoff, pickupDate: window.pickupDate, dropoffDate: window.dropoffDate, driverAge: run.driverAge });
        await button('Search cars').click();
      }
      await searchNavigated(`${origin}/cars?${carQuery({ pickup: run.pickup, dropoff: run.dropoff, ...window, driverAge: run.driverAge })}`, beforeSearch);
      const url = new URL(page.url());
      assert.equal(url.pathname, '/cars');
      assert.equal(url.searchParams.get('pickup'), run.pickup);
      assert.equal(url.searchParams.get('pickupDate'), window.pickupDate);
      assert.equal(url.searchParams.get('dropoffDate'), window.dropoffDate);
      assert.equal(url.searchParams.get('driverAge'), run.driverAge);
      assert.equal(url.searchParams.get('dropoff'), run.dropoff || null);
      assert.deepEqual(personalDataInUrl(url.href, secrets), []);
      await page.getByRole('heading', { name: run.heading, exact: true }).waitFor();
      await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
      await capture('results', cards());
    });

    await step('filters, empty state and sort on the results', async () => {
      if (run.keyboard) {
        await tab({ name: 'vehicleClass' }); await page.keyboard.type('SUV');
        await tab({ text: 'Apply' }); await page.keyboard.press('Enter');
        await page.waitForURL(/vehicleClass=suv/);
        await page.getByRole('heading', { name: '1 car', exact: true }).waitFor();
        assert.deepEqual((await cards().allInnerTexts()).map(text => /Toyota RAV4 or similar/.test(text)), [true]);
        await tab({ name: 'vehicleClass' }); await page.keyboard.type('Any');
        await tab({ name: 'sort' }); await page.keyboard.type('Low');
        await tab({ text: 'Apply' }); await page.keyboard.press('Enter');
        await page.waitForURL(/sort=price(&|$)/);
        await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
        assert.ok(isSorted(await cardTotals(), 'asc'), 'Lowest total sorts ascending.');
        await tab({ name: 'sort' }); await page.keyboard.type('High');
        await tab({ label: 'Free cancellation only' }); await page.keyboard.press('Space');
        await tab({ text: 'Apply' }); await page.keyboard.press('Enter');
        await page.waitForURL(/sort=price_desc/);
        await page.waitForURL(/refundable=true/);
        await cards().first().waitFor();
        assert.ok(isSorted(await cardTotals(), 'desc'), 'Highest total sorts descending.');
        assert.ok((await cards().allInnerTexts()).every(text => !/Nonrefundable/.test(text)), 'Free cancellation only hides prepaid rates.');
        await tab({ label: 'Free cancellation only' }); await page.keyboard.press('Space');
        await tab({ name: 'sort' }); await page.keyboard.type('Rec');
        await tab({ text: 'Apply' }); await page.keyboard.press('Enter');
        await page.waitForURL(url => !new URL(url).searchParams.get('sort') && !new URL(url).searchParams.get('refundable'));
      } else {
        await applyFilters({ 'Rental company': 'harbour' });
        await page.waitForURL(/supplier=harbour/);
        await page.getByRole('heading', { name: /^\d+ cars?$/ }).waitFor();
        const harbour = await cards().allInnerTexts();
        assert.ok(harbour.length > 0 && harbour.every(text => text.includes('Harbour Car Hire')), 'Rental company filter keeps only that company.');
        await applyFilters({ 'Rental company': '', Seats: '7' });
        await page.waitForURL(/seats=7/);
        await page.getByRole('heading', { name: '1 car', exact: true }).waitFor();
        assert.match(await cards().first().innerText(), /Chrysler Pacifica or similar/);
        await applyFilters({ Transmission: 'manual' });
        await page.waitForURL(/transmission=manual/);
        const clear = page.getByRole('link', { name: 'Clear filters' });
        await capture('empty-filters', clear);
        const cleared = await clear.getAttribute('href');
        const beforeClear = page.url();
        await clear.click();
        await navigationCommits('Clear filters', new URL(cleared, origin).href, beforeClear);
        assert.ok(!new URL(page.url()).searchParams.get('seats') && !new URL(page.url()).searchParams.get('transmission'), 'Clear filters drops the filters.');
        assert.equal(new URL(page.url()).searchParams.get('pickup'), run.pickup, 'Clearing filters keeps the search.');
        await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
        const stale = await staleFilters();
        if (stale.length) {
          defect('filter controls reset after Clear filters', `results are unfiltered but the form still shows ${stale.join(', ')}; the next Apply re-applies them`);
          await page.reload();
        }
        await applyFilters({ 'Sort by': 'price' });
        await page.waitForURL(/sort=price(&|$)/);
        await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
        assert.ok(isSorted(await cardTotals(), 'asc'), 'Lowest total sorts ascending.');
        await applyFilters({ 'Sort by': 'price_desc' });
        await page.waitForURL(/sort=price_desc/);
        await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
        assert.ok(isSorted(await cardTotals(), 'desc'), 'Highest total sorts descending.');
        await page.getByRole('checkbox', { name: 'Free cancellation only' }).click();
        await applyFilters({ 'Sort by': '' });
        await page.waitForURL(/refundable=true/);
        await cards().first().waitFor();
        assert.ok((await cards().allInnerTexts()).every(text => !/Nonrefundable/.test(text)), 'Free cancellation only hides prepaid rates.');
        await page.getByRole('checkbox', { name: 'Free cancellation only' }).click();
        await button('Apply').click();
        await page.waitForURL(url => !new URL(url).searchParams.get('refundable'));
      }
      await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
    });

    await step('Clear filters commits and resets every filter control', async () => {
      // A filtered search with no results: every control set (class, transmission, company, seats, free
      // cancellation, sort). Clear filters must commit and bring each control back to its default.
      const search = carQuery({ pickup: run.pickup, dropoff: run.dropoff, ...window, driverAge: run.driverAge });
      await page.goto(`${origin}/cars?${search}&vehicleClass=suv&transmission=manual&supplier=harbour&seats=7&refundable=true&sort=price_desc`);
      const clear = page.getByRole('link', { name: 'Clear filters' });
      await clear.waitFor();
      const set = await staleFilters();
      assert.equal(set.length, 6, 'The filtered search shows all six filters set first: ' + set.join(', '));
      const href = new URL(await clear.getAttribute('href'), origin).href;
      const beforeClear = page.url();
      if (run.keyboard) { await tab({ text: 'Clear filters' }); await page.keyboard.press('Enter'); }
      else await clear.click();
      await navigationCommits('Clear filters', href, beforeClear);
      const url = new URL(page.url());
      for (const key of ['vehicleClass', 'transmission', 'supplier', 'seats', 'refundable', 'sort']) assert.ok(!url.searchParams.get(key), `Clear filters drops ${key}.`);
      assert.equal(url.searchParams.get('pickup'), run.pickup, 'Clearing filters keeps the search.');
      assert.equal(url.searchParams.get('pickupDate'), window.pickupDate, 'Clearing filters keeps the dates.');
      await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
      const stale = await staleFilters();
      if (stale.length) {
        defect('every filter control reset after Clear filters', `results are unfiltered but the form still shows ${stale.join(', ')}; the next Apply re-applies them`);
        await page.reload();
      }
    });

    let total;
    await step('detail shows the deposit and counter items apart from the online total', async () => {
      if (run.keyboard) {
        assert.match(await cards().first().innerText(), /Kia Rio or similar/, 'Recommended order lists the refundable economy car first.');
        await tab({ text: 'View car' });
        await page.keyboard.press('Enter');
      } else {
        await cards().filter({ has: page.getByRole('heading', { name: 'Kia Rio or similar', exact: true }) }).getByRole('link', { name: 'View car' }).click();
      }
      await page.waitForURL(/\/cars\/car-refundable\?/);
      assert.deepEqual(personalDataInUrl(page.url(), secrets), []);
      const card = page.getByRole('heading', { name: 'Price details' }).locator('xpath=ancestor::*[self::aside or self::section][1]');
      await card.waitFor();
      const lines = plain(await card.innerText()).split('\n').map(line => line.trim()).filter(Boolean);
      // The amount on the line after an exact label ("Rental total", not "Rental total for your dates").
      const after = label => { const index = lines.indexOf(label); return index < 0 ? null : minorFrom(lines[index + 1], label.startsWith('Deposit') ? 'CAD' : 'USD'); };
      const days = 3;
      const base = minorFrom(lines[lines.findIndex(line => / × 3 days$/.test(line)) + 1]);
      const young = after('Young driver fee');
      const oneWay = after('One-way fee');
      const tax = after('Taxes');
      total = after('Rental total');
      const deposit = after('Deposit held at the counter');
      assert.ok(base > 0 && tax > 0 && total > 0, 'Base, taxes and total are shown: ' + lines.join(' | '));
      if (run.driverAge === '21_24') assert.equal(young, 2500 * days, 'Young driver fee is 25.00 a day for 21–24.');
      else assert.equal(young, null, 'No young driver fee for 25–69.');
      if (run.dropoff) assert.equal(oneWay, 7500, 'One-way fee is 75.00 for a different drop-off.');
      else assert.equal(oneWay, null, 'No one-way fee for a round trip.');
      assert.equal(base + (young ?? 0) + (oneWay ?? 0) + tax, total, 'Price lines add up to the online total: ' + lines.join(' | '));
      assert.equal(deposit, 20000, 'The CAD 200.00 deposit is shown on its own line.');
      assert.match(plain(await card.innerText()), /deposit is held at the counter, never charged online/);
      const main = await mainText();
      assert.match(main, /Not included[\s\S]*Additional drivers[\s\S]*Child seats/, 'Counter extras are listed as not included.');
      assert.match(main, /CAD 200\.00 deposit hold[\s\S]*never charged online/, 'The counter section explains the deposit hold.');
      // The free tier's dated step (contract v1.2.2 details.cancellation): human date, 24-hour counter time, zone as a place.
      assert.match(main, new RegExp(`Free cancellation until\\s*[A-Z][a-z]{2}, [A-Z][a-z]{2} \\d{1,2}, \\d{4} · \\d{2}:\\d{2} \\(${run.place} time\\)`),
        'The detail dates the free-cancellation deadline in counter time.');
      // Allowed side of PM decision 2: with the tier free, the Refundable chip shows (so the late-tier "no chip" checks
      // below can see a chip when there is one).
      assert.ok(refundableChip(main), 'A free-tier car detail shows the Refundable chip.');
      await capture('detail', page.getByRole('heading', { name: 'Kia Rio or similar', level: 1 }));
    });

    await step('checkout quotes on the server and requires the lead driver\'s name', async () => {
      if (run.keyboard) { await tab({ text: 'Continue to checkout' }); await page.keyboard.press('Enter'); }
      else await page.getByRole('link', { name: 'Continue to checkout' }).click();
      await page.waitForURL(/\/checkout\?/);
      const url = new URL(page.url());
      assert.equal(url.searchParams.get('kind'), 'cars');
      assert.equal(url.searchParams.get('offer'), 'car-refundable');
      assert.deepEqual(personalDataInUrl(url.href, secrets), []);
      if (run.keyboard) { await tab({ text: 'Check final price' }); await page.keyboard.press('Enter'); }
      else await button('Check final price').click();
      await page.getByRole('heading', { name: 'Review final price' }).waitFor();
      const main = await mainText();
      assert.equal(minorFrom(/Pay now\s*(USD [\d,.]+)/.exec(main)?.[1]), total, 'The server quote equals the listed total.');
      assert.match(main, /CAD 200\.00 deposit is held on a card at the counter\. It is not part of this payment and is never charged online\./);
      // PM decision 13: the quote expiry is worded like a deadline, human date · 24-hour time with the offer's place.
      if (!quoteExpiry(main, run.place)) {
        defect('checkout words the quote expiry as "Quote expires <date · HH:MM> (<place> time)"',
          `no "Quote expires … (${run.place} time)"; found "${(/Quote (?:expires|valid until)[^\n]*/.exec(main)?.[0] ?? 'nothing').slice(0, 120)}"`);
      }
      const name = page.getByLabel("Lead driver's name");
      if (run.keyboard) {
        await tab({ role: 'checkbox', label: /I accept the total/ });
        await page.keyboard.press('Space');
        await tab({ text: /^Pay USD/ });
        await page.keyboard.press('Enter');
      } else {
        await page.getByRole('checkbox', { name: /I accept the total/ }).check();
        await button(/^Pay USD/).click();
      }
      await page.getByText("Enter the lead driver's name as it appears on their licence.", { exact: true }).waitFor();
      await page.waitForFunction(() => document.activeElement?.getAttribute('aria-invalid') === 'true');
      assert.equal(await name.evaluate(element => element === document.activeElement), true, 'Focus moves to the lead driver field.');
      await capture('driver-required');
      if (run.keyboard) await page.keyboard.type('Avery​Sample');
      else await name.fill('Avery​Sample');
      if (run.keyboard) { await tab({ text: /^Pay USD/ }); await page.keyboard.press('Enter'); }
      else await button(/^Pay USD/).click();
      await page.getByText("Enter the lead driver's name as it appears on their licence (up to 80 characters).", { exact: true }).waitFor();
      assert.equal(new URL(page.url()).pathname, '/checkout', 'A refused name does not book.');
      await velocityRoom();
      if (run.keyboard) {
        assert.equal(await name.evaluate(element => element === document.activeElement), true, 'Focus returns to the lead driver field.');
        await page.keyboard.press('ControlOrMeta+A');
        await page.keyboard.type(driverName);
        await tab({ text: /^Pay USD/ });
        await page.keyboard.press('Enter');
      } else {
        await name.fill(driverName);
        await button(/^Pay USD/).click();
      }
      await page.waitForURL(/\/trips\/[0-9a-f-]{36}$/);
      created.all.push(tripIdOf(page.url()));
      openTrips.add(tripIdOf(page.url()));
    });

    await step('trip shows the car, the lead driver and an online payment without the deposit', async () => {
      await waitForStatus('Confirmed');
      const main = await mainText();
      assert.match(main, /Rental details/);
      assert.match(main, new RegExp(`Lead driver\\s*${driverName}`));
      assert.match(main, /Vehicle\s*Kia Rio or similar \(Economy\)/);
      assert.match(main, /Rental company\s*Maple Drive/);
      assert.match(main, /CAD 200\.00 deposit hold[\s\S]*never charged online/);
      assert.equal(minorFrom(/Online payment\s*(USD [\d,.]+)/.exec(main)?.[1]), total, 'The online payment is the quoted total; the deposit is not charged.');
      // Contract v1.2 Trip.details.cancellation, tier free: the deadline in counter time, then the late fee.
      const tier = plain(await page.locator('.cancel-tier[data-tier="free"]').innerText());
      assert.match(tier, new RegExp(`^Free cancellation until .*\\d{1,2}:\\d{2}.*\\(${run.place} time\\)\\. After that, cancelling before pick-up costs USD 15\\.00\\.$`, 's'), 'Free-tier terms: ' + tier);
      await capture('trip', page.getByRole('heading', { name: 'Rental details' }));
    });

    await softStep('trip free-tier terms switch once the free deadline passes (page clock, after hydration)', async () => {
      // A second context with this traveler's session and a Playwright clock, so the journey's own page keeps the
      // real time. After hydration the receipt holds a timer to the deadline; jumping the clock past it must
      // replace the free-tier promise with the "ended" wording, with no reload.
      const clocked = await browser.newContext({ viewport: { width, height: run.height }, reducedMotion: run.motion,
        timezoneId: 'America/Toronto', locale: 'en-US', storageState: await context.storageState(),
        ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) });
      try {
        const clockPage = await clocked.newPage();
        clockPage.setDefaultTimeout(20_000);
        clocked.on('request', request => urls.push(request.url()));
        await installClock(clockPage, true);
        await clockPage.goto(page.url());
        const free = clockPage.locator('.cancel-tier[data-tier="free"]');
        await free.waitFor();
        await hydrated(clockPage, '.cancel-tier[data-tier="free"]', true);
        const ended = clockPage.locator('.cancel-tier[data-tier="ended"]');
        // To midnight UTC of the pick-up day: past the free deadline (pick-up less 24 h) but before pick-up.
        await advanceTo(clockPage,Date.parse(window.pickupDate + 'T00:00:00Z'));
        const shown = plain(await ended.innerText());
        assert.match(shown, new RegExp(`^These cancellation terms ended .*\\d{2}:\\d{2} \\(${run.place} time\\)\\. Refresh status to see the current terms\\.$`, 's'), 'Ended terms: ' + shown);
        assert.equal(await free.count(), 0, 'The free-tier promise is gone once its deadline passed.');
        assert.doesNotMatch(plain(await clockPage.locator('main').innerText()), /Free cancellation until/, 'No passed free deadline is offered.');
      } finally { await clocked.close(); }
    });

    // Pause the blank document before navigation. Pausing a busy app can
    // leave a previously running clock tick that undoes the first jump.
    // Sleep/resume and browser Back still need an independently running clock.
    async function installClock(clockPage, manual) {
      const initial = Date.now();
      await clockPage.clock.install({ time:initial });
      if (manual) await clockPage.clock.pauseAt(new Date(initial + 5000));
    }

    async function hydrated(clockPage, selector, manual) {
      const hasReact = query => [...document.querySelectorAll(query)]
        .some(element => Object.keys(element).some(key => key.startsWith('__reactFiber')));
      if (!manual) return clockPage.waitForFunction(hasReact, selector);
      const start = Date.now();
      while (!await clockPage.evaluate(hasReact, selector)) {
        assert.ok(Date.now() - start < 20_000, 'The clocked page did not hydrate.');
        await clockPage.clock.runFor(50);
      }
      // Run mount effects and animation frames before crossing a deadline.
      await clockPage.clock.runFor(150);
    }

    async function advanceTo(clockPage, target) {
      const read = () => clockPage.evaluate(() => Date.now());
      const cap = 2 ** 31 - 1;
      const interval = target - await read();
      for (let left = interval; left > 0; left -= cap) {
        await clockPage.clock.fastForward(Math.min(left,cap));
      }
      const delta = await read() - target;
      assert.equal(delta,0,`Browser clock missed the requested instant by ${delta} ms.`);
      // Only the browser clock jumps. The server must still verify this
      // fresh account before we inspect anything under the idle cover.
      if (interval >= 15 * 60_000) {
        const cover = clockPage.locator('#session-return');
        const resume = cover.getByRole('button', { name:'Continue', exact:true });
        await resume.waitFor();
        assert.equal(await clockPage.locator('main').isVisible(), false, 'An idle document must be covered.');
        const verification = clockPage.waitForResponse(response => response.request().method() === 'GET' &&
          new URL(response.url()).pathname === '/backend/v1/session');
        await resume.press('Enter');
        assert.equal((await verification).status(), 200);
        await cover.waitFor({ state:'hidden' });
        assert.equal(await read(), target, 'Verification must not change the tested deadline.');
      }
    }

    async function clockedPage(path, ready, manual = false) {
      const clocked = await browser.newContext({ viewport: { width, height: run.height }, reducedMotion: run.motion,
        timezoneId: 'America/Toronto', locale: 'en-US', storageState: await context.storageState(),
        ...(width < 768 ? { isMobile: true, hasTouch: true } : {}) });
      const clockPage = await clocked.newPage();
      clockPage.setDefaultTimeout(20_000);
      clocked.on('request', request => urls.push(request.url()));
      try {
        await installClock(clockPage, manual);
        await clockPage.goto(origin + path);
        await ready(clockPage);
        await hydrated(clockPage, 'main *', manual);
        return { clocked, clockPage };
      } catch (error) {
        await clocked.close();
        throw error;
      }
    }
    // A checkout page with a quote taken before the deadline (Pay offered).
    async function quoteBeforeDeadline(clockPage) {
      await clockPage.getByRole('button', { name: 'Check final price' }).click();
      await clockPage.getByRole('heading', { name: 'Review final price' }).waitFor();
      await clockPage.getByRole('button', { name: /^Pay USD/ }).waitFor();
    }
    // Midnight UTC of the pick-up day: past the free deadline (pick-up less 24 h) but before pick-up.
    const pastDeadline = () => Date.parse(window.pickupDate + 'T00:00:00Z');
    // What an open page shows once its free deadline has passed (PM decisions 1 and 8): the ended sentence in counter
    // time, no "Free cancellation until" step, and, since ended counts as late, neither the Refundable chip nor the
    // generic terms sentence. On checkout the quote taken before the deadline has expired (alert focused, no Pay).
    async function endedProblems(clockPage, where) {
      const text = plain(await clockPage.locator('main').innerText());
      const problems = [];
      const promise = cancellationPromise(text);
      if (promise) problems.push(`${where} still shows "${promise.replace(/\s+/g, ' ').slice(0, 100)}"`);
      else if (!freeCancellationEnded(text, run.place)) problems.push(`${where}: no "Free cancellation ended at … (${run.place} time). Get a fresh quote to see the current terms."`);
      if (refundableChip(text)) problems.push(`${where} still shows the Refundable chip`);
      if (genericCarTerms(text)) problems.push(`${where} still shows the generic "Free cancellation until 24 hours before pick-up."`);
      if (where === 'checkout') {
        const summary = plain(await clockPage.locator('aside[aria-labelledby="summary-heading"]').innerText());
        if (refundableChip(summary) || genericCarTerms(summary)) problems.push('checkout summary keeps the free look (chip or generic terms)');
        const alert = clockPage.getByRole('alert').filter({ hasText: 'This quote expired. Request a new total.' });
        const focused = await alert.evaluate(element => element === document.activeElement).catch(() => false);
        const pay = await clockPage.getByRole('button', { name: /^Pay USD/ }).count();
        const again = await clockPage.getByRole('button', { name: 'Check again' }).count();
        if (!focused || pay || !again) problems.push(`checkout after the deadline: expired alert ${focused ? 'focused' : 'missing or not focused'}, ${pay} Pay button(s), ${again} "Check again" button(s)`);
      }
      return problems;
    }
    // PM decision 10: the detail's tier steps sit in a polite live region (role=status or aria-live=polite) inside
    // the Cancellation terms section, so the switch to the ended step is announced. `tier` is the step to look for.
    // The free step's region is marked; the ended step must sit in that SAME element (review): a region inserted
    // together with its new content is not announced by screen readers.
    const liveRegionFacts = (clockPage, tier) => clockPage.evaluate(tier => {
      const step = document.querySelector(`main [data-tier="${tier}"]`);
      const live = step?.closest('[aria-live="polite"], [role="status"]');
      const section = live?.closest('section');
      if (live && tier === 'free') live.dataset.qaLiveRegion = 'before';
      return { step: !!step, live: !!live, same: live?.dataset.qaLiveRegion === 'before', terms: section?.querySelector('h2')?.textContent?.trim() ?? null };
    }, tier);
    const liveProblem = (facts, tier) => !facts.step ? `no [data-tier="${tier}"] step` : !facts.live ? `the ${tier} step is not in a polite live region`
      : facts.terms !== 'Cancellation terms' ? `the live region is not in the Cancellation terms section (${facts.terms})`
      : tier === 'ended' && !facts.same ? 'the ended step is in a new live region, not the one that held the free step (not announced)' : null;

    await softStep('detail and checkout drop a passed free deadline (page clock, no reload)', async () => {
      // PM rule (contract v1.2.2): once a free deadline has passed, no "Free cancellation until" step may be shown
      // anywhere before purchase. Decision 8: ended counts as late, so the Refundable chip and the generic terms go
      // too. Decision 10: the detail's steps are in a polite live region, before and after the change.
      const query = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const problems = [];
      const live = [];
      for (const [where, path] of [['detail', `/cars/car-refundable?${query}`], ['checkout', `/checkout?kind=cars&offer=car-refundable&${query}`]]) {
        const { clocked, clockPage } = await clockedPage(path, p => p.locator('main').getByText('Free cancellation until', { exact: false }).first().waitFor(), true);
        try {
          const atLoad = plain(await clockPage.locator('main').innerText());
          assert.ok(cancellationPromise(atLoad), `The ${where} dates the free deadline at load (precondition): none found.`);
          assert.ok(refundableChip(atLoad) && genericCarTerms(atLoad), `The ${where} shows the Refundable chip and the generic terms at load (precondition).`);
          if (where === 'detail') { const facts = liveProblem(await liveRegionFacts(clockPage, 'free'), 'free'); if (facts) live.push('before the deadline: ' + facts); }
          if (where === 'checkout') await quoteBeforeDeadline(clockPage);
          await advanceTo(clockPage,pastDeadline());
          await clockPage.waitForTimeout(1500);
          problems.push(...await endedProblems(clockPage, where));
          if (where === 'detail') { const facts = liveProblem(await liveRegionFacts(clockPage, 'ended'), 'ended'); if (facts) live.push('after the deadline: ' + facts); }
        } finally { await clocked.close(); }
      }
      if (problems.length) defect('car detail and checkout show the ended state, with no Refundable chip and no generic terms, once the free deadline passes (page clock, no reload)', problems.join('; '));
      if (live.length) defect('the car detail\'s cancellation steps are in a polite live region (PM decision 10)', live.join('; '));
    });

    await softStep('sleep and resume: a page resumed past the free deadline shows the ended state at once (visibilitychange, focus, pageshow; no timer)', async () => {
      // PM decision 10. A device that slept moves Date.now() without running pending timers: setSystemTime jumps the
      // page clock past the deadline WITHOUT firing any timer (precondition: the page still shows the free state),
      // then each resume signal the decision names must bring the ended state at once, on its own: the tab shown
      // again (hidden, then visible; a focus event while still hidden must not re-check), window focus, and a
      // pageshow (BFCache restore).
      const query = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const problems = [];
      const setVisibility = (p, state) => p.evaluate(state => {
        Object.defineProperty(document, 'visibilityState', { configurable: true, get: () => state });
        Object.defineProperty(document, 'hidden', { configurable: true, get: () => state === 'hidden' });
        document.dispatchEvent(new Event('visibilitychange'));
      }, state);
      const resume = {
        visibilitychange: p => setVisibility(p, 'visible'),
        focus: p => p.evaluate(() => window.dispatchEvent(new Event('focus'))),
        pageshow: p => p.evaluate(() => window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }))),
      };
      for (const signal of Object.keys(resume)) {
        for (const [where, path] of [['detail', `/cars/car-refundable?${query}`], ['checkout', `/checkout?kind=cars&offer=car-refundable&${query}`]]) {
          const { clocked, clockPage } = await clockedPage(path, p => p.locator('main').getByText('Free cancellation until', { exact: false }).first().waitFor());
          try {
            if (where === 'checkout') await quoteBeforeDeadline(clockPage);
            if (where === 'detail') await liveRegionFacts(clockPage, 'free');
            if (signal === 'visibilitychange') await setVisibility(clockPage, 'hidden');
            await clockPage.clock.setSystemTime(pastDeadline());
            await clockPage.waitForTimeout(1000);
            const hidden = signal === 'visibilitychange';
            const main = clockPage.locator('main');
            if (hidden) assert.equal(await main.isVisible(), false, 'Hidden pages protect the active session.');
            // Check the retained DOM without making it visible to the
            // keyboard or accessibility tree while the page is hidden.
            const asleep = plain(hidden ? await main.locator('[data-tier]').evaluateAll(nodes => {
              const words = [];
              for (const node of nodes) {
                const text = document.createTreeWalker(node, NodeFilter.SHOW_TEXT);
                while (text.nextNode()) words.push(text.currentNode.textContent);
              }
              return words.join(' ');
            }) : await main.innerText());
            assert.ok(cancellationPromise(asleep) && !freeCancellationEnded(asleep), `The ${where} keeps its free state until it is shown again (precondition: no timer ran).`);
            if (where === 'checkout') {
              const pay = clockPage.getByRole('button', { name: /^Pay USD/ });
              assert.equal(await pay.count(), hidden ? 0 : 1, 'Only visible pages expose the quote before resume.');
              assert.equal(await main.locator('button').filter({ hasText:/^Pay USD/ }).count(), 1,
                'The retained checkout has its original quote before resume.');
            }
            if (signal === 'visibilitychange') {
              await resume.focus(clockPage);
              await clockPage.waitForTimeout(300);
              if (await clockPage.locator('main [data-tier="ended"]').count()) problems.push(`${where}: re-checked on focus while the tab was still hidden`);
            }
            await resume[signal](clockPage);
            const shown = await clockPage.locator('main [data-tier="ended"]').first().waitFor({ timeout: 1500 }).then(() => true, () => false);
            if (!shown) { problems.push(`${where}: no ended state within 1.5 s of ${signal}`); continue; }
            await clockPage.waitForTimeout(300);
            problems.push(...(await endedProblems(clockPage, where)).map(problem => `${signal}: ${problem}`));
            if (where === 'detail') { const facts = liveProblem(await liveRegionFacts(clockPage, 'ended'), 'ended'); if (facts) problems.push(`${signal}: detail: ${facts}`); }
          } finally { await clocked.close(); }
        }
      }
      if (problems.length) defect('car detail and checkout re-check the free deadline on visibilitychange, focus and pageshow after sleep (PM decision 10)', problems.join('; '));
    });

    await softStep('free deadline boundary: one second before it the detail and the unquoted checkout still offer free cancellation; at it they show the ended state (page clock)', async () => {
      // Review: the exact boundary. The server's deadlineAt is read from the API; the page clock is moved to one second
      // before it (still free), then 1.5 s on (the timer due AT the deadline fires; ended shown). The checkout is not
      // quoted here: a quote 35 days ahead expires on its own 15 minutes after it is taken, long before the deadline
      // (the quote bounded AT the deadline, Pay up to it, is checked with real timers in cars-deadline.mjs).
      const query = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const response = await fetch(`${apiOrigin()}/v1/offers/car-refundable?${query}`);
      const status = (await response.json()).details?.cancellation;
      const deadline = Date.parse(status?.deadlineAt);
      assert.ok(status?.tier === 'free' && Number.isFinite(deadline), 'Precondition: the offer is free with a deadline.');
      const problems = [];
      for (const [where, path] of [['detail', `/cars/car-refundable?${query}`], ['checkout', `/checkout?kind=cars&offer=car-refundable&${query}`]]) {
        const { clocked, clockPage } = await clockedPage(path, p => p.locator('main').getByText('Free cancellation until', { exact: false }).first().waitFor(), true);
        try {
          await advanceTo(clockPage,deadline-1000);
          const before = plain(await clockPage.locator('main').innerText());
          if (!cancellationPromise(before) || freeCancellationEnded(before)) {
            problems.push(`${where} 1 s before the deadline: ${freeCancellationEnded(before) ? 'already ended' : 'no free step'}`);
          }
          await clockPage.clock.fastForward(1500);
          assert.equal(await clockPage.evaluate(() => Date.now()), deadline+500);
          const shown = await clockPage.locator('main [data-tier="ended"]').first().waitFor({ timeout: 1500 }).then(() => true, () => false);
          if (!shown) problems.push(`${where}: no ended state 0.5 s after the deadline`);
          else problems.push(...await endedProblems(clockPage, where === 'checkout' ? 'unquoted checkout' : where));
        } finally { await clocked.close(); }
      }
      if (problems.length) defect('car detail and unquoted checkout switch to the ended state exactly at the free deadline (page clock)', problems.join('; '));
    });

    await softStep('result card back on the results after the free deadline says it ended, with no chip and no generic terms', async () => {
      // PM decision 8: result cards hold no timer, but any render after the deadline must use the ended wording and
      // never fall back to the generic free promise. Results read before the deadline, then View car, then the
      // deadline passes, then back to the results: the card is shown again from data read before the deadline.
      const query = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const kia = p => p.getByRole('article').filter({ has: p.getByRole('heading', { name: 'Kia Rio or similar', exact: true }) }).first();
      const { clocked, clockPage } = await clockedPage(`/cars?${query}`, p => kia(p).waitFor());
      try {
        const before = cardCancellation(plain(await kia(clockPage).innerText()));
        assert.ok(before.chip && before.generic && !before.ended, 'Precondition: before the deadline the card shows the Refundable chip and the generic terms.');
        await kia(clockPage).getByRole('link', { name: /View car/ }).click();
        await clockPage.waitForURL(/\/cars\/car-refundable\?/);
        await clockPage.getByRole('heading', { name: 'Kia Rio or similar', level: 1 }).waitFor();
        await clockPage.clock.setSystemTime(pastDeadline());
        await clockPage.goBack();
        await clockPage.waitForURL(url => new URL(url).pathname === '/cars');
        await kia(clockPage).waitFor();
        await clockPage.waitForTimeout(800);
        const problems = endedCardProblems(plain(await kia(clockPage).innerText()), { expect: 'stale' });
        if (problems.length) defect('a car result card shown after the free deadline reads "Free cancellation has ended." with no chip and no generic terms (PM decision 8)', `back on the results: ${problems.join(', ')}`);
      } finally { await clocked.close(); }
    });

    await step('cancels in the free tier with no fee', async () => {
      if (run.keyboard) { await tab({ text: 'Review cancellation' }); await page.keyboard.press('Enter'); }
      else await button('Review cancellation').click();
      await page.getByText('Cancellation quote', { exact: true }).waitFor();
      const main = await mainText();
      assert.match(main, /Free cancellation\s*You are more than 24 hours before pick-up, so there is no fee\./);
      assert.equal(minorFrom(/Cancellation fee\s*(USD [\d,.]+)/.exec(main)?.[1]), 0);
      assert.equal(minorFrom(/Refund to original payment method\s*(USD [\d,.]+)/.exec(main)?.[1]), total);
      freeRefund = { id: tripIdOf(page.url()), refundMinor: minorFrom(/Refund to original payment method\s*(USD [\d,.]+)/.exec(main)?.[1]) };
      await capture('cancel-quote', button('Confirm cancellation'));
      if (run.keyboard) { await tab({ text: 'Confirm cancellation' }); await page.keyboard.press('Enter'); }
      else await button('Confirm cancellation').click();
      await tripStatus('cancelled').waitFor();
      freeRefund.cancelledAt = Date.now();
      openTrips.delete(tripIdOf(page.url()));
      await capture('cancelled');
      if (run.keyboard) {
        assert.equal(await pointerCount(page), 0, 'No pointer event reached the page during the keyboard-only journey.');
        const unringed = keyboardTargets.filter(target => !target.visibleFocus).map(target => target.text || target.label || target.name);
        assert.deepEqual(unringed, [], 'Every control reached by Tab shows a visible focus indicator; without one: ' + unringed.join(' | '));
      }
    });

    await step('free-tier refund settles: payment refunded and the refunded amount is the quote\'s refund (refresh, bounded wait)', async () => {
      assert.ok(freeRefund?.id && freeRefund.cancelledAt, 'Precondition: the free-tier cancellation recorded its trip and quote.');
      const { ms, refreshes } = await refundSettles(freeRefund.id, { ...freeRefund, totalMinor: total });
      console.log(`  free-tier refund seen settled ${ms} ms after the cancellation showed (${refreshes} refresh(es))`);
      await capture('refund-settled', page.locator('.status[data-status="settled"]'));
    });

    await step('trips list shows the cancelled car rental, its card labelled Cancelled', async () => {
      await page.goto(origin + '/trips');
      const row = page.getByRole('heading', { name: 'Kia Rio or similar' }).first();
      await row.waitFor();
      // Product and status now precede the vehicle title. Check the
      // exact cancelled card, irrespective of visual order.
      // PM decision 51(e): the card of the trip this width cancelled (found by its View trip link) carries the
      // Cancelled status label, not only the trip page.
      assert.ok(freeRefund?.id, 'Precondition: the free-tier cancellation recorded its trip.');
      const card = page.getByRole('article').filter({ has: page.locator(`a[href="/trips/${freeRefund.id}"]`) });
      assert.equal(await card.count(), 1, 'One trips-list card links to the cancelled trip.');
      const cardText = plain(await card.innerText());
      assert.match(cardText, /Kia Rio or similar/, 'The card names the car.');
      assert.match(cardText, /Car rental/, 'The card names the product.');
      const label = card.locator('.status[data-status="cancelled"]');
      assert.equal(await label.count(), 1, 'The card carries the cancelled status badge.');
      assert.equal(plain(await label.innerText()).trim(), 'Cancelled', 'The card\'s status label reads Cancelled.');
      assert.equal(await card.locator('.status[data-status="confirmed"]').count(), 0, 'The card no longer reads Confirmed.');
      await capture('trips');
    });

    // Checkout conflict helpers (PM decision 44 and 51e), shared by the two conflict steps below.
    const checkoutUrl = `${origin}/checkout?kind=cars&offer=car-refundable&${carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' })}`;
    // The stored checkout attempts (djl.checkout.<alias>.<query>): key and quote only, never printed.
    const storedAttempts = () => page.evaluate(() => Object.keys(sessionStorage).filter(key => key.startsWith('djl.checkout.')).map(key => {
      try { const value = JSON.parse(sessionStorage.getItem(key)); return { attemptKey: value?.key, quoteId: value?.quote?.id, total: value?.quote?.totalMinor }; }
      catch { return {}; }
    }));
    const quoteNow = async () => {
      const quoted = page.waitForResponse(response => new URL(response.url()).pathname === '/backend/v1/quotes' && response.request().method() === 'POST');
      await button('Check final price').click();
      const response = await quoted;
      assert.equal(response.status(), 201, `POST /v1/quotes answered HTTP ${response.status()}`);
      const quote = await response.json();
      await page.getByRole('heading', { name: 'Review final price' }).waitFor();
      return quote;
    };
    const buyOverHttp = async (body, key) => (await velocityRoom(), page.evaluate(async ({ body, key }) => {
      const response = await fetch('/backend/v1/bookings', { method: 'POST', credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'Idempotency-Key': key }, body: JSON.stringify(body) });
      const data = await response.json().catch(() => null);
      return { status: response.status, id: data?.id, code: data?.error?.code };
    }, { body, key }));
    const fillAndPay = async () => {
      await page.getByLabel("Lead driver's name").fill(driverName);
      await page.getByRole('checkbox', { name: /I accept the total/ }).check();
      await button(/^Pay USD/).click();
    };
    const payRefused = async code => {
      const answered = page.waitForResponse(response => new URL(response.url()).pathname === '/backend/v1/bookings' && response.request().method() === 'POST');
      await fillAndPay();
      const response = await answered;
      const body = await response.json().catch(() => null);
      assert.deepEqual([response.status(), body?.error?.code], [409, code], 'The purchase is refused by the server.');
    };
    const terminal = async (code, serverMessage) => {
      const state = page.locator('[data-checkout-state="conflict"]');
      await state.waitFor();
      const problems = [];
      const shown = plain(await state.getByRole('alert').innerText()).trim();
      if (shown !== serverMessage) problems.push(`message "${shown}", expected the server's "${serverMessage}"`);
      if (!await state.getByRole('link', { name: 'Check My Trips', exact: true }).isVisible()) problems.push('no "Check My Trips"');
      if (!await page.getByRole('link', { name: 'Back to results' }).first().isVisible()) problems.push('no "Back to results"');
      if (await button(/^Pay USD/).count()) problems.push('Pay is offered');
      if (await page.getByRole('button', { name: /^(Check final price|Check again)$/ }).count()) problems.push('a fresh quote is offered');
      if (await page.getByRole('heading', { name: 'Review final price' }).count()) problems.push('a priced quote is shown');
      const left = (await storedAttempts()).length;
      if (left) problems.push(`${left} stored attempt(s) left`);
      assert.deepEqual(problems, [], `${code} ends checkout in the terminal state`);
    };
    const reopensFresh = async () => {
      await page.goto(checkoutUrl);
      await button('Check final price').waitFor();
      assert.equal(await page.getByText('This checkout may already have reached us', { exact: false }).count(), 0, 'Reopening restores nothing.');
      assert.equal(await page.locator('[data-checkout-state="conflict"]').count(), 0, 'Reopening is not the terminal state.');
      assert.deepEqual(await storedAttempts(), [], 'No stored attempt after reopening.');
    };
    const bookedOverHttp = result => {
      assert.equal(result.status, 202, `The HTTP purchase answered ${result.status} ${result.code ?? ''}`.trim());
      created.all.push(result.id);
      openTrips.add(result.id);
      return result.id;
    };
    // The bookings made over HTTP are cancelled the same way once confirmed (free tier, full refund).
    const cancelOverHttp = id => page.evaluate(async id => {
      const call = async (method, path, body) => {
        const response = await fetch('/backend/v1/trips/' + id + path, { method, credentials: 'same-origin',
          ...(body ? { headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(body) } : {}) });
        return { status: response.status, data: await response.json().catch(() => null) };
      };
      for (let attempt = 0; attempt < 60; attempt++) {
        if ((await call('GET', '')).data?.status === 'confirmed') break;
        await new Promise(done => setTimeout(done, 500));
      }
      const quote = await call('POST', '/cancellation-quote', {});
      if (quote.status !== 201) return { status: quote.status, code: quote.data?.error?.code };
      const cancelled = await call('POST', '/cancel', { quoteId: quote.data.id });
      return { status: cancelled.status, tripStatus: cancelled.data?.status, code: cancelled.data?.error?.code };
    }, id);

    // PM decision 44 (web 409 parity with mobile), with real server answers; no response is faked. A quote on screen
    // is bought over HTTP (the page's own session, through the web gateway) under another key, so Pay gets 409
    // QUOTE_USED. A lost connection (the request is aborted before it leaves the browser) keeps the stored attempt,
    // which reopening restores; the kept key then buys over HTTP with another driver name, so the same-key retry gets
    // 409 IDEMPOTENCY_CONFLICT. Each 409 must end checkout: the server's message, "Check My Trips", the header's "Back
    // to results", no priced quote, no Pay and no fresh quote, and no stored attempt; reopening the same checkout
    // starts fresh. The two bookings made over HTTP are cancelled at the end of this step (the cleanup in `finally`
    // cancels them if the step fails first).
    await softStep('a 409 ends checkout (decision 44): QUOTE_USED on a first purchase and IDEMPOTENCY_CONFLICT on a same-key retry leave no quote and no Pay, remove the stored attempt, and reopening starts fresh; a lost connection keeps and restores it', async () => {
      // 1. QUOTE_USED on the first purchase.
      await page.goto(checkoutUrl);
      const first = await quoteNow();
      const otherKeyBooking = bookedOverHttp(await buyOverHttp({ quoteId: first.id, acceptedTotalMinor: first.totalMinor, paymentToken: 'tok_mock_success',
        passengerName: driverName }, `qa-d44-${randomBytes(12).toString('hex')}`));
      await payRefused('QUOTE_USED');
      await terminal('QUOTE_USED', 'This quote already belongs to a booking. Check My Trips.');
      await capture('conflict-quote-used', page.locator('[data-checkout-state="conflict"]'));
      await reopensFresh();

      // 2. An uncertain outcome (lost connection) keeps the stored attempt, and reopening restores it.
      const second = await quoteNow();
      await page.route('**/backend/v1/bookings', route => route.abort('internetdisconnected'), { times: 1 });
      await fillAndPay();
      await page.getByText('The service could not be reached', { exact: false }).first().waitFor();
      await page.unroute('**/backend/v1/bookings');
      const kept = await storedAttempts();
      assert.equal(kept.length, 1, 'A lost connection keeps the stored attempt.');
      assert.equal(kept[0].quoteId, second.id, 'The kept attempt is the quote that was being bought.');
      await page.reload();
      await page.getByText('This checkout may already have reached us', { exact: false }).waitFor();
      assert.ok(await button(/^Pay USD/).isVisible(), 'The restored attempt offers the same-key retry.');

      // 3. IDEMPOTENCY_CONFLICT on the same-key retry.
      const sameKeyBooking = bookedOverHttp(await buyOverHttp({ quoteId: kept[0].quoteId, acceptedTotalMinor: kept[0].total, paymentToken: 'tok_mock_success',
        passengerName: 'QA Synthetic Other Driver' }, kept[0].attemptKey));
      await payRefused('IDEMPOTENCY_CONFLICT');
      await terminal('IDEMPOTENCY_CONFLICT', 'This purchase key already belongs to a different request.');
      await capture('conflict-same-key', page.locator('[data-checkout-state="conflict"]'));
      await reopensFresh();
      // Starting fresh: a new quote and Pay again (left unpaid).
      const fresh = await quoteNow();
      assert.notEqual(fresh.id, second.id, 'Reopening quotes again.');
      assert.ok(await button(/^Pay USD/).isVisible(), 'The fresh checkout offers Pay.');
      for (const id of [otherKeyBooking, sameKeyBooking]) {
        const cancelled = await cancelOverHttp(id);
        assert.ok(cancelled.status === 202 && ['cancellation_pending', 'cancelled'].includes(cancelled.tripStatus),
          `Cleanup of a booking made over HTTP answered ${cancelled.status} ${cancelled.tripStatus ?? cancelled.code ?? ''}`.trim());
        openTrips.delete(id);
      }
    });

    // PM decision 51(e): the fourth 409 combination, QUOTE_USED on a same-key retry, with real server answers only. Pay is
    // aborted before it leaves the browser, so the stored attempt (key and quote) is kept and restored on reload; that
    // restored quote is then bought over HTTP under ANOTHER key, so the same-key retry is refused 409 QUOTE_USED (the key
    // has no booking; the quote has one). The retry must end checkout in the terminal state with nothing stored, and the
    // quote must still have exactly one booking (the retry booked nothing). The HTTP booking is cancelled at the end.
    await softStep('a 409 QUOTE_USED on a same-key retry (PM decision 51e): a lost connection keeps the attempt, its quote is bought under another key, and the retry ends checkout with nothing stored and no second booking', async () => {
      await page.goto(checkoutUrl);
      const quote = await quoteNow();
      await page.route('**/backend/v1/bookings', route => route.abort('internetdisconnected'), { times: 1 });
      await fillAndPay();
      await page.getByText('The service could not be reached', { exact: false }).first().waitFor();
      await page.unroute('**/backend/v1/bookings');
      const kept = await storedAttempts();
      assert.equal(kept.length, 1, 'A lost connection keeps the stored attempt.');
      assert.equal(kept[0].quoteId, quote.id, 'The kept attempt is the quote that was being bought.');
      await page.reload();
      await page.getByText('This checkout may already have reached us', { exact: false }).waitFor();
      assert.ok(await button(/^Pay USD/).isVisible(), 'The restored attempt offers the same-key retry.');
      const otherKey = `qa-d51-${randomBytes(12).toString('hex')}`;
      assert.notEqual(otherKey, kept[0].attemptKey, 'The HTTP purchase uses another key.');
      const booked = bookedOverHttp(await buyOverHttp({ quoteId: kept[0].quoteId, acceptedTotalMinor: kept[0].total, paymentToken: 'tok_mock_success',
        passengerName: driverName }, otherKey));
      await payRefused('QUOTE_USED');
      await terminal('QUOTE_USED', 'This quote already belongs to a booking. Check My Trips.');
      await capture('conflict-quote-used-same-key', page.locator('[data-checkout-state="conflict"]'));
      const db = openDatabase(mockConfig().databaseUrl);
      try {
        const { rows: [{ n }] } = await db.query('SELECT count(*)::int n FROM travel_bookings WHERE quote_id::text=$1', [kept[0].quoteId]);
        assert.equal(n, 1, 'The quote has exactly one booking: the refused retry booked nothing.');
      } finally { await db.end(); }
      await reopensFresh();
      const cancelled = await cancelOverHttp(booked);
      assert.ok(cancelled.status === 202 && ['cancellation_pending', 'cancelled'].includes(cancelled.tripStatus),
        `Cleanup of the booking made over HTTP answered ${cancelled.status} ${cancelled.tripStatus ?? cancelled.code ?? ''}`.trim());
      openTrips.delete(booked);
    });

    await softStep('none-tier car (prepaid) shows no Refundable chip and no "Free cancellation until" on the detail and the quoted checkout', async () => {
      // Review, PM decision 2 for tier none (35 days ahead, so the other offers are free): the prepaid rate never looks
      // refundable before purchase, and its quote neither promises free cancellation nor asks for a fresh quote.
      const query = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const tier = (await (await fetch(`${apiOrigin()}/v1/offers/car-nonrefundable?${query}`)).json()).details?.cancellation?.tier;
      assert.equal(tier, 'none', 'Precondition: car-nonrefundable is in the none tier.');
      const problems = [];
      await page.goto(`${origin}/cars/car-nonrefundable?${query}`);
      await page.getByRole('region', { name: 'Cancellation terms' }).waitFor();
      const detail = await mainText();
      if (refundableChip(detail)) problems.push('detail shows the Refundable chip');
      if (/Free cancellation until/.test(detail)) problems.push('detail shows "Free cancellation until"');
      await page.goto(`${origin}/checkout?kind=cars&offer=car-nonrefundable&${query}`);
      await button('Check final price').click();
      await page.getByRole('heading', { name: 'Review final price' }).waitFor();
      await button(/^Pay USD/).waitFor();
      const checkout = await mainText();
      if (refundableChip(checkout)) problems.push('quoted checkout shows the Refundable chip');
      if (/Free cancellation until/.test(checkout)) problems.push('quoted checkout shows "Free cancellation until"');
      if (/Get a fresh quote/.test(checkout)) problems.push('quoted checkout asks for a fresh quote');
      if (!quoteExpiry(checkout, run.place)) problems.push(`no "Quote expires … (${run.place} time)"`);
      problems.push(...copyProblems(checkout));
      if (problems.length) defect('none-tier car looks nonrefundable on the detail and the quoted checkout', problems.join('; '));
    });

    await step('car-sold-out: quote refused with a way back that keeps the search', async () => {
      await checkoutFixture('car-sold-out');
      await page.getByRole('alert').filter({ hasText: 'This vehicle class is no longer available.' }).waitFor();
      await capture('sold-out', page.getByRole('link', { name: 'Choose a different option' }));
      await page.getByRole('link', { name: 'Choose a different option' }).click();
      await page.waitForURL(url => new URL(url).pathname === '/cars');
      assert.equal(new URL(page.url()).searchParams.get('pickup'), run.pickup);
      assert.equal(new URL(page.url()).searchParams.get('pickupDate'), window.pickupDate);
    });

    await step('car-reprice: the changed total must be accepted', async () => {
      await checkoutFixture('car-reprice');
      const notice = page.getByText(/The price changed from USD\s[\d,.]+ to USD\s[\d,.]+\./);
      await notice.waitFor();
      const [, , to] = /from (USD [\d,.]+) to (USD [\d,.]+)\./.exec(plain(await notice.innerText()));
      assert.equal(minorFrom(await button(/^Pay USD/).innerText()), minorFrom(to), 'The Pay button carries the new total.');
      assert.equal(await page.getByRole('checkbox', { name: /I accept the total/ }).isChecked(), false, 'The new total is not pre-accepted.');
      await capture('reprice');
    });

    await step('car-timeout: booking shows Pending supplier confirmation', async () => {
      timeoutTrip = await bookFixture('car-timeout');
      openTrips.add(timeoutTrip);
      await page.getByText('Pending supplier confirmation', { exact: true }).first().waitFor();
      // Read in one pass, so the status and the tier line come from the same render.
      const pending = await page.evaluate(() => ({ text: document.querySelector('main')?.innerText ?? '',
        tiers: document.querySelectorAll('main .cancel-tier').length }));
      assert.match(pending.text, /Pending supplier confirmation/, 'The tier check reads the pending render.');
      const pendingTier = cancellationPromise(pending.text, { anyTier: true });
      if (pending.tiers || pendingTier) defect('a pending car trip hides the cancellation tier line', `${pending.tiers} tier line(s) shown while the booking is pending` + (pendingTier ? `: "${pendingTier.slice(0, 120)}"` : ''));
      await capture('timeout-pending');
    });

    await step('car-risk-hold: booking shows Under review', async () => {
      created.holds.push(await bookFixture('car-risk-hold'));
      await page.getByText('Under review', { exact: true }).first().waitFor();
      const held = await page.evaluate(() => ({ text: document.querySelector('main')?.innerText ?? '',
        tiers: document.querySelectorAll('main .cancel-tier').length }));
      assert.match(held.text, /Under review/, 'The tier check reads the held render.');
      const heldTier = cancellationPromise(held.text, { anyTier: true });
      if (held.tiers || heldTier) defect('a held car trip hides the cancellation tier line', `${held.tiers} tier line(s) shown while the booking is under review` + (heldTier ? `: "${heldTier.slice(0, 120)}"` : ''));
      await capture('risk-hold');
    });

    await step('cancels in the late tier: terms before the quote, USD 15.00 fee, refund is the total less the fee', async () => {
      // Pick-up under 24 hours away in counter time (the next counter slot at least 90 minutes from now).
      const late = lateWindow(new Date(), { zone: run.zone });
      const lateQuery = carQuery({ pickup: run.pickup, ...late, driverAge: '25_69' });
      // PM decision 3 on the API: "Free cancellation only" (refundable=true) keeps only offers whose CURRENT tier is
      // free. Unfiltered, this window lists late (and prepaid none) offers; filtered, none of them may remain, and for
      // the journey's own window (free tier) the filter keeps only free offers.
      const lateAll = await carItems(lateQuery);
      assert.ok(lateAll.some(item => item.details?.cancellation?.tier === 'late'), 'Precondition: the late window lists late-tier offers.');
      const lateFiltered = await carItems(lateQuery + '&refundable=true');
      const lateProblems = refundableFilterProblems(lateFiltered);
      if (lateProblems.length) defect('Free cancellation only (API) returns no late or none car offer', `refundable=true inside 24 hours returned ${lateProblems.join(', ')}`);
      const freeQuery = carQuery({ pickup: run.pickup, ...window, driverAge: '25_69' });
      const freeFiltered = await carItems(freeQuery + '&refundable=true');
      const freeProblems = refundableFilterProblems(freeFiltered);
      if (!freeFiltered.length || freeProblems.length) {
        defect('Free cancellation only (API) keeps the free-tier car offers', `refundable=true 35 days ahead returned ${freeFiltered.length} offer(s)` + (freeProblems.length ? `, not free: ${freeProblems.join(', ')}` : ''));
      }
      // Results inside 24 hours: no card shows the Refundable chip or any "Free cancellation until" text (PM decision
      // 2), and the web's "Free cancellation only" filter lists no late or none card.
      await page.goto(`${origin}/cars?${lateQuery}`);
      await page.getByRole('heading', { name: /^\d+ cars$/ }).waitFor();
      const lateCards = await cards().allInnerTexts();
      assert.ok(lateCards.length > 0, 'Precondition: the late window lists cars.');
      const chipCards = lateCards.filter(refundableChip).map(text => text.split('\n')[0]);
      if (chipCards.length) defect('late-tier car results show no Refundable chip', `chip on: ${chipCards.join(', ').slice(0, 200)}`);
      const promisedCards = lateCards.map(text => cancellationPromise(text, { lateTier: true })).filter(Boolean);
      if (promisedCards.length) defect('late-tier car results show no "Free cancellation until" text', `cards show "${promisedCards[0].slice(0, 160)}"`);
      await capture('late-results', cards());
      await page.goto(`${origin}/cars?${lateQuery}&refundable=true`);
      await page.waitForURL(/refundable=true/);
      // Either a results heading or the empty state's Clear filters link (an empty list is the expected outcome).
      await page.getByRole('heading', { name: /^\d+ cars?$/ }).or(page.getByRole('link', { name: 'Clear filters' })).first().waitFor();
      const filteredLate = await page.locator('main article .cancel-tier[data-tier="late"], main article .cancel-tier[data-tier="none"]').count();
      if (filteredLate) defect('Free cancellation only (web) lists no late or none car inside 24 hours', `${filteredLate} late or none card(s) listed`);
      // Before purchase: the detail's cancellation timeline must not offer free cancellation until a deadline that
      // has already passed, and must show the server's late tier (contract v1.2.2 details.cancellation). A product
      // defect here is recorded on its own and the step goes on.
      await page.goto(`${origin}/cars/car-refundable?${lateQuery}`);
      const detailTerms = page.getByRole('region', { name: 'Cancellation terms' });
      await detailTerms.waitFor();
      // Any "Free cancellation until …" in the page text, however it is split into elements: with the tier late, PM
      // decision 2 hides the generic "Free cancellation until 24 hours before pick-up." terms sentence too.
      const detailMain = await mainText();
      const promise = cancellationPromise(detailMain, { lateTier: true });
      if (promise) {
        defect('car detail makes no free-cancellation promise inside 24 hours',
          `pick-up ${late.pickupDate} ${late.pickupTime} is under 24 h away, but the detail still shows "${promise.slice(0, 160)}"`);
      }
      if (refundableChip(detailMain)) defect('late-tier car detail shows no Refundable chip', `pick-up ${late.pickupDate} ${late.pickupTime}: the detail shows "Refundable"`);
      const detailText = plain(await detailTerms.innerText()).replace(/\s+/g, ' ').trim();
      if (!/Free cancellation ended Cancelling before pick-up costs USD 15\.00/.test(detailText)) {
        defect('car detail shows "Free cancellation ended" and the USD 15.00 fee inside 24 hours',
          `pick-up ${late.pickupDate} ${late.pickupTime}: the cancellation terms read "${detailText.slice(0, 240)}"`);
      }
      await capture('late-detail', detailTerms);
      await page.goto(`${origin}/checkout?kind=cars&offer=car-refundable&${lateQuery}`);
      await button('Check final price').click();
      await page.getByRole('heading', { name: 'Review final price' }).waitFor();
      // The checkout summary and the quote review word the quote's own tier: late, never a free deadline, and (PM
      // decision 2) neither the rental's generic terms ("Free cancellation until 24 hours before pick-up. …") nor the
      // Refundable chip.
      const checkoutMain = await mainText();
      const dated = cancellationPromise(checkoutMain, { lateTier: true });
      if (dated) defect('checkout makes no free-cancellation promise inside 24 hours', `checkout shows "${dated.slice(0, 160)}"`);
      if (refundableChip(checkoutMain)) defect('late-tier checkout shows no Refundable chip', 'the checkout summary or quote review shows "Refundable"');
      const lateLines = (await page.locator('main .cancel-tier[data-tier="late"]').allInnerTexts()).map(line => plain(line).trim());
      if (!lateLines.some(line => line === 'Free cancellation ended. Cancelling before pick-up costs USD 15.00.')) {
        defect('checkout shows the late tier with the USD 15.00 fee inside 24 hours', `late tier lines: ${JSON.stringify(lateLines).slice(0, 240)}`);
      }
      // PM decision 9: the summary follows the quote (late here): the late line, no chip, no generic terms and no
      // request for another fresh quote. Decision 13: the late quote's expiry carries the place label.
      const lateSummary = plain(await page.locator('aside[aria-labelledby="summary-heading"]').innerText()).replace(/\s+/g, ' ');
      const summaryProblems = [
        ...(!/Free cancellation ended\. Cancelling before pick-up costs USD 15\.00\./.test(lateSummary) ? ['no late line'] : []),
        ...(refundableChip(lateSummary) ? ['Refundable chip'] : []),
        ...(genericCarTerms(lateSummary) ? ['generic terms'] : []),
        ...(/Get a fresh quote/.test(lateSummary) ? ['"Get a fresh quote"'] : []),
      ];
      if (summaryProblems.length) defect('late-tier checkout summary follows the quote (PM decision 9)', summaryProblems.join(', '));
      if (!quoteExpiry(checkoutMain, run.place)) defect('late-tier checkout words the quote expiry with the place label (PM decision 13)', `no "Quote expires … (${run.place} time)"`);
      await page.getByLabel("Lead driver's name").fill(driverName);
      await page.getByRole('checkbox', { name: /I accept the total/ }).check();
      await velocityRoom();
      await button(/^Pay USD/).click();
      await page.waitForURL(/\/trips\/[0-9a-f-]{36}$/);
      const lateTrip = tripIdOf(page.url());
      created.all.push(lateTrip);
      openTrips.add(lateTrip);
      await waitForStatus('Confirmed');
      const paid = minorFrom(/Online payment\s*(USD [\d,.]+)/.exec(await mainText())?.[1]);
      assert.ok(paid > 1500, 'The online payment is shown and exceeds the late fee.');
      // Before any quote: contract v1.2 details.cancellation, tier late.
      const terms = page.locator('.cancel-tier[data-tier="late"]');
      await terms.waitFor();
      const before = plain(await terms.innerText());
      assert.match(before, new RegExp(`^Free cancellation ended\\. Cancelling now costs USD 15\\.00 until pick-up, .*\\d{1,2}:\\d{2}.*\\(${run.place} time\\)\\.$`, 's'), 'Late-tier terms: ' + before);
      assert.equal(await page.locator('.cancel-tier[data-tier="free"]').count(), 0, 'No free-cancellation promise inside 24 hours.');
      await capture('late-terms', terms);
      await button('Review cancellation').click();
      const tier = page.locator('.cancel-tier.late');
      await tier.waitFor();
      assert.match(plain(await tier.innerText()), /Late cancellation\s*Pick-up is less than 24 hours away, so a USD 15\.00 fee applies\./);
      const main = await mainText();
      assert.equal(minorFrom(/Cancellation fee\s*(USD [\d,.]+)/.exec(main)?.[1]), 1500, 'The quote withholds the USD 15.00 late fee.');
      assert.equal(minorFrom(/Refund to original payment method\s*(USD [\d,.]+)/.exec(main)?.[1]), paid - 1500, 'The refund is the total less the late fee.');
      lateRefund = { id: lateTrip, refundMinor: paid - 1500, totalMinor: paid };
      await capture('cancel-quote-late', button('Confirm cancellation'));
      await button('Confirm cancellation').click();
      await tripStatus('cancelled').waitFor({ timeout: 30_000 });
      lateRefund.cancelledAt = Date.now();
      openTrips.delete(lateTrip);
      assert.equal(await button('Review cancellation').count(), 0, 'A cancelled trip offers no further cancellation.');
    });

    await step('late-tier refund settles: the refunded amount is the quote\'s refund (total less USD 15.00), payment status by the API\'s refund rule (refresh, bounded wait)', async () => {
      assert.ok(lateRefund?.id && lateRefund.cancelledAt, 'Precondition: the late-tier cancellation recorded its trip and quote.');
      const { ms, refreshes } = await refundSettles(lateRefund.id, lateRefund);
      console.log(`  late-tier refund seen settled ${ms} ms after the cancellation showed (${refreshes} refresh(es))`);
      await capture('refund-settled-late', page.locator('.status[data-status="settled"]'));
    });

    await step('no personal value in any request URL', async () => {
      const leaks = urls.map(url => personalDataInUrl(url, secrets)).filter(found => found.length);
      assert.deepEqual(leaks, [], 'Personal data reached a URL.');
    });
  } catch (error) {
    if (!error.recorded) {
      results.push({ width, step: 'unexpected', result: 'fail', reason: firstLine(error) });
      console.log(`FAIL ${width}: unexpected: ${firstLine(error)}`);
    }
  } finally {
    // Cleanup runs even when a step above failed, so a failed run does not leave an open booking behind: the
    // car-timeout booking once the supplier confirms it (up to 90 s), and any booking a failed step left open.
    for (const id of openTrips) {
      const what = id === timeoutTrip ? 'its car-timeout booking once the supplier confirms it' : 'a booking a failed step left open';
      await step('cleanup: cancels ' + what, async () => {
        await page.goto(`${origin}/trips/${id}`);
        await waitForStatus('Confirmed', id === timeoutTrip ? 90 : 20);
        await button('Review cancellation').click();
        await page.getByText('Cancellation quote', { exact: true }).waitFor();
        await button('Confirm cancellation').click();
        await tripStatus('cancelled').waitFor({ timeout: 30_000 });
      }).catch(() => {});
    }
    await context.close();
  }
}

// The run's held car-risk-hold bookings would otherwise stay in the seeded risk queue forever: decline them
// through the bookings service's risk decision (audited, this run's own traveler only). Since PM decision 52 the
// run's car bookings the API held for velocity (high_velocity, as in failed run 20261209T150100Z) go the same way.
// Without the stack environment mockConfig throws; cleanupRunHolds turns that into a failed row instead of an
// exception here, so summary.json is still written.
async function cleanupHolds() {
  const started = Date.now();
  const outcome = await cleanupRunHolds({ holds: created.holds, anchorId: created.all.find(Boolean), velocity: true, connect: () => {
    const config = mockConfig();
    const db = openDatabase(config.databaseUrl);
    return { db, transaction, service: bookingsService(db, security, config), writeAudit: security.writeAudit, now: config.now() };
  } });
  if (!outcome) return;
  const velocityNote = outcome.velocity ? ` (${outcome.velocity} held for velocity)` : '';
  if (outcome.result === 'pass') {
    results.push({ width: 'cleanup', step: `declines the run's ${outcome.count} held car booking(s)${velocityNote}`, result: 'pass', ms: Date.now() - started });
    console.log(`PASS cleanup: declined ${outcome.count} held car booking(s) of this run${velocityNote}`);
  } else {
    results.push({ width: 'cleanup', step: 'declines the run\'s held car bookings', result: 'fail', reason: outcome.reason, ms: Date.now() - started });
    console.log('FAIL cleanup: ' + outcome.reason);
  }
}

// PM decision 12 on the running API: an offer-detail browse that names no drop-off defaults to pick-up + 72 elapsed
// hours, so it prices exactly 3 days even across a DST change (the drop-off wall time moves an hour). The next
// Toronto spring-forward and fall-back inside the booking horizon are computed from this runtime's tzdata (the same
// Node the API runs), with pick-up two days before each at 10:00. Contrast (the chosen-drop-off rule is unchanged):
// naming the same wall time 3 calendar days later is 71 h (3 days) across spring-forward and 73 h (4 days) across
// fall-back. The dateless default (today + 35 days) is 72 h too. Vancouver is left out: this tzdata has British
// Columbia on permanent UTC-7 from 2026-03-08 (no shift to cross), see docs/qa/testing-strategy.md.
async function defaultDropoffAcrossDst() {
  const zone = 'America/Toronto';
  const offer = async query => {
    const response = await fetch(`${apiOrigin()}/v1/offers/car-refundable?${query}`);
    assert.equal(response.status, 200, `GET /v1/offers/car-refundable answered HTTP ${response.status}`);
    const body = await response.json();
    const d = body.details;
    return { days: d.rentalDays, base: body.baseMinor, unit: body.unitMinor, dropoffLocal: d.dropoffLocal,
      hours: (zonedInstant(d.dropoffLocal, d.dropoffZone) - zonedInstant(d.pickupLocal, d.pickupZone)) / 3_600_000 };
  };
  // Each check is recorded on its own; one failure does not skip the others.
  const soft = (name, fn) => check('api', name, fn).catch(error => { if (!error.recorded) throw error; });
  const now = Date.now();
  const shifts = zoneShifts(now + 3 * 86_400_000, now + 500 * 86_400_000, zone);
  for (const [name, shift, wall, chosen] of [['spring-forward', shifts.find(s => s.to > s.from), '11:00', { hours: 71, days: 3 }],
    ['fall-back', shifts.find(s => s.to < s.from), '09:00', { hours: 73, days: 4 }]]) {
    await soft(`default car drop-off is pick-up + 72 h across the Toronto ${name}${shift ? ' (' + shift.localDate + ')' : ''}: 3 days, drop-off at ${wall}`, async () => {
      assert.ok(shift, `Precondition: a Toronto ${name} within 500 days in this runtime's tzdata.`);
      const pickupDate = addDays(shift.localDate, -2);
      const base = `pickup=YYZ&pickupDate=${pickupDate}&pickupTime=10%3A00&driverAge=25_69`;
      const fallback = await offer(base);
      assert.deepEqual({ hours: fallback.hours, days: fallback.days, dropoffLocal: fallback.dropoffLocal },
        { hours: 72, days: 3, dropoffLocal: `${addDays(pickupDate, 3)}T${wall}:00` }, `Default drop-off from ${pickupDate} 10:00.`);
      assert.equal(fallback.base, 3 * fallback.unit, 'The default prices exactly 3 days.');
      const named = await offer(`${base}&dropoffDate=${addDays(pickupDate, 3)}&dropoffTime=10%3A00`);
      assert.deepEqual({ hours: named.hours, days: named.days }, chosen, 'A chosen drop-off keeps the old rule (per started 24 hours).');
      assert.equal(named.base, chosen.days * named.unit);
    });
  }
  await soft('dateless default car offer is pick-up + 72 h and 3 days', async () => {
    const dateless = await offer('pickup=YYZ');
    assert.deepEqual({ hours: dateless.hours, days: dateless.days }, { hours: 72, days: 3 });
    assert.equal(dateless.base, 3 * dateless.unit);
  });
}

const browser = await launchChromium();
try {
  await defaultDropoffAcrossDst();
  for (const run of runs) await journey(browser, run);
} finally {
  await browser.close();
  await cleanupHolds();
  const failed = results.filter(row => row.result === 'fail');
  writeFileSync(out.file(summaryDir, 'summary.json'), JSON.stringify({ suite: 'cars', widths: runs.map(run => run.width),
    passed: results.length - failed.length, failed: failed.length, steps: results }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} cars: ${results.length - failed.length}/${results.length} checks passed at ${runs.map(run => run.width + ' px').join(' and ')}. Output: ${out.root}`);
  process.exitCode = failed.length ? 1 : 0;
}
