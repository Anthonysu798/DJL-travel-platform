// Automated accessibility gate for the RUNNING local stack: axe-core (WCAG 2.0/2.1/2.2 A and AA tags)
// plus structural probes (title, distinct title, one h1, no horizontal scroll) on traveler routes, the
// staff sign-in page and, when qa staff aliases are available, signed-in staff queues and records.
// Interaction probes on the traveler site (the "probes" pass):
//   - CLS < 0.1 while / and /flights load at 1440 and 390 (warm server, fresh page, motion allowed)
//   - every link inside a scroll-reveal [data-reveal] item on / is reached by Tab with motion allowed,
//     and is visible once focused
//   - the CTA band's controls show the lemon focus ring (2px+, 3:1 against the band) after Tab
//   - no horizontal scroll at 320px with WCAG 1.4.12 text-spacing overrides on every traveler route
// Signed-in staff pages include a refund request (/staff/refunds/[id]) and an access request (/staff/access/requests/[id]),
// which this pass creates in the qa run it provisions itself (--staff): the qa manager asks for a 1.00 refund on the qa
// hotel case, and qa admin A invites qa_<run>_invitee and asks for an auditor grant (PM decision 51d).
// Fails on serious or critical findings that are not in tests/browser/a11y-baseline.json.
//
//   node tests/browser/a11y.mjs                 traveler + probes + staff sign-in; signed-in staff if a qa run is active
//   node tests/browser/a11y.mjs --staff         also provision a fresh qa run for signed-in staff pages, then retire it
//   node tests/browser/a11y.mjs --motion both   scan with reduced motion and with motion allowed
//   node tests/browser/a11y.mjs --only traveler|probes|staff
//   node tests/browser/a11y.mjs --staff --contrast  also measure text over complex backgrounds
// Output (report.json, baseline-candidates.json) goes to the run folder from tests/browser/lib/output.mjs.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parseArgs } from 'node:util';
import AxeBuilder from '@axe-core/playwright';
import { launchChromium } from './lib/browser.mjs';
import { createOutput } from './lib/output.mjs';
import { staffOrigin, webOrigin } from './lib/origins.mjs';
import { AXE_TAGS, CLS_LIMIT, axeFindings, baselineCandidates, classify, clsFindings, cumulativeLayoutShift, duplicateTitleFindings,
  focusRingFacts, focusRingFindings, loadBaseline, pageFacts, probeFindings, revealTabFindings, textSpacingFindings } from './a11y-helpers.mjs';
import { TEXT_SPACING_CSS, overflowFacts, overflowProblem } from './lib/layout.mjs';
import { carQuery, rentalWindow } from './lib/cars.mjs';
import { relativeSearches } from './lib/dates.mjs';
import { reviewContrast } from './lib/contrast-review.mjs';

const { values: options } = parseArgs({ options: {
  staff: { type: 'boolean', default: false },
  contrast: { type: 'boolean', default: false },
  motion: { type: 'string', default: 'reduce' },
  only: { type: 'string' },
} });
if (!['reduce', 'both'].includes(options.motion)) throw new Error('--motion is reduce or both');
if (options.only && !['traveler', 'probes', 'staff'].includes(options.only)) throw new Error('--only is traveler, probes or staff');

