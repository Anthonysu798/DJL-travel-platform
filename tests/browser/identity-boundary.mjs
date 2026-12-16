// The local release gate for a real browser session shared across tabs.
// Run on an isolated, discovery-enabled mock stack. No credentials in output.
import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { resolve } from 'node:path';
import { launchChromium } from './lib/browser.mjs';
import { apiOrigin, webOrigin } from './lib/origins.mjs';
import { output } from './lib/output.mjs';
import { travelPlan } from './lib/dates.mjs';

const origin = webOrigin();
assert.equal(process.env.DJL_CLEAN_UI, '1', 'An isolated browser stack is required');
assert.notEqual(new URL(origin).port, '3000');
assert.notEqual(new URL(apiOrigin()).port, '4300');
const profile = await fetch(apiOrigin() + '/v1/capabilities', {
  headers: { 'X-DJL-Require-Profile': 'mock' }, redirect: 'error',
});
assert.ok(profile.ok && (await profile.json()).profile === 'mock');
const out = output().dir('desktop_web', 'identity-boundary');
const browser = await launchChromium();
let stage = 'setup';
try {
  const context = await browser.newContext({
    viewport: { width: 390, height: 844 }, locale: 'en-US', reducedMotion: 'reduce',
    timezoneId: 'America/Toronto', serviceWorkers: 'block',
  });
  const foreign = new Set();
  await context.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.origin === origin) return route.continue();
    foreign.add(url.origin);
    return route.abort();
  });
  context.setDefaultTimeout(15_000);
  const pages = await Promise.all([context.newPage(), context.newPage()]);
  const [main, other] = pages;
  const button = (page, name) => page.getByRole('button', {name, exact: typeof name === 'string'});
  const menu = page => button(page, /^Account menu,/);
  const visit = async (page, path) => {
    await page.goto(origin + path, { waitUntil: 'domcontentloaded' });
    await page.getByRole('note').filter({hasText:'Mock bookings'}).first().waitFor();
  };
  const capture = async (page, file) => {
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth+1));
    await page.screenshot({path: resolve(out, file+'.png'), animations:'disabled',
      mask:[menu(page),page.locator('input'),page.locator('.account-trigger'),page.locator('.ac-avatar')],
      maskColor:'#222428'});
  };
  const create = async () => {
    await visit(main, '/account?mode=create');
    await main.getByLabel('Email',{exact:true}).fill(randomUUID()+'@example.invalid');
    await main.getByLabel('Password',{exact:true}).fill(randomUUID());
    await button(main,'Create account').click();
    await menu(main).first().waitFor();
    assert.ok((await context.cookies()).some(c => c.name === 'djl_traveler_session' && c.httpOnly && c.sameSite === 'Strict'));
  };
  const leave = async () => {
    await visit(main, '/account');
    await menu(main).first().click();
    // Keep the authenticated DELETE in flight. Neither tab should keep
    // personal details or actionable controls visible while it waits.
    let release, entered;
    const sent = new Promise(done => { entered = done; });
    const held = new Promise(done => { release = done; });
    await main.route('**/backend/v1/session', async route => {
      if (route.request().method() === 'DELETE') {
        entered();
        await held;
      }
      await route.fallback();
    });
    try {
      await main.getByRole('menuitem',{name:'Sign out'}).click();
      await Promise.race([sent, main.waitForTimeout(3000).then(() => { throw Error('No logout request'); })]);
      for (const page of [main, other]) {
        await page.locator('main').waitFor({ state:'hidden', timeout:3000 });
        assert.equal(await page.evaluate(() => sessionStorage.getItem('djl.checkout.synthetic')), null);
        assert.equal(await menu(page).count(), 0);
      }
    } finally { release(); }
    await button(main,'Sign in with email').waitFor();
  };
  stage = 'register A';
  await create();
  stage = 'favorite and consent';
  await visit(main,'/');
  const save = button(main,/^Save /).first();
  stage = 'tap favorite on home';
  await save.click();
  await button(main,/^Remove from saved /).first().waitFor();
  stage = 'read saved destination';
  await visit(main,'/saved');
  await button(main,/^Remove from saved /).first().waitFor();
  const sync=main.getByRole('checkbox',{name:'Sync search history'});
  stage = 'sync consent';
  await sync.click(); // Controlled checkbox commits after the server acknowledges consent.
  await main.locator('input[type=checkbox]:checked:enabled').waitFor();
  stage = 'search YVR and watch an actual fare';
  const {flight}=travelPlan();
  await visit(main,'/flights?origin=YYZ&destination=YVR&startDate='+flight.startDate+'&guests=1');
  await button(main,'Watch fare').click();
  await button(main,'Watching fare').waitFor();
  stage = 'inspect and reprice';
  await main.getByRole('link',{name:'View flight'}).first().click();
  await main.getByRole('link',{ name:'Continue to checkout' }).click();
  await button(main,'Check final price').click();
  await main.getByRole('heading',{name:'Review final price'}).waitFor();
  const consent = main.getByRole('checkbox',{name:/I accept the total/});
  assert.equal(await consent.isChecked(),false);
  await consent.check();
  const pay = button(main,/^Pay (USD|CAD)/);
  stage = 'synthetic purchase and receipt';
  await pay.click();
  await main.waitForURL('**/trips/*');
  await main.getByText('Ticketed',{exact:true}).first().waitFor({timeout:30_000});
  const receipt = new URL(main.url()).pathname;
  assert.ok(/^\/trips\/[0-9a-f-]{36}$/i.test(receipt));
  stage = 'booking help and refund delay self-service';
  await button(main,/Need help with this trip/).click();
  await main.getByText('Check in for a flight',{exact:true}).waitFor();
  assert.equal(await main.getByRole('link',{name:/check in|check-in/i}).count(),0);
  await main.getByRole('link',{name:'Get help'}).click();
  await main.getByRole('heading',{name:'Travel support'}).waitFor();
  const refund = main.locator('#help-refund');
  await refund.locator('summary').press('Enter');
  await refund.getByText(/original payment method/).waitFor();
  assert.equal(await main.locator('main details').count(),6);
  // The support desk adds the in-app assistant and owner-scoped cases; still no phone or email channel.
  assert.equal(await main.locator('main a[href^="tel:"],main a[href^="mailto:"],main .sd-faq form').count(),0);
  await main.getByRole('textbox',{name:'Message the assistant'}).waitFor();
  await capture(main,'refund-troubleshooting');
  await main.getByRole('link',{name:'Open my trips'}).click();
  await main.locator('main a[href="'+receipt+'"]').first().click();
  await main.getByText('Ticketed',{exact:true}).first().waitFor();
  stage='verify A library in second tab';
  await visit(other,'/saved');
  await other.getByRole('link',{name:/YYZ → YVR/}).first().waitFor();
  await button(other,'Remove notification').first().waitFor();
  await button(other,/^Remove from saved /).first().waitFor();
  await button(other,'Clear search history').waitFor();
  await capture(other,'account-a-library');
  // A synthetic sentinel simulates a second checkout. No reference or PII.
  await other.evaluate(() => sessionStorage.setItem('djl.checkout.synthetic', 'pending'));
  stage='sign out of A across two tabs';
  await leave();
  await other.waitForURL(origin+'/account');
  await button(other,'Sign in with email').waitFor();
  assert.equal(await other.evaluate(() => sessionStorage.getItem('djl.checkout.synthetic')),null);
  stage='register B and verify isolation';
  await create();
  await menu(other).first().waitFor();
  await visit(other,'/saved');
  await other.getByText('No saved destinations',{exact:true}).waitFor();
  await other.getByText('No fare alerts yet.',{exact:true}).waitFor();
  await other.getByText('No new notifications',{exact:true}).waitFor();
  assert.equal(await other.getByRole('checkbox',{name:'Sync search history'}).isChecked(),false);
  assert.equal(await button(other,'Clear search history').count(),0);
  assert.equal(await other.getByRole('link',{name:/YYZ → YVR/}).count(),0);
  await capture(other,'account-b-library');
  stage='owner-only receipt';
  await visit(other,receipt);
  await other.getByRole('heading',{name:'Trip unavailable'}).waitFor();
  await capture(other,'foreign-receipt-denied');
  stage='interrupted sign-out holds both tabs for explicit retry';
  await visit(main, '/account');
  await menu(main).first().click();
  let abortLogout = true;
  await main.route('**/backend/v1/session', async route => {
    if (abortLogout && route.request().method() === 'DELETE') {
      abortLogout = false;
      return route.abort('internetdisconnected');
    }
    return route.fallback();
  });
  await main.getByRole('menuitem',{name:'Sign out'}).click();
  for (const tab of [main, other]) {
    await tab.getByRole('alert').filter({hasText:'Sign-out is incomplete'}).waitFor();
    await tab.locator('main').waitFor({state:'hidden'});
    assert.equal(await menu(tab).count(),0);
  }
  await capture(main, 'sign-out-retry');
  await main.keyboard.press('Tab');
  assert.equal(await button(main,'Try again').evaluate(node => node === document.activeElement), true);
  await main.keyboard.press('Enter');
  for (const tab of [main,other]) await button(tab,'Sign in with email').waitFor();
  assert.ok(!(await context.cookies()).some(c => c.name === 'djl_traveler_session'));
  stage = foreign.has('https://tile.openstreetmap.org') ? 'blocked external map request' : 'same-origin request check';
  assert.equal(foreign.size,0);
  console.log('PASS A/B signup, save, opt-in history, watch, reprice, issued test flight, receipt help, refund self-service, inbox, delayed two-tab logout, offline retry, draft clearing and B denial. No external origin.');
} catch (error) {
  const at = String(error.stack).match(/identity-boundary\.mjs:(\d+)/)?.[1];
  const kind = error.message.includes('strict mode violation') ? 'ambiguous selector' : error.name;
  console.error('FAIL '+stage+' ('+kind+', line '+at+').');
  process.exitCode=1;
} finally { await browser.close(); }
