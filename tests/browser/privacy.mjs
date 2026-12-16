import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';
import { output as runOutput } from './lib/output.mjs';
import { travelPlan } from './lib/dates.mjs';

// Use a disposable clone and database. This test writes consent and mock bookings.
assert.ok(process.env.DJL_PRIVACY_ISOLATED === '1', 'Use a disposable synthetic stack.');
const root = fileURLToPath(new URL('../../', import.meta.url));
const local = resolve(root, 'artifacts/local');
// Screenshots go to the run folder (lib/output.mjs); publishing to docs/qa needs DJL_QA_PUBLISH=1.
const output = runOutput().dir('web-privacy');
const webPort = Number(process.env.DJL_LOCAL_WEB_PORT);
const dbPort = Number(process.env.DJL_LOCAL_DB_PORT);
assert.ok(webPort && webPort !== 3000 && dbPort && dbPort !== 55439, 'Use isolated web and DB ports.');
const origin = `http://127.0.0.1:${webPort}`;
const inspectTransfers = process.argv.includes('--inspect-transfers');
const chrome = process.env.DJL_CHROME || ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', '/usr/bin/chromium'].find(existsSync);
assert.ok(chrome, 'Set DJL_CHROME to an installed Chromium executable.');
const marker = randomBytes(12).toString('hex');
// Dates relative to today (lib/dates.mjs), so the server never refuses them as past.
const { stay } = travelPlan();
const privateName = `Synthetic Traveler ${marker}`;
const privateEmail = `${marker}@traveler.example.invalid`;
const unsafe = (value) => String(value ?? '').includes(marker);
const allowedPrivatePage = (path) => /^\/(?:account|checkout|trips\/[^/]+)$/.test(path);
const allowedPrivateResponse = (path) => /^\/backend\/v1\/(?:account|bookings|trips\/[^/]+)$/.test(path);
const dbPassword = readFileSync(resolve(local, 'db-password'), 'utf8').trim();
const psql = (sql) => execFileSync('psql', [
  '-X', '-qAt', '-h', '127.0.0.1', '-p', String(dbPort), '-U', 'djl_local', '-d', 'djl_mock', '-c', sql,
], {env:{...process.env, PGPASSWORD: dbPassword}, encoding:'utf8'});
const ledger = {
  providerFailure: "SELECT count(*) FROM travel_outbox WHERE safe_code='SUPPLIER_UNAVAILABLE' AND status='done'",
  reconciled: "SELECT count(*) FROM travel_outbox WHERE kind='fulfill' AND status='done' AND attempts>=1",
  confirmed: "SELECT count(*) FROM travel_bookings WHERE owner_id='traveler_A' AND status='confirmed'",
  captured: "SELECT count(*) FROM mock_payment_intents WHERE status='captured'",
};
const ledgerCount = (sql) => Number(psql(sql).trim());
const before = Object.fromEntries(Object.entries(ledger).map(([key, sql]) => [key, ledgerCount(sql)]));
const browser = await chromium.launch({ executablePath: chrome, headless: true, ignoreDefaultArgs: ['--disable-back-forward-cache'] });
let stage = 'browser setup';

