// Exercise the actual mock challenge, including leaving it and coming back.
// Only disposable local data. Never write a form, credential, key or receipt.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {mockConfig} from '../../services/api/src/config.mjs';
import {openDatabase} from '../../services/api/src/db.mjs';
import {launchChromium} from './lib/browser.mjs';
import {apiOrigin, webOrigin} from './lib/origins.mjs';
import {travelPlan} from './lib/dates.mjs';

const origin = webOrigin();
const dbUrl = new URL(mockConfig().databaseUrl);
assert.equal(process.env.DJL_CLEAN_UI, '1');
assert.notEqual(new URL(origin).port, '3000');
assert.notEqual(new URL(apiOrigin()).port, '4300');
assert.ok(dbUrl.hostname === '127.0.0.1' && dbUrl.pathname === '/djl_mock' &&
  dbUrl.port !== '55439' && dbUrl.port === process.env.DJL_LOCAL_DB_PORT);
const guard = {'X-DJL-Require-Profile':'mock'};
const profile = await fetch(apiOrigin()+'/v1/capabilities', {headers:guard, redirect:'error'});
assert.ok(profile.ok && (await profile.json()).profile === 'mock');
const db = openDatabase(dbUrl.href);
const browser = await launchChromium();
let stage = 'start';

async function exercise(width) {
  stage = 'synthetic registration';
  const context = await browser.newContext({
    viewport:{width,height:width < 600 ? 568 : 900}, serviceWorkers:'block', locale:'en-US',
  });
  context.setDefaultTimeout(15_000);
  let submissions = 0;
  let sameKey = true;
  let firstKey;
  await context.route('**/*', async route => {
    const request = route.request();
    const url = new URL(request.url());
    if (url.origin !== origin) return route.abort();
    if (!url.pathname.startsWith('/backend/')) return route.continue();
    if (url.pathname === '/backend/v1/bookings' && request.method() === 'POST') {
      const key = await request.headerValue('Idempotency-Key');
      if (++submissions === 1) firstKey = key;
      sameKey &&= Boolean(key && key === firstKey);
    }
    return route.continue({headers:{...request.headers(),...guard}});
  });
  const page = await context.newPage();
  const button = name => page.getByRole('button',{name,exact:typeof name === 'string'});
  const consent = page.getByRole('checkbox',{name:/I accept the total/});
  const method = page.getByLabel('Mock payment method');
  const pay = button(/^Pay USD/);
  const verify = button('Verify and pay');
  const alert = page.locator('main').getByRole('alert');
  await page.goto(origin+'/account?mode=create');
  await page.getByLabel('Email',{exact:true}).fill(randomUUID()+'@example.invalid');
  await page.getByLabel('Password',{exact:true}).fill(randomUUID());
  await button('Create account').click();
  await button(/^Account menu,/).first().waitFor();
  stage = 'quote';
  await page.goto(origin+'/checkout?offer=flight-overnight&kind=flights&origin=YYZ&destination=YVR&startDate='+
    travelPlan().flight.startDate+'&guests=1');
  const priced = page.waitForResponse(r=>r.url()===origin+'/backend/v1/quotes' && r.ok());
  await button('Check final price').click();
  const fare = await (await priced).json();
  assert.ok(fare.currency==='USD' && fare.totalMinor===45450 && fare.id);
  const noBooking = async () => {
    const {rowCount} = await db.query('SELECT 1 FROM travel_bookings WHERE quote_id=$1',[fare.id]);
    assert.equal(rowCount,0);
  };
  const refusal = async (option, code) => {
    await method.selectOption(option);
    assert.ok(await pay.isDisabled() && !await consent.isChecked());
    await consent.check();
    const result = page.waitForResponse(r=>r.url()===origin+'/backend/v1/bookings');
    await pay.click();
    const response = await result;
    assert.ok(response.status()===402 && (await response.json()).error.code===code);
    await page.locator('main [role="alert"]:focus').waitFor();
    assert.equal(await consent.isChecked(),false);
    await noBooking();
  };
  stage = 'declined test payment';
  await refusal('tok_mock_decline','PAYMENT_DECLINED');
  assert.match(await alert.innerText(),/Payment was declined/);
  assert.equal(submissions,1);
  const challenge = async () => {
    await refusal('tok_mock_step_up','PAYMENT_STEP_UP_REQUIRED');
    assert.equal(await method.inputValue(),'tok_mock_step_up');
    assert.equal(await verify.isDisabled(),true);
    assert.equal(await alert.innerText(),'Confirm the mock payment verification below.');
    assert.equal(await page.getByText(/mock payment verification/i).count(),1);
    assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth<=innerWidth+1));
  };
  stage = 'first challenge';
  await challenge();
  stage = 'withdraw uncompleted challenge';
  await method.selectOption('tok_mock_success');
  assert.equal(await verify.count(),0);
  assert.equal(await page.getByText(/mock payment verification/i).count(),0);
  assert.ok(await pay.isDisabled() && !await consent.isChecked());
  assert.equal(submissions,2);
  await noBooking();
  stage = 'separate challenge';
  await challenge();
  assert.equal(submissions,3);
  stage = 'verify once with new consent';
  await consent.check();
  await verify.click();
  await page.waitForURL('**/trips/*');
  await page.locator('[data-status=ticketed]').first().waitFor({timeout:30_000});
  assert.ok(sameKey && submissions===4);
  stage = 'reconcile ticket and payment';
  const {rows} = await db.query(`SELECT b.status, o.status supplier, p.status processor,
    p.amount_minor, p.currency FROM travel_bookings b
    LEFT JOIN mock_supplier_orders o ON o.booking_id=b.id
    LEFT JOIN mock_payment_intents p ON p.booking_id=b.id
    WHERE b.quote_id=$1`,[fare.id]);
  assert.equal(rows.length,1);
  const row = rows[0];
  assert.ok(row.status==='ticketed' && row.supplier==='accepted' && row.processor==='captured' &&
    Number(row.amount_minor)===fare.totalMinor && row.currency===fare.currency);
  console.log('PASS',width,'decline and abandoned challenge booked nothing, one verified ticket and USD 454.50 capture');
  await context.close();
}
try {
  for (const width of [320,1440]) await exercise(width);
} catch(error) {
  console.error('FAIL',stage,error.name,'line',error.stack?.match(/payment-verification\.mjs:(\d+)/)?.[1]);
  process.exitCode=1;
} finally {
  await browser.close();
  await db.end();
}