const viewports = [{ width: 1440, height: 900 }, { width: 390, height: 844 }];
const motions = options.motion === 'both' ? ['reduce', 'no-preference'] : ['reduce'];
const web = webOrigin();
const staff = staffOrigin();
// Hotel and flight searches sit 35 days after today (a 2-night stay, a one-way flight), like the car window,
// so the routes never fall into the past or out of the booking horizon.
const { hotelQuery, flightQuery } = relativeSearches();
// Car searches use a window 35 days ahead of today in Toronto, so the routes never leave the booking horizon.
const carSearch = carQuery({ pickup: 'YYZ', ...rentalWindow(), driverAge: '25_69' });
const travelerRoutes = [
  { id: 'home', path: '/' },
  { id: 'hotels', path: '/hotels' },
  { id: 'hotel-results', path: '/hotels?destination=Belize%20City&' + hotelQuery },
  { id: 'hotel-detail', path: '/hotels/hotel-refund?' + hotelQuery },
  { id: 'flights', path: '/flights' },
  { id: 'flight-results', path: '/flights?' + flightQuery },
  { id: 'flight-detail', path: '/flights/flight-direct?' + flightQuery },
  // One route template, /checkout, serves every kind; like staff templates it may keep one title.
  { id: 'checkout-gate', path: '/checkout?offer=hotel-refund&kind=hotels&' + hotelQuery, titleKey: '/checkout' },
  { id: 'cars', path: '/cars' },
  { id: 'car-results', path: '/cars?' + carSearch },
  { id: 'car-detail', path: '/cars/car-refundable?' + carSearch },
  { id: 'checkout-gate-car', path: '/checkout?offer=car-refundable&kind=cars&' + carSearch, titleKey: '/checkout' },
  { id: 'trips-gate', path: '/trips' },
  { id: 'account', path: '/account' },
  { id: 'account-create', path: '/account?mode=create' },
  { id: 'support', path: '/support' },
  { id: 'terms', path: '/terms', optional: true },
  { id: 'privacy', path: '/privacy', optional: true },
];

const lemon = JSON.parse(readFileSync(new URL('../../packages/design-tokens/traveler-colors.json', import.meta.url), 'utf8')).tint;
const baselinePath = fileURLToPath(new URL('./a11y-baseline.json', import.meta.url));
const baseline = loadBaseline(baselinePath);
const out = createOutput();
const folder = out.dir('a11y');
const findings = [];
const scanned = [];
const skipped = [];
const reviews = [];
const colors = [];
const checks = []; // one row per interaction probe measurement, pass or fail
const errors = []; // pages or passes that could not be scanned; they fail the run
const firstLine = error => String(error?.message ?? error).split('\n')[0].slice(0, 240);

async function settle(page) {
  await page.locator('h1, main').first().waitFor({ timeout: 45_000 }).catch(() => {});
  await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => {});
  await page.evaluate(() => document.fonts?.ready).catch(() => {});
}

async function scan(page, route, url, settings) {
  try { await scanPage(page, route, url, settings); }
  catch (error) { errors.push({ route: route.id, viewport: settings.viewport.width, reason: firstLine(error) }); }
}

async function scanPage(page, route, url, { viewport, motion }) {
  const response = await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 90_000 });
  if (route.optional && response?.status() === 404) {
    skipped.push({ route: route.id, viewport: viewport.width, reason: 'route not present (404)' });
    return;
  }
  await settle(page);
  const context = { route: route.id, viewport: viewport.width, motion };
  const result = await new AxeBuilder({ page }).withTags([...AXE_TAGS]).exclude('nextjs-portal').analyze();
  const facts = await page.evaluate(pageFacts);
  findings.push(...axeFindings(result.violations, context), ...probeFindings(facts, context));
  // axe "incomplete" results need a human look (for example contrast over images); report, never fail.
  reviews.push(...axeFindings(result.incomplete, context));
  if (options.contrast && result.incomplete.some(item => item.id === 'color-contrast')) {
    colors.push({ ...context, measurements:await reviewContrast(page, result.incomplete) });
  }
  scanned.push({ ...context, title: facts.title, status: response?.status() ?? null, surface: route.surface ?? 'traveler',
    ...(route.titleKey ? { titleKey: route.titleKey } : {}) });
}

async function travelerPass(browser) {
  for (const motion of motions) {
    for (const viewport of viewports) {
      const context = await browser.newContext({ viewport, reducedMotion: motion, locale: 'en-US', timezoneId: 'America/Toronto' });
      const page = await context.newPage();
      page.setDefaultTimeout(45_000);
      for (const route of travelerRoutes) await scan(page, route, web + route.path, { viewport, motion });
      await context.close();
    }
  }
}