try {
  const context = await browser.newContext({
    viewport: {width: 390, height: 844}, reducedMotion: 'reduce', timezoneId: 'America/Toronto', locale: 'en-CA', serviceWorkers: 'block',
  });
  const page = await context.newPage();
  const outbound = [];
  const responses = [];
  const browserDiagnostics = [];
  const readTasks = [];
  let unavailableBodies = 0;
  let checkedBodies = 0;
  const missing = new Map();
  const inspected = new Set();
  const transferred = new WeakSet();
  let transferredText = 0, transferredPrivate = 0, unexpectedTransfer = false;
  let unresolvedDynamic = 0;
  // This second pass intentionally disables the browser HTTP cache.
  // Keep the normal pass separate to preserve back/forward cache coverage.
  async function inspectTransfer(request, result) {
    if (!/(?:javascript|html|json|text)/i.test(result.headers()['content-type'] ?? '')) return;
    const { pathname } = new URL(request.url());
    const body = await result.text();
    if (unsafe(body)) {
      if (!(allowedPrivatePage(pathname) || allowedPrivateResponse(pathname))) unexpectedTransfer = true;
      transferredPrivate++;
    }
    if (unsafe(JSON.stringify(result.headers()))) unexpectedTransfer = true;
    transferred.add(request);
    transferredText++;
  }
  if (inspectTransfers) {
    await context.route('**/*', async route => {
      const request = route.request();
      if (new URL(request.url()).origin !== origin) {
        unexpectedTransfer = true;
        return route.abort();
      }
      if (['image','font','media'].includes(request.resourceType())) return route.continue();
      // Never resend a mutation. Read its only response before navigation
      // disposes the original document and its response buffer.
      let result;
      try {
        result = await route.fetch({ maxRedirects: 0, maxRetries: 0 });
        await inspectTransfer(request, result);
        await route.fulfill({response: result});
      } catch {
        if (request.method() !== 'GET' || !request.failure()) unexpectedTransfer = true;
        await route.abort().catch(() => {});
      } finally {
        await result?.dispose();
      }
    });
  }
  let leakVisible = false;
  let observingLogout = false;
  page.on('console', (event) => browserDiagnostics.push(event.text()));
  page.on('pageerror', (event) => browserDiagnostics.push(event.stack || event.message));
  page.on('request', (request) => outbound.push(request));
  page.on('response', (response) => {
    responses.push(response);
    const headers = response.headers();
    if (!/(?:javascript|html|json|text)/i.test(headers['content-type'] ?? '')) return;
    let deadline, timeout = false;
    const bounded = new Promise((done) => {
      deadline = setTimeout(() => { timeout = true; done(null); }, 8000);
    });
    readTasks.push(Promise.race([response.text().catch(() => null), bounded]).then((body) => {
      clearTimeout(deadline);
      if (body === null) unavailableBodies++;
      else {
        inspected.add(response.url());
        checkedBodies++;
      }
      return {body, response, timeout};
    }));
  });
  await page.exposeFunction('observePrivateSurface', (found) => { if (observingLogout && found) leakVisible = true; });
  await page.addInitScript(({ marker }) => {
    function verifySurface() {
      const main = document.querySelector('main');
      if (!main || main.hidden || getComputedStyle(main).visibility === 'hidden') return;
      const values = Array.from(main.querySelectorAll('input'), (field) => field.value).join(' ');
      if ((main.innerText + values).includes(marker)) window.observePrivateSurface(true);
    }
    new MutationObserver(verifySurface).observe(document, {childList: true, subtree: true, characterData: true, attributes: true});
    addEventListener('pageshow', verifySurface);
  }, { marker });

  const heading = (name) => page.getByRole('heading', {name, exact: true});
  const button = (name) => page.getByRole('button', {name, exact: typeof name === 'string'});
  const label = (name) => page.getByLabel(name, {exact: typeof name === 'string'});
  async function accountAction(name) {
    // All three calls start on the account dashboard, whose own menu
    // replaces the global navigation after hydration.
    await page.locator('.ac-top').getByRole('button', {name:/^Account menu,/}).click();
    await page.getByRole('menuitem', {name, exact: true}).click();
  }
  const main = () => page.getByRole('main');
  async function visible(locator) { await locator.waitFor({state:'visible', timeout: 12_000}); }
  async function noOverflow() {
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth + 1), 'Layout overflowed.');
  }
  async function safeCapture(name, masks = []) {
    await noOverflow();
    const maskAll = [...masks, ...await page.locator('input:not([type=checkbox], [type=hidden])').all()];
    await page.screenshot({path: resolve(output, name + '.png'), animations: 'disabled', mask: maskAll, maskColor: '#171715'});
  }
  async function signIn(alias) {
    await page.goto(origin + '/account');
    await label(/^Traveler/).selectOption(alias);
    await button('Sign in').click();
    // The compact account dashboard keeps personal details off the overview.
    await accountAction('Traveler details');
    await visible(heading('Checkout profile'));
  }
  async function details(title) {
    await page.goto(origin + '/hotels');
    const article = page.getByRole('article').filter({has: heading(title)});
    await article.getByRole('link', {name: 'View room'}).click();
    await page.getByRole('link', {name: 'Continue to checkout'}).click();
    await visible(heading('Checkout'));
  }
  async function quote() {
    await button('Check final price').click();
    await visible(heading('Review final price'));
    await page.waitForFunction(() => document.activeElement?.textContent === 'Review final price');
  }
  async function pay() {
    await page.getByRole('checkbox', {name: /I accept the total/}).check();
    await button(/^Pay USD/).click();
  }
  async function withdraw() {
    await label('Save these details for future checkouts').uncheck();
    await button('Save changes').click();
    await visible(page.getByRole('status').filter({hasText:'Saved traveler details cleared.'}));
    await page.waitForFunction(() => document.querySelector('input[name=email]')?.value === '');
  }

  stage = 'keyboard focus, reduced motion and search dates';
  await page.goto(origin);
  assert.ok(await page.evaluate(() => matchMedia('(prefers-reduced-motion: reduce)').matches), 'Reduced motion setting missing.');
  page.setDefaultTimeout(10_000);
  await page.keyboard.press('Tab');
  assert.match(await page.locator(':focus').innerText(), /skip to content/i);
  assert.ok(await page.locator(':focus').evaluate((node) => getComputedStyle(node).outlineStyle === 'solid'), 'Keyboard focus indicator is missing.');
  const hero = page.locator('[data-hero]');
  assert.ok(await hero.evaluate((node) => {
    const photo = node.querySelector(".hero-image");
    const words = [...node.querySelectorAll("[data-hero-word]")];
    return photo && getComputedStyle(photo).transform === "none" && words.length > 0 &&
      words.every((word) => getComputedStyle(word).transform === "none") && getComputedStyle(node).opacity === "1";
  }), "Home hero must render without motion under reduced-motion preferences.");
  stage = 'hotel search control Destination';
  await label('Destination').fill('Belize City');
  stage = 'hotel search control Check-in';
  await label('Check-in').fill(stay.startDate);
  stage = 'hotel search control Check-out';
  await label('Check-out').fill(stay.endDate);
  stage = 'hotel search control Guests';
  // Exact label: the field label now starts with a decorative icon, so a /^Guests/ pattern no longer matches it.
  // Guests is a stepper of adults and children; two adults by default, one more makes three.
  await label('Guests').click();
  await button('More adults').click();
  await button('Done').click();
  stage = 'hotel search submission';
  await button('Search hotels').click();
  stage = 'hotel search results';
  await visible(heading('Stays in Belize City'));
  const searchUrl = page.url();
  const harbour = page.getByRole('article').filter({has:heading('Harbour House')});
  assert.match(await harbour.innerText(), /Pay at property.*12\.00/);
  stage = 'hotel result detail';
  await harbour.getByRole('link', {name:'View room'}).click();
  // The result card has a "Harbour House" heading too, so wait for the detail route itself (its URL and its h1);
  // otherwise history.back() can run before the client navigation commits and leave the results for the home page.
  await page.waitForURL((url) => url.pathname.startsWith('/hotels/') && url.href !== searchUrl, {waitUntil:'commit'});
  await visible(page.getByRole('heading', {level: 1, name: 'Harbour House', exact: true}));
  stage = 'hotel search Back navigation';
  await page.evaluate(() => history.back());
  await page.waitForURL(searchUrl, {waitUntil:'commit'});
  await visible(heading('Stays in Belize City'));
  await page.waitForFunction((endDate) => {
    return document.querySelector('select[name=guests]')?.value === '3' &&
      document.querySelector('input[name=endDate]')?.value === endDate;
  }, stay.endDate, { timeout: 5000 });
  await page.waitForFunction(() => {
    return document.activeElement?.textContent?.trim() === 'View room' &&
      document.activeElement.closest('article')?.querySelector('h3')?.textContent === 'Harbour House';
  }, undefined, {timeout: 5000});

  stage = 'consent and validation';
  await signIn('traveler_A');
  await page.addStyleTag({ content: 'html { font-size: 150% }' });
  await label('Full name').fill(privateName);
  await label('Email').fill(privateEmail);
  await label('Save these details for future checkouts').check();
  await button('Save changes').click();
  await visible(page.getByRole('status').filter({hasText:'Traveler details saved.'}));
  await page.reload();
  assert.ok(await label('Email').inputValue() === privateEmail, 'Consent did not persist.');
  const cookie = (await context.cookies()).find((item) => item.name === 'djl_traveler_session');
  assert.ok(cookie?.httpOnly && cookie.sameSite === 'Strict', 'Traveler session cookie flags were unexpected.');
  assert.ok(!(await page.evaluate(() => document.cookie)).includes('djl_traveler_session'), 'HttpOnly cookie accessible to browser JS.');
  const denied = await context.request.put(origin + '/backend/v1/account', {
    headers: {origin: `http://localhost:${webPort}`}, data: {saved: false},
  });
  assert.equal(denied.status(), 403);
  assert.ok((await denied.headers())['cache-control'].includes('no-store'));
  await page.reload();
  assert.ok(await label('Email').inputValue() === privateEmail, 'Denied request changed consent.');

  await details('Grand Resort & Residences');
  await page.addStyleTag({ content: 'html { font-size: 150% }' });
  await quote();
  assert.ok(await label('Contact email (optional)').inputValue() === privateEmail, 'Saved contact not available to its owner.');
  // PM decision 40: a one-character name is refused on the field, in mobile's wording, before any purchase request.
  const purchases = [];
  const countPurchase = (request) => { if (new URL(request.url()).pathname === '/backend/v1/bookings') purchases.push(request.method()); };
  page.on('request', countPurchase);
  await label('Traveler name (optional)').fill('X');
  await pay();
  await visible(page.getByRole('alert').filter({hasText:'Enter at least 2 characters for the traveler name.'}));
  await page.waitForTimeout(500);
  page.off('request', countPurchase);
  assert.deepEqual(purchases, [], 'A name the client refuses reached the server.');
  // The server's own refusal still reaches the field: a line separator (Unicode Zl) passes the clients' hidden-character
  // rule (Cc and Cf) but not the API's (Cc, Cf, Zl, Zp), so the purchase is sent and answered 400.
  const invalid = page.waitForResponse((res) => res.url().endsWith('/backend/v1/bookings') && res.status() === 400);
  await label('Traveler name (optional)').fill('X\u2028Y');
  await pay();
  await invalid;
  await visible(page.getByRole('alert').filter({hasText:'valid passenger name'}));

  stage = 'decline, reload, and approved retry';
  await label('Traveler name (optional)').fill(privateName);
  await label('Mock payment method').selectOption('tok_mock_decline');
  await page.getByRole('checkbox', {name:/I accept/}).uncheck();
  await pay();
  const declineAlert = page.getByRole('alert').filter({hasText:'Payment was declined'});
  await visible(declineAlert);
  await page.waitForFunction(() => document.activeElement?.getAttribute('role') === 'alert');
  assert.ok(await declineAlert.evaluate((node) => {
    const bounds = node.getBoundingClientRect();
    return bounds.top >= 0 && bounds.bottom <= innerHeight;
  }), 'Payment error is outside the visible checkout viewport.');
  assert.ok(await label('Traveler name (optional)').inputValue() === privateName, 'Decline erased traveler input.');
  assert.equal(await label('Mock payment method').inputValue(), 'tok_mock_success', 'Decline did not clear mock payment selection.');
  await safeCapture('declined-large-text');
  await page.reload();
  await quote();
  await pay();
  await visible(page.getByText('Payment captured', {exact:true}));
  await visible(page.getByText('Confirmed', {exact:true}));
  const successfulTrip = page.url();
  assert.ok(await main().innerText().then(unsafe), 'Authorized receipt did not show its name.');

  stage = 'provider failure and automatic reconciliation';
  await details('Pier Studio');
  await quote();
  await pay();
  await visible(page.getByText('Action needed', {exact:true}));
  await visible(page.getByRole('link', {name:'Search again'}));
  await details('Old Port Lodge');
  await quote();
  await pay();
  await visible(page.getByText('Confirmed', {exact:true}));

  stage = 'controlled client render error';
  // Pretend the browser's formatting engine threw a fixed error while rendering
  // a quote. This does not patch the application or throw with private data.
  await details('Harbour House');
  await page.evaluate(() => {
    const format = Intl.NumberFormat;
    Intl.NumberFormat = new Proxy(format, {construct(target, args) {
      if (location.pathname === '/checkout' && args[1]?.currency === 'CAD') throw new Error('Synthetic quote formatting fault.');
      return Reflect.construct(target, args);
    }});
  });
  const responsePath = origin + '/backend/v1/quotes';
  await page.route(responsePath, async (request) => {
    const upstream = await request.fetch({maxRedirects:0, maxRetries:0});
    if (inspectTransfers) await inspectTransfer(request.request(), upstream);
    await request.fulfill({response:upstream, json:{...(await upstream.json()), currency:'CAD'}});
  });
  await button('Check final price').click();
  await visible(heading('Temporarily unavailable'));
  await safeCapture('recovered-error-boundary');
  await page.unroute(responsePath);
  await button('Try again').click();
  await visible(heading('Checkout'));

  stage = 'withdrawal, Back, logout, and identity isolation';
  await page.goto(origin + '/account');
  await accountAction('Traveler details');
  await withdraw();
  await page.reload();
  assert.ok(await label('Email').inputValue() === '', 'Revoked contact returned after reload.');
  await page.goto(successfulTrip);
  await visible(heading('Grand Resort & Residences'));
  assert.ok(await main().innerText().then(unsafe), 'Historical receipt missing owner data.');
  await page.goto(origin + '/account');
  stage = 'sign-out and protected Back and reload';
  observingLogout = true;
  await accountAction('Sign out');
  await visible(button('Sign in'));
  await page.goBack();
  await visible(heading('Sign in to view your trip'));
  await page.reload();
  await visible(heading('Sign in to view your trip'));
  stage = 'different traveler privacy';
  await signIn('traveler_B');
  assert.ok(await label('Email').inputValue() === '', 'Traveler B received Traveler A account fields.');
  await page.goto(successfulTrip);
  await visible(heading('Trip unavailable'));
  assert.ok(!(await main().innerText().then(unsafe)) && !leakVisible, 'Old private state appeared after sign-out.');
  await safeCapture('foreign-receipt-denied', []);

  stage = 'browser, telemetry, assets and ledger scans';
  assert.ok(browserDiagnostics.every((value) => !unsafe(value)), 'Private value in client logs.');
  assert.ok(browserDiagnostics.some((value) => value.includes('Synthetic quote formatting fault.')), 'Client render fault was not observed in diagnostics.');
  for (const request of outbound) {
    const parsed = new URL(request.url());
    assert.ok(parsed.origin === origin, 'Unexpected browser network destination.');
    assert.ok(!unsafe(request.url()) && !unsafe(JSON.stringify(request.headers())), 'Private value in browser URL or request metadata.');
    if (unsafe(request.postData())) {
      assert.ok(parsed.pathname === '/backend/v1/account' || parsed.pathname === '/backend/v1/bookings', 'Private value in an unexpected request body.');
      assert.ok(['POST', 'PUT'].includes(request.method()), 'Private value used with unexpected HTTP method.');
    }
  }
  for (const response of responses) {
    const path = new URL(response.url()).pathname;
    const privatePath = allowedPrivatePage(path) || allowedPrivateResponse(path);
    const headers = response.headers();
    assert.ok(!unsafe(JSON.stringify(headers)), 'Private value in browser response metadata.');
    if (privatePath) assert.match(headers['cache-control'] || '', /no-store/, 'Private response may be cached.');
  }
  stage = 'browser response body scan';
  let expectedPrivateResponses = 0;
  for (const {body, response, timeout} of await Promise.all(readTasks)) {
    const path = new URL(response.url()).pathname;
    const privatePath = allowedPrivatePage(path) || allowedPrivateResponse(path);
    if (body === null) {
      // Separate navigation cancellations and static repeats from dynamic
      // bodies we could not inspect. Never persist a URL or a client value.
      const status = response.status();
      const request = response.request();
      if (transferred.has(request)) continue;
      const resource = path.startsWith('/_next/static/') ? 'asset' :
        path.startsWith('/backend/') ? 'api' : request.resourceType() === 'document' ? 'document' : 'other';
      const reason = [204,304].includes(status) ? 'no-body' : (status >= 300 && status < 400) ? 'redirect' :
        request.failure() ? 'interrupted' : timeout ? 'timeout' : 'unavailable';
      const key = [resource, request.method(), status, reason, inspected.has(response.url()) ? 'repeat' : 'unique'].join('/');
      missing.set(key, (missing.get(key) ?? 0) + 1);
      if (resource !== 'asset' && reason !== 'interrupted' && reason !== 'no-body' && reason !== 'redirect') unresolvedDynamic++;
      continue;
    }
    assert.ok(!unsafe(body) || privatePath, 'Private value in an unexpected response.');
    if (unsafe(body) && privatePath) expectedPrivateResponses++;
  }
  for (const [kind, count] of missing) console.log('Uninspected response group', kind, count);
  if (inspectTransfers) {
    console.log('Secondary response pass:', transferredText, 'text responses inspected before delivery,', unresolvedDynamic, 'uninspected dynamic bodies.');
    assert.equal(unexpectedTransfer, false, 'Unverified response transfer or unexpected personal content.');
    assert.equal(unresolvedDynamic, 0, 'An accessible dynamic response was missed.');
  }
  assert.ok(Math.max(expectedPrivateResponses, transferredPrivate) >= 2, 'Authorized account and receipt contents were not observed.');
  stage = 'storage and ledger checks';
  assert.ok(await page.evaluate(async () => sessionStorage.length === 0 && localStorage.length === 0 &&
    (await caches.keys()).length === 0 && (await indexedDB.databases()).length === 0), 'Browser persistence unexpectedly held data.');

  assert.equal(ledgerCount(ledger.providerFailure) - before.providerFailure, 1);
  assert.equal(ledgerCount(ledger.reconciled) - before.reconciled, 1);
  assert.equal(ledgerCount(ledger.confirmed) - before.confirmed, 2);
  assert.equal(ledgerCount(ledger.captured) - before.captured, 2);
  assert.ok(!unsafe(psql('SELECT row_to_json(a)::text FROM sec_audit a UNION ALL SELECT row_to_json(e)::text FROM travel_operational_events e')), 'Private value in audit or operational telemetry.');
  const scan = (directory) => {
    let count = 0;
    for (const entry of readdirSync(directory, {withFileTypes: true})) {
      const path = resolve(directory, entry.name);
      if (entry.isDirectory()) count += scan(path);
      if (entry.isFile()) {
        assert.ok(!readFileSync(path).includes(marker), 'Private value in scanned asset or evidence.');
        count++;
      }
    }
    return count;
  };
  for (const name of ['api.log', 'web.log', 'staff.log', 'postgres.log']) {
    assert.ok(!readFileSync(resolve(local, name)).includes(marker), 'Private value in process logs.');
  }
  stage = 'built asset and evidence scans';
  const assets = scan(resolve(root, 'apps/web/.next/static'));
  const evidence = scan(output);
  console.log(`PASS private validation, consent, decline/reload/capture, supplier failure/retry, client render error, CSRF denial, cookie flags, no-store, Back and identity isolation. Scanned ${assets} built assets, ${evidence} sanitized screenshots, ${outbound.length} requests, ${responses.length} response headers and ${checkedBodies} response bodies (${unavailableBodies} unavailable), browser diagnostics, cache/storage, four process logs, audit and operational rows.`);
} catch (error) {
  // Playwright failure diagnostics can include markup and labels. Keep the shared
  // runner terse. Developers can locally inspect a specific failure without logs.
  const safeAssertion = error instanceof assert.AssertionError && !unsafe(error.message) ? ' ' + error.message.split('\n')[0] : '';
  const line = error.stack?.match(/privacy\.mjs:(\d+):\d+/)?.[1] ?? 'unavailable';
  console.error(`Privacy check failed in "${stage}" (${error.name}, line ${line}).${safeAssertion}`);
  process.exitCode = 1;
} finally {
  await browser.close();
}
