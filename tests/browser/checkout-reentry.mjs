// Isolated local browser and PostgreSQL only. Lose a real synthetic submission
// response, re-authenticate and reconcile without printing any identifiers.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { setTimeout as delay } from 'node:timers/promises';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { launchChromium } from './lib/browser.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { travelPlan } from './lib/dates.mjs';

const origin = webOrigin();
const idle = process.argv.includes('--real-idle');
assert.equal(process.env.DJL_CLEAN_UI, '1');
assert.notEqual(new URL(origin).port, '3000');
assert.notEqual(new URL(apiOrigin()).port, '4300');
const profile = await fetch(apiOrigin() + '/v1/capabilities', {
  headers: { 'X-DJL-Require-Profile':'mock' }, redirect:'error',
});
assert.ok(profile.ok && (await profile.json()).profile === 'mock');
const config = mockConfig();
const database = new URL(config.databaseUrl);
assert.ok(database.hostname === '127.0.0.1' && database.pathname === '/djl_mock' &&
  database.port !== '55439' && database.port === process.env.DJL_LOCAL_DB_PORT);
const db = openDatabase(config.databaseUrl);
const browser = await launchChromium();
let phase = 'start';

async function exercise(sameOwner) {
  const context = await browser.newContext({
    viewport:{width:390,height:844}, reducedMotion:'reduce', locale:'en-US', serviceWorkers:'block',
  });
  context.setDefaultTimeout(16_000);
  await context.route('**/*', route =>
    new URL(route.request().url()).origin === origin ? route.continue() : route.abort());
  const page = await context.newPage();
  const button = name => page.getByRole('button', {name, exact:typeof name === 'string'});
  const email = randomUUID()+'@example.invalid';
  const password = randomUUID();
  async function login(create, other = false) {
    await page.goto(origin+(create ? '/account?mode=create' : '/account'));
    await page.getByLabel('Email',{exact:true}).fill(other ? randomUUID()+'@example.invalid' : email);
    await page.getByLabel('Password',{exact:true}).fill(other ? randomUUID() : password);
    await button(create ? 'Create account' : 'Sign in with email').click();
    await button(/^Account menu,/).first().waitFor();
  }
  phase = 'register';
  await login(true);
  const { flight } = travelPlan();
  const url = origin+'/checkout?offer=flight-overnight&kind=flights&origin=YYZ&destination=YVR&startDate='+flight.startDate+'&guests=1';
  await page.goto(url);
  phase = 'obtain a fresh fare';
  const quoting = page.waitForResponse(r => r.url() === origin+'/backend/v1/quotes' && r.ok());
  await button('Check final price').click();
  const quote = await (await quoting).json();
  const consent = page.getByRole('checkbox',{name:/I accept the total/});
  const pay = button(/^Pay USD/);
  let submissions = 0, firstKey, accepted = false, sameKey = false;
  await page.route('**/backend/v1/bookings', async route => {
    if (route.request().method() !== 'POST') return route.fallback();
    const key = await route.request().headerValue('Idempotency-Key');
    if (++submissions === 1) {
      firstKey = key;
      const response = await route.fetch({ maxRetries:0, maxRedirects:0 });
      accepted = response.ok();
      return route.abort('connectionreset');
    }
    sameKey = Boolean(firstKey && key === firstKey);
    return route.fallback();
  });
  phase = 'accept, lose reply and leave the app';
  await consent.check();
  await pay.click();
  await page.getByRole('alert').filter({hasText:/could not be reached/i}).waitFor();
  assert.ok(accepted && firstKey);
  const cdp = await context.newCDPSession(page);
  await cdp.send('Emulation.setFocusEmulationEnabled',{enabled:false});
  const { windowId } = await cdp.send('Browser.getWindowForTarget');
  const changeWindow = async windowState => {
    await cdp.send('Browser.setWindowBounds',{windowId, bounds:{windowState}});
    await page.waitForFunction(expected => document.hasFocus() === expected, windowState === 'normal');
  };
  if (idle) {
    phase = 'leave the submitted checkout idle beyond session and quote expiry';
    const start = Date.now();
    console.log(new Date(start).toISOString(), 'SUBMITTED response withheld, waiting for real idle limit');
    const resume = page.locator('#session-return [data-phase="idle"] button');
    await resume.waitFor({timeout:17*60_000});
    assert.equal(await pay.isVisible(),false);
    await delay(Math.max(0, start + 15*60_000 + 8_000 - Date.now()));
    assert.ok(Date.parse(quote.expiresAt) < Date.now());
    await resume.click();
  } else {
    await changeWindow('minimized');
    phase = 'end the session remotely';
    const ended = await context.request.delete(origin+'/backend/v1/session', {headers:{Origin:origin},maxRedirects:0});
    assert.equal(ended.status(),200);
    await changeWindow('normal');
  }
  await button('Sign in with email').waitFor();
  phase = sameOwner ? 'same traveler recovery' : 'other traveler isolation';
  await login(!sameOwner, !sameOwner);
  await page.goto(url);
  const recovered = page.getByText(/checkout may already have reached us/i);
  if (sameOwner) {
    await recovered.waitFor({timeout:5000});
    assert.equal(await consent.isChecked(),false);
    await consent.check();
    await pay.click();
    await page.waitForURL('**/trips/*');
    await page.getByText('Ticketed',{exact:true}).first().waitFor({timeout:30_000});
    assert.ok(submissions === 2 && sameKey);
  } else {
    await button('Check final price').waitFor();
    assert.equal(await recovered.count(),0);
    assert.equal(submissions,1);
    assert.equal(await page.evaluate(() => Object.keys(sessionStorage).some(k=>k.startsWith('djl.checkout.'))),false);
  }
  phase = 'reconcile final order';
  const ledger = () => db.query(`SELECT count(distinct b.id)::int bookings,
    count(distinct b.idempotency_key)::int attempts, count(distinct o.booking_id)::int orders,
    count(distinct p.booking_id)::int payments, sum(p.amount_minor)::int amount
    FROM travel_bookings b LEFT JOIN mock_supplier_orders o ON o.booking_id=b.id
    LEFT JOIN mock_payment_intents p ON p.booking_id=b.id
    WHERE b.quote_id=$1 AND b.payment_state='captured'`,[quote.id]);
  // When B signs in, no owner receipt poll is running to wait for the worker.
  let counts = await ledger();
  for (let i=0; i<60 && counts.rows[0].bookings === 0; i++) {
    await delay(500);
    counts = await ledger();
  }
  assert.deepEqual(counts.rows[0], {bookings:1,attempts:1,orders:1,payments:1,amount:quote.totalMinor});
  console.log('PASS',new Date().toISOString(), sameOwner ? 're-authenticated owner, fresh consent, same key' : 'new owner saw no prior checkout',
    'one booking, one order, one matching capture');
  await context.close();
}

try {
  if (!idle) await exercise(false);
  await exercise(true);
} catch (error) {
  console.error('FAIL',phase,error.name,'line',error.stack?.match(/checkout-reentry\.mjs:(\d+)/)?.[1]);
  process.exitCode = 1;
} finally {
  await browser.close();
  await db.end();
}