async function staffSignInPass(browser) {
  for (const viewport of viewports) {
    const context = await browser.newContext({ viewport, reducedMotion: 'reduce', locale: 'en-US' });
    const page = await context.newPage();
    await scan(page, { id: 'staff-sign-in', surface: 'staff', titleKey: '/staff' }, staff + '/staff', { viewport, motion: 'reduce' });
    await context.close();
  }
}

// Signed-in staff pages use qa_<run>_* aliases only (see infra/local/qa-staff.mjs). The database and
// passkey modules are loaded lazily so traveler-only runs need no stack environment.
async function staffSignedInPass(browser) {
  let qa;
  try {
    qa = { staffSession: await import('./lib/staff-session.mjs'), qaStaff: await import('../../infra/local/qa-staff.mjs'),
      config: await import('../../services/api/src/config.mjs'), db: await import('../../services/api/src/db.mjs'),
      passkeys: await import('../../services/api/src/security/passkeys.mjs'), tripwire: await import('./lib/tripwire.mjs'),
      ui: await import('./lib/staff-selectors.mjs'), aliases: await import('./lib/qa-aliases.mjs') };
  } catch (error) {
    skipped.push({ route: 'staff-signed-in', reason: 'stack modules unavailable: ' + error.message.split('\n')[0] });
    return;
  }
  let config;
  try { config = qa.config.mockConfig(); }
  catch { skipped.push({ route: 'staff-signed-in', reason: 'run with the stack environment (infra/local/test-all.py --browser)' }); return; }
  const db = qa.db.openDatabase(config.databaseUrl);
  const before = await qa.tripwire.snapshotProtected(db);
  let state = qa.qaStaff.readState();
  let provisioned = false;
  try {
    if (!options.staff && (!state || state.tornDown)) {
      skipped.push({ route: 'staff-signed-in', reason: 'no active qa staff run; pass --staff or run python3 infra/local/qa-staff.py provision' });
      return;
    }
    // Check the staff app before provisioning, so a broken dev server never leaves qa rows behind.
    const probe = await qa.staffSession.newStaffPage(browser, { timeout: 45_000 });
    try { await qa.staffSession.assertStaffAppInteractive(probe.page, staff); }
    finally { await probe.context.close(); }
    if (options.staff) { state = await qa.qaStaff.provision({ db, log: () => {} }); provisioned = true; }
    if (!state || state.tornDown) {
      skipped.push({ route: 'staff-signed-in', reason: 'no active qa staff run; pass --staff or run python3 infra/local/qa-staff.py provision' });
      return;
    }
    const { aliases, records } = state;
    const ui = qa.ui;
    // The purchase audit event of the run's own booking gives the auditor a record to open.
    const { rows: [event] } = await db.query(
      "SELECT id::text id FROM sec_audit WHERE org=$1 AND team=$2 AND action='booking_purchase' ORDER BY id LIMIT 1", [state.org, state.team]);
    // A refund request and an access request to open (PM decision 51d). The qa run has neither, so they are made here,
    // through the console, and only in a run this pass provisioned: another run's records are never changed.
    const made = {};
    const form = (page, name) => page.locator(ui.hooks.form).filter({ has: page.getByRole('button', { name, exact: true }) });
    const choose = async (page, name) => {
      await page.getByRole('button', { name, exact: true }).first().click();
      await form(page, name).waitFor();
      return form(page, name);
    };
    // The qa manager asks for a 1.00 refund on the qa hotel case; finance opens it.
    async function requestRefund(page) {
      await page.goto(staff + '/staff/cases/' + records.hotelCase);
      await page.getByRole('heading', { name: ui.headings.recordDetails }).first().waitFor();
      await qa.staffSession.verifyPasskey(page);
      const refund = await choose(page, ui.buttons.requestRefund);
      await refund.getByLabel(ui.labels.refundAmount).fill('1.00');
      await refund.getByLabel(ui.labels.refundReason).fill('service_adjustment');
      await refund.getByRole('button', { name: ui.buttons.requestRefund, exact: true }).click();
      await page.getByText(ui.messages.refundRequested).waitFor();
      const { rows: [request] } = await db.query('SELECT id::text id FROM sec_refund_requests WHERE case_id=$1 AND maker=$2 ORDER BY id LIMIT 1',
        [records.hotelCase, aliases.manager]);
      if (!request) throw new Error('The qa refund request was not recorded.');
      made.refundRequest = request.id;
    }
    // Qa admin A invites qa_<run>_invitee and asks for an auditor grant; both admins open the access request.
    async function requestGrant(page) {
      const invitee = aliases.support.replace(/_support$/, '_invitee');
      if (!qa.aliases.isQaAlias(invitee, state.run)) throw new Error('Refusing a non-qa invitee alias.');
      await page.goto(staff + '/staff/access');
      await page.getByRole('heading', { name: ui.headings.inviteStaff }).waitFor();
      const invite = form(page, ui.buttons.verifyAndInvite);
      await invite.getByLabel(ui.labels.staffAlias).fill(invitee);
      await invite.getByRole('button', { name: ui.buttons.verifyAndInvite, exact: true }).click();
      await page.getByText(ui.messages.staffInvited).waitFor();
      await page.goto(staff + '/staff/access/' + invitee);
      await page.getByRole('heading', { name: ui.headings.recordDetails }).first().waitFor();
      await qa.staffSession.verifyPasskey(page);
      const grant = await choose(page, ui.buttons.reviewAccessGrant);
      await grant.locator(ui.hooks.roleSelect).selectOption('auditor');
      await grant.getByRole('button', { name: ui.buttons.reviewAccessGrant, exact: true }).click();
      const link = page.getByRole('link', { name: ui.links.openAccessRequest });
      await link.waitFor();
      const href = await link.getAttribute('href');
      if (!/^\/staff\/access\/requests\/[0-9a-f-]{36}$/.test(href ?? '')) throw new Error('Unexpected access request link.');
      made.grantHref = href;
    }
    const refundDetail = () => made.refundRequest ? [['staff-refund-detail', '/staff/refunds/' + made.refundRequest, '/staff/refunds/[id]']] : [];
    const grantDetail = id => made.grantHref ? [[id, made.grantHref, '/staff/access/requests/[id]']] : [];
    // Per alias: pages to scan (route id, path, title key = route template; one title per template), then an optional
    // step that makes a record, then pages to scan after it. Pages are read when the alias's turn comes.
    const plan = [
      { alias: aliases.manager, pages: () => [['staff-workspace', '/staff', '/staff'], ['staff-cases', '/staff/cases', '/staff/cases'],
        ['staff-case-detail', '/staff/cases/' + records.hotelCase, '/staff/cases/[id]']], make: provisioned ? ['staff-refund-request', requestRefund] : null },
      // The qa case is not assigned to the qa support alias: an empty queue and a denied record.
      { alias: aliases.support, pages: () => [['staff-cases-empty', '/staff/cases', '/staff/cases'],
        ['staff-case-unavailable', '/staff/cases/' + records.hotelCase, '/staff/cases/[id]']] },
      { alias: aliases.risk_analyst, pages: () => [['staff-risk', '/staff/risk', '/staff/risk'], ['staff-risk-detail', '/staff/risk/' + records.riskCase, '/staff/risk/[id]']] },
      { alias: aliases.finance, pages: () => [['staff-refunds', '/staff/refunds', '/staff/refunds'], ...refundDetail()] },
      { alias: aliases.admin_a, pages: () => [['staff-access', '/staff/access', '/staff/access'], ['staff-access-member', '/staff/access/' + aliases.support, '/staff/access/[id]']],
        make: provisioned ? ['staff-access-request', requestGrant] : null, after: () => grantDetail('staff-access-request-maker') },
      { alias: aliases.admin_b, pages: () => grantDetail('staff-access-request-checker') },
      { alias: aliases.auditor, pages: () => [['staff-audit', '/staff/audit', '/staff/audit'],
        ...(event ? [['staff-audit-detail', '/staff/audit/' + event.id, '/staff/audit/[id]']] : [])] },
    ];
    if (!event) skipped.push({ route: 'staff-audit-detail', reason: 'no purchase audit event filed under the qa organisation' });
    if (!provisioned) {
      for (const route of ['staff-refund-detail', 'staff-access-request']) {
        skipped.push({ route, reason: 'made only in a qa run this pass provisions; pass --staff' });
      }
    }
    const scanAll = async (page, pages) => {
      for (const viewport of viewports) {
        await page.setViewportSize(viewport);
        for (const [id, path, titleKey] of pages) await scan(page, { id, surface: 'staff', titleKey }, staff + path, { viewport, motion: 'reduce' });
      }
    };
    for (const { alias, pages, make, after } of plan) {
      const scheduled = pages();
      if (!scheduled.length && !make) continue;      // nothing to open (a record an earlier step could not make)
      const { rows: [person] } = await db.query('SELECT * FROM sec_people WHERE alias=$1 AND active', [alias]);
      if (!person) { skipped.push({ route: 'staff-signed-in', reason: 'qa alias inactive' }); continue; }
      const { context, page } = await qa.staffSession.newStaffPage(browser, { viewport: viewports[0], timeout: 45_000 });
      let stage = 'staff-sign-in:' + (scheduled[0]?.[0] ?? alias.replace(/^qa_[0-9a-f]{6}_/, ''));
      try {
        await qa.staffSession.enrollAndSignIn(page, { origin: staff, alias, recoveryCode: qa.passkeys.recoveryCodeFor(person) });
        stage = 'scan';
        await scanAll(page, scheduled);
        if (make) {
          stage = make[0];
          await page.setViewportSize(viewports[0]);
          await make[1](page);
          stage = 'scan';
          await scanAll(page, after?.() ?? []);
        }
      } catch (error) {
        // Recovery codes are never part of Playwright messages for fill(); keep only the first line anyway.
        errors.push({ route: stage, reason: firstLine(error) });
      } finally {
        await context.close();
      }
    }
    // Both records must have been made and scanned when this pass provisioned the run.
    if (provisioned) {
      for (const id of ['staff-refund-detail', 'staff-access-request-maker', 'staff-access-request-checker']) {
        if (!scanned.some(page => page.route === id)) errors.push({ route: id, reason: 'not scanned (its record could not be made or opened)' });
      }
    }
  } finally {
    // Teardown declines the run's held flight and car risk_hold (PM decisions 52 and 65) and retires its aliases. A
    // failed decline is reported after the tripwire and the database close, so neither is skipped.
    let teardownError = null;
    if (provisioned && state) {
      try { await qa.qaStaff.teardown({ db, run: state.run, log: () => {} }); } catch (error) { teardownError = error; }
    }
    const changes = qa.tripwire.compareSnapshots(before, await qa.tripwire.snapshotProtected(db));
    await db.end();
    if (changes.length) throw new Error('Tripwire: protected staff rows changed: ' + qa.tripwire.describeChanges(changes).join('; '));
    if (teardownError) throw teardownError;
  }
}

