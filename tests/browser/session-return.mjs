// Standalone regression on a disposable mock stack. No clock override.
// --real-idle keeps each authenticated page idle for a full 15 minutes.
// --repeat probes nine returns per role, including alternating compact drawers.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';
import { provision, teardown } from '../../infra/local/qa-staff.mjs';
import { apiOrigin, webOrigin, staffOrigin } from './lib/origins.mjs';
import { output } from './lib/output.mjs';
import { launchChromium } from './lib/browser.mjs';
import { isQaAlias } from './lib/qa-aliases.mjs';
import { button, enrollAndSignIn, newStaffPage } from './lib/staff-session.mjs';
import * as ui from './lib/staff-selectors.mjs';

const idle = process.argv.includes('--real-idle');
const drawer = process.argv.includes('--drawer');
const cycles = process.argv.includes('--repeat') ? 9 : 1;
const evidence = output();
const traveler = {
  create: 'Create account', email: 'Email', password: 'Password',
  menu: /^Account menu,/, signIn: 'Sign in with email',
  openDrawer: 'Toggle navigation', closeDrawer: 'Close navigation',
};
const log = (...args) => console.log(new Date().toISOString(), ...args);
assert.equal(process.env.DJL_CLEAN_UI, '1');
for (const site of [apiOrigin(), webOrigin(), staffOrigin()]) {
  assert.ok(!['3000', '3001', '4300'].includes(new URL(site).port));
}
const profile = await fetch(apiOrigin()+'/v1/capabilities', {
  redirect: 'error', headers: { 'X-DJL-Require-Profile':'mock' },
});
assert.ok(profile.ok && (await profile.json()).profile === 'mock');
const config = mockConfig();
const database = new URL(config.databaseUrl);
assert.ok(database.hostname === '127.0.0.1' && database.pathname === '/djl_mock' &&
  database.port !== '55439' && database.port === process.env.DJL_LOCAL_DB_PORT);
const db = openDatabase(config.databaseUrl);
let fixtures, browser, step = 'start';

async function exercise(role) {
  const team = role === 'staff';
  const origin = team ? staffOrigin() : webOrigin();
  step = role+' login';
  let page, context;
  if (team) {
    fixtures = await provision({ db, log: () => {} });
    const alias = fixtures.aliases.auditor;
    assert.ok(isQaAlias(alias, fixtures.run));
    const { rows: [person] } = await db.query('SELECT * FROM sec_people WHERE alias=$1 AND active', [alias]);
    ({ context, page } = await newStaffPage(browser));
    await enrollAndSignIn(page, { origin, alias, recoveryCode: recoveryCodeFor(person) });
  } else {
    context = await browser.newContext({ viewport: { width:390, height:844 }, reducedMotion:'reduce' });
    page = await context.newPage();
    await page.goto(origin+'/account?mode=create');
    await page.getByLabel(traveler.email, { exact:true }).fill(randomUUID()+'@example.invalid');
    await page.getByLabel(traveler.password, { exact:true }).fill(randomUUID());
    await button(page, traveler.create).click();
  }
  const personal = button(page, team ? ui.buttons.signOut : traveler.menu).first();
  const login = button(page, team ? ui.buttons.signIn : traveler.signIn);
  const cover = page.locator(ui.hooks.sessionReturn);
  await personal.waitFor();
  await page.goto(origin+(team ? '/staff' : '/account'));
  await personal.waitFor();
  const cdp = await context.newCDPSession(page);
  await cdp.send('Emulation.setFocusEmulationEnabled', { enabled:false });
  const { windowId } = await cdp.send('Browser.getWindowForTarget');
  async function windowState(windowState) {
    await cdp.send('Browser.setWindowBounds', { windowId, bounds:{ windowState } });
    await page.waitForFunction(expected => document.hasFocus() === expected, windowState === 'normal');
  }
  const folder = evidence.dir(team ? 'staff_web' : 'mobile_web','return');
  let attempts = 0;
  for (let turn = 0; turn < cycles; turn++) {
    step = role+' offline return '+(turn+1);
    const openDrawer = !team && (drawer || (cycles > 1 && turn % 2 === 0));
    if (openDrawer) {
      await button(page, traveler.openDrawer).click();
      await button(page, traveler.closeDrawer).waitFor();
    }
    await windowState('minimized');
    attempts = 0;
    await page.route('**/backend/v1/session', route => {
      if (route.request().method() === 'GET' && ++attempts === 1) return route.abort('internetdisconnected');
      return route.fallback();
    });
    await windowState('normal');
    const retry = page.locator(ui.hooks.retrySession);
    await retry.waitFor({ timeout:8_000 });
    assert.equal(await personal.isVisible(), false);
    assert.equal(await page.locator(ui.hooks.main).first().isVisible(), false);
    if (!turn || (!team && !drawer && turn === 1)) {
      await cover.screenshot({
        animations:'disabled', path:evidence.file(folder, openDrawer ? 'drawer-offline.png' : 'offline.png'),
      });
    }
    await page.keyboard.press('Tab');
    assert.equal(await retry.evaluate(el => document.activeElement === el), true);
    assert.equal(attempts, 1, 'Focus movement must not retry the network operation');
    await page.keyboard.press('Enter');
    await personal.waitFor();
    await cover.waitFor({ state:'hidden' });
    assert.equal(attempts, 2);
    if (turn+1 < cycles) await page.unroute('**/backend/v1/session');
  }
  log('PASS', role, cycles, 'offline refusal, accessible retry, verified return');
  if (idle) {
    step = role+' idle';
    const start = Date.now();
    const resume = page.locator(ui.hooks.resumeSession);
    await resume.waitFor({ timeout:17 * 60_000 });
    assert.equal(await personal.isVisible(), false);
    await cover.screenshot({animations:'disabled', path:evidence.file(folder, 'idle.png')});
    await delay(Math.max(0, start + 15 * 60_000 + 8_000 - Date.now()));
    assert.equal(attempts, 2);
    await resume.click();
  } else {
    step = role+' independent revocation';
    await windowState('minimized');
    // This is a separate gateway request without a broadcast to the UI.
    const endpoint = origin+'/backend/v1/session';
    const revoked = await context.request.delete(endpoint, { headers:{ Origin:origin }, maxRedirects:0 });
    assert.equal(revoked.status(), 200);
    assert.equal((await context.request.get(endpoint, { maxRedirects:0 })).status(), 401);
    await windowState('normal');
  }
  await login.waitFor();
  assert.equal(await personal.isVisible(), false);
  log('PASS', role, idle ? 'real idle expiry' : 'independent revocation', 'requires sign-in');
  await context.close();
}

try {
  browser = await launchChromium();
  for (const role of drawer ? ['traveler'] : ['traveler', 'staff']) await exercise(role);
} catch (error) {
  log('FAIL', step, error.name, 'line', error.stack?.match(/session-return\.mjs:(\d+)/)?.[1]);
  process.exitCode = 1;
} finally {
  await browser?.close();
  if (fixtures && !fixtures.tornDown) await teardown({ db, run:fixtures.run, log:() => {} });
  await db.end();
}