// ---- Interaction probes (traveler site) -------------------------------------------------------

// Installed before any page script: buffer every layout shift with the elements that moved.
function recordLayoutShifts() {
  const describe = node => {
    if (!node || node.nodeType !== 1) return null;
    const classes = typeof node.className === 'string' ? node.className.trim().split(/\s+/).filter(Boolean).slice(0, 2).map(c => '.' + c).join('') : '';
    return node.tagName.toLowerCase() + (node.id ? '#' + node.id : '') + classes;
  };
  window.__djlShifts = [];
  try {
    new PerformanceObserver(list => {
      for (const entry of list.getEntries()) {
        window.__djlShifts.push({ value: entry.value, startTime: entry.startTime, hadRecentInput: entry.hadRecentInput,
          sources: (entry.sources ?? []).map(source => describe(source.node)).filter(Boolean).slice(0, 3) });
      }
    }).observe({ type: 'layout-shift', buffered: true });
  } catch {
    window.__djlShifts = null;
  }
}

const clsRoutes = travelerRoutes.filter(route => ['home', 'flights'].includes(route.id));

async function clsProbe(browser) {
  for (const viewport of viewports) {
    for (const route of clsRoutes) {
      const context = await browser.newContext({ viewport, reducedMotion: 'no-preference', locale: 'en-US', timezoneId: 'America/Toronto' });
      const where = { route: route.id, viewport: viewport.width, motion: 'no-preference' };
      try {
        // Warm the dev server's compile and the HTTP cache first: the regression shows on fast loads.
        const warm = await context.newPage();
        await warm.goto(web + route.path, { waitUntil: 'load', timeout: 90_000 });
        await warm.close();
        await context.addInitScript(recordLayoutShifts);
        const page = await context.newPage();
        await page.goto(web + route.path, { waitUntil: 'load', timeout: 90_000 });
        await page.waitForLoadState('networkidle', { timeout: 10_000 }).catch(() => {});
        await page.waitForTimeout(3_000); // late shifts: skeleton swaps, web fonts, images without size
        const entries = await page.evaluate(() => window.__djlShifts);
        if (entries === null) throw new Error('layout-shift entries are not supported by this browser');
        const value = cumulativeLayoutShift(entries);
        const found = clsFindings(entries, where);
        findings.push(...found);
        checks.push({ check: 'cls', ...where, value, limit: CLS_LIMIT, result: found.length ? 'fail' : 'pass' });
      } catch (error) {
        errors.push({ route: 'cls:' + route.id, viewport: viewport.width, reason: firstLine(error) });
      } finally {
        await context.close();
      }
    }
  }
}

// Runs in the page: focusable content inside [data-reveal] items that the layout renders.
function revealTargets() {
  const selector = 'a[href], button:not([disabled]), input:not([disabled]):not([type=hidden]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])';
  const items = [...document.querySelectorAll('[data-reveal]')];
  const targets = [];
  items.forEach((item, index) => {
    const own = item.matches(selector) ? [item] : [];
    for (const element of [...own, ...item.querySelectorAll(selector)]) {
      if (element.closest('[inert]') || element.getAttribute('tabindex') === '-1' || !element.getClientRects().length) continue;
      const text = (element.getAttribute('aria-label') || element.textContent || '').trim().replace(/\s+/g, ' ').slice(0, 40);
      targets.push({ element, label: `[data-reveal]#${index} ${element.tagName.toLowerCase()} "${text}"` });
    }
  });
  return targets;
}

async function revealAndFocusProbe(browser) {
  for (const viewport of viewports) {
    const where = { route: 'home', viewport: viewport.width, motion: 'no-preference' };
    const context = await browser.newContext({ viewport, reducedMotion: 'no-preference', locale: 'en-US', timezoneId: 'America/Toronto' });
    const page = await context.newPage();
    page.setDefaultTimeout(45_000);
    try {
      await page.goto(web + '/', { waitUntil: 'domcontentloaded', timeout: 90_000 });
      await settle(page);
      // The scroll reveals are armed once the motion layer marks itself (motion allowed only).
      const armed = await page.locator('.home-motion[data-motion]').waitFor({ timeout: 15_000 }).then(() => true, () => false);
      await page.evaluate(() => {
        window.scrollTo(0, 0);
        window.__djlFocused = new Set();
        document.addEventListener('focusin', event => window.__djlFocused.add(event.target), true);
      });
      const total = await page.evaluate(() => document.querySelectorAll('a[href], button, input, select, textarea, [tabindex]').length);
      const reachedAll = () => page.evaluate(`(${revealTargets})().every(t => window.__djlFocused.has(t.element))`);
      for (let press = 0; press < Math.min(total + 15, 600); press++) {
        await page.keyboard.press('Tab');
        if (press % 20 === 19 && await reachedAll()) break;
      }
      await page.waitForTimeout(2_000); // let focus reveals and scroll-triggered reveals finish
      const walk = await page.evaluate(`(() => {
        const targets = (${revealTargets})();
        const reached = targets.filter(t => window.__djlFocused.has(t.element));
        const hidden = reached.filter(t => {
          const item = t.element.closest('[data-reveal]');
          const style = getComputedStyle(item);
          return style.visibility === 'hidden' || Number(style.opacity) < 0.9;
        });
        return { expected: targets.map(t => t.label), reached: reached.map(t => t.label), hidden: hidden.map(t => t.label) };
      })()`);
      const found = revealTabFindings(walk, where);
      findings.push(...found);
      checks.push({ check: 'reveal-tab', ...where, motionArmed: armed, expected: walk.expected.length, reached: walk.reached.length,
        hidden: walk.hidden.length, result: found.length ? 'fail' : 'pass' });

      // Focus ring on the dark CTA band, reached by keyboard (Shift+Tab then Tab) so :focus-visible applies.
      const controls = page.locator('.cta-band a[href], .cta-band button');
      const count = await controls.count();
      if (!count) {
        const missing = focusRingFindings({ focused: false }, where, { lemon });
        findings.push(...missing);
        checks.push({ check: 'focus-ring', ...where, control: null, result: 'fail' });
      }
      for (let index = 0; index < count; index++) {
        await controls.nth(index).focus();
        await page.keyboard.press('Shift+Tab');
        await page.keyboard.press('Tab');
        await page.waitForTimeout(250); // outline and colour transitions
        const facts = await page.evaluate(focusRingFacts);
        const ring = focusRingFindings(facts, where, { lemon });
        findings.push(...ring);
        checks.push({ check: 'focus-ring', ...where, control: facts.name ?? null, outline: `${facts.outlineWidth ?? 0}px ${facts.outlineStyle ?? ''} ${facts.outlineColor ?? ''}`.trim(),
          band: facts.bandBackground ?? null, result: ring.length ? 'fail' : 'pass' });
      }
    } catch (error) {
      errors.push({ route: 'reveal-and-focus:home', viewport: viewport.width, reason: firstLine(error) });
    } finally {
      await context.close();
    }
  }
}

async function textSpacingProbe(browser) {
  const viewport = { width: 320, height: 640 };
  const context = await browser.newContext({ viewport, reducedMotion: 'reduce', locale: 'en-US', timezoneId: 'America/Toronto' });
  const page = await context.newPage();
  page.setDefaultTimeout(45_000);
  try {
    for (const route of travelerRoutes) {
      const where = { route: route.id, viewport: viewport.width, motion: 'reduce' };
      try {
        const response = await page.goto(web + route.path, { waitUntil: 'domcontentloaded', timeout: 90_000 });
        if (route.optional && response?.status() === 404) continue;
        await settle(page);
        await page.addStyleTag({ content: TEXT_SPACING_CSS });
        await page.waitForTimeout(300);
        const problem = overflowProblem(await page.evaluate(overflowFacts));
        findings.push(...textSpacingFindings(problem, where));
        checks.push({ check: 'text-spacing-320', ...where, result: problem ? 'fail' : 'pass', ...(problem ? { detail: problem } : {}) });
      } catch (error) {
        errors.push({ route: 'text-spacing:' + route.id, viewport: viewport.width, reason: firstLine(error) });
      }
    }
  } finally {
    await context.close();
  }
}

async function probesPass(browser) {
  await clsProbe(browser);
  await revealAndFocusProbe(browser);
  await textSpacingProbe(browser);
}

const browser = await launchChromium();
const pass = async (name, fn) => {
  try { await fn(browser); } catch (error) { errors.push({ route: name, reason: firstLine(error) }); }
};
try {
  if (!options.only || options.only === 'traveler') await pass('traveler', travelerPass);
  if (!options.only || options.only === 'probes') await pass('probes', probesPass);
  if (!options.only || options.only === 'staff') {
    await pass('staff-sign-in', staffSignInPass);
    await pass('staff-signed-in', staffSignedInPass);
  }
} finally {
  await browser.close();
}

const travelerPages = scanned.filter(page => page.surface === 'traveler' && page.motion === 'reduce');
findings.push(...duplicateTitleFindings(travelerPages));
findings.push(...duplicateTitleFindings(scanned.filter(page => page.surface === 'staff')));
const { failing, baselined, advisory } = classify(findings, baseline);
const report = {
  suite: 'a11y', tags: AXE_TAGS, failingImpacts: ['serious', 'critical'], viewports: viewports.map(v => v.width), motions,
  pages: scanned.length, skipped, errors,
  counts: { failing: failing.length, errors: errors.length, baselined: baselined.length, advisory: advisory.length, needsReview: reviews.length,
    probeChecks: checks.length, probeChecksFailed: checks.filter(c => c.result === 'fail').length },
  probeChecks: checks,
  pageStates: scanned, // route, viewport, motion, document title (generic, never record data) and HTTP status
  failing, baselined, advisory, needsReview: reviews,
};
writeFileSync(out.file(folder, 'report.json'), JSON.stringify(report, null, 2) + '\n');
if (options.contrast) {
  writeFileSync(out.file(folder, 'contrast.json'), JSON.stringify(colors, null, 2) + '\n');
  const measured = colors.flatMap(item => item.measurements);
  console.log('Contrast review:', measured.length, 'targets,', measured.filter(r => !r.points || r.low || !r.full).length,
    'need closer inspection.');
}
writeFileSync(out.file(folder, 'baseline-candidates.json'), JSON.stringify({ version: 1, entries: baselineCandidates(failing) }, null, 2) + '\n');

const rows = new Map();
for (const finding of failing) {
  const key = finding.rule + '|' + finding.impact;
  const row = rows.get(key) ?? { rule: finding.rule, impact: finding.impact, help: finding.help.replace(/ \(.*\)$/, ''), pages: new Set(), nodes: 0 };
  row.pages.add(finding.route + '@' + finding.viewport);
  row.nodes += finding.count;
  rows.set(key, row);
}
console.log(`Scanned ${scanned.length} page states (${skipped.length} skipped); ${checks.length} interaction probe checks.`);
for (const row of checks) {
  const value = row.check === 'cls' ? ` CLS ${row.value}`
    : row.check === 'reveal-tab' ? ` reached ${row.reached}/${row.expected}, hidden ${row.hidden}${row.motionArmed ? '' : ' (motion layer not armed)'}`
      : row.check === 'focus-ring' ? ` "${row.control}" ${row.outline} on ${row.band}` : row.detail ? ' ' + row.detail : '';
  console.log(`${row.result === 'pass' ? 'ok  ' : 'FAIL'} probe ${row.check} ${row.route}@${row.viewport}${value}`);
}
for (const error of errors) console.log(`ERROR ${error.route}${error.viewport ? '@' + error.viewport : ''}: ${error.reason}`);
for (const skip of skipped) console.log(`SKIP ${skip.route}${skip.viewport ? '@' + skip.viewport : ''}: ${skip.reason}`);
for (const row of [...rows.values()].sort((a, b) => b.pages.size - a.pages.size)) {
  console.log(`FAIL ${row.impact.padEnd(8)} ${row.rule.padEnd(24)} ${String(row.pages.size).padStart(3)} pages ${String(row.nodes).padStart(4)} nodes  ${row.help}`);
  console.log('       ' + [...row.pages].join(', '));
}
const bad = failing.length + errors.length;
console.log(`${bad ? 'FAIL' : 'PASS'} a11y: ${failing.length} failing, ${errors.length} not scanned, ${baselined.length} baselined, ${advisory.length} advisory (moderate/minor), ${reviews.length} need manual review. Report: ${folder}`);
process.exitCode = bad ? 1 : 0;
