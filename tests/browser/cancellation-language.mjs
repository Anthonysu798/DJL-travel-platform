// Real UI on a disposable local mock stack. One test account, one purchase
// and one cancellation. Never write the receipt page or record identifiers.
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {readFile} from 'node:fs/promises';
import {openDatabase} from '../../services/api/src/db.mjs';
import {mockConfig} from '../../services/api/src/config.mjs';
import {apiOrigin, webOrigin} from './lib/origins.mjs';
import {output} from './lib/output.mjs';
import {launchChromium} from './lib/browser.mjs';
import {travelPlan} from './lib/dates.mjs';

const sameLine = value => value.replace(/\s+/g, ' ').trim();
const origin = webOrigin();
const realExpiry = process.argv.includes('--real-expiry');
const profileHeader = {'X-DJL-Require-Profile':'mock'};
assert.equal(process.env.DJL_CLEAN_UI,'1');
assert.notEqual(new URL(origin).port,'3000');
assert.notEqual(new URL(apiOrigin()).port,'4300');
const profile = await fetch(apiOrigin()+'/v1/capabilities',{headers:profileHeader,redirect:'error'});
assert.ok(profile.ok && (await profile.json()).profile === 'mock');
const config = mockConfig();
const database = new URL(config.databaseUrl);
assert.ok(database.hostname === '127.0.0.1' && database.pathname === '/djl_mock' &&
  database.port !== '55439' && database.port === process.env.DJL_LOCAL_DB_PORT);
const db = openDatabase(config.databaseUrl);
const browser = await launchChromium();
let phase = 'prepare';
try {
  const context = await browser.newContext({
    viewport:{width:1280,height:820},locale:'en-US', timezoneId:'America/Toronto',
    serviceWorkers:'block', reducedMotion:'reduce',
  });
  context.setDefaultTimeout(15_000);
  let bookings = 0, cancellations = 0;
  await context.route('**/*', route => {
    const req = route.request();
    const url = new URL(req.url());
    if (url.origin !== origin) return route.abort();
    if (!url.pathname.startsWith('/backend/')) return route.continue();
    if (req.method() === 'POST' && url.pathname.endsWith('/bookings')) bookings++;
    if (req.method() === 'POST' && url.pathname.endsWith('/cancel')) cancellations++;
    return route.continue({headers:{...req.headers(), ...profileHeader}});
  });
  const page = await context.newPage();
  const pageErrors = [];
  page.on('pageerror',error=>pageErrors.push(error.name));
  const button = name => page.getByRole('button',{name, exact:typeof name === 'string'});
  phase = 'synthetic registration';
  await page.goto(origin + '/account?mode=create');
  await page.getByLabel('Email',{exact:true}).fill(randomUUID()+'@example.invalid');
  await page.getByLabel('Password',{exact:true}).fill(randomUUID());
  await button('Create account').click();
  await button(/^Account menu,/).first().waitFor();
  phase = 'one accepted overnight fare';
  const {flight} = travelPlan();
  // A payment decision cannot fade in or slide while it accepts input,
  // even for travelers who have not requested reduced motion.
  await page.emulateMedia({reducedMotion:'no-preference'});
  await page.goto(origin+'/checkout?offer=flight-overnight&kind=flights&origin=YYZ&destination=YVR&startDate='+flight.startDate+'&guests=1');
  const priced = page.waitForResponse(r=>r.url()===origin+'/backend/v1/quotes' && r.ok());
  await button('Check final price').click();
  const fare = await (await priced).json();
  assert.equal(fare.currency,'USD');
  assert.equal(fare.totalMinor,45450);
  const agree = page.getByRole('checkbox',{name:/I accept the total/});
  await agree.waitFor();
  phase = 'readable checkout on first frame';
  const stable = screen => screen.evaluateAll(nodes=>nodes.length>0 && nodes.every(node=>{
    const css=getComputedStyle(node);
    return css.opacity==='1' && css.animationName==='none' && css.transform==='none' && css.translate==='none';
  }));
  assert.ok(await stable(page.locator('main .details-main > *')));
  assert.equal(await agree.isChecked(),false);
  await agree.check();
  await button(/^Pay USD/).click();
  await page.waitForURL('**/trips/*');
  await page.locator('[data-status=ticketed]').first().waitFor({timeout:30_000});
  phase = 'readable receipt on first frame';
  assert.ok(await stable(page.locator('main .details-main > *')));
  await page.emulateMedia({reducedMotion:'reduce'});
  const tripId = new URL(page.url()).pathname.split('/').pop();
  assert.equal(bookings,1);
  const receipt = page.locator('aside[aria-labelledby=receipt-heading]');
  const save = async (locale, width, type) => {
    const panel = receipt.locator('.panel');
    const content = await panel.innerText();
    // The payment and terms panel has no booking, ticket or person fields.
    assert.ok(!/@|[0-9a-f]{8}-[0-9a-f]{4}-|\d{6,}/i.test(content) && !content.includes(tripId));
    assert.equal(await panel.locator('input, [contenteditable], .reference').count(),0);
    const out = output();
    const folder = out.dir(width < 768 ? 'mobile_web' : 'desktop_web','cancel-locales');
    // Keep the sticky account header out of evidence. At 320px the full
    // receipt is taller than the viewport, so inspect just the decision.
    const region = type==='estimate' ? panel.locator('.cancel-decision') : panel;
    if (type!=='estimate') await region.evaluate(node=>node.scrollIntoView({block:'center',behavior:'instant'}));
    await region.screenshot({
      path:out.file(folder,locale+'-'+width+'-'+type+'.png'),
      mask:[page.locator('.account-trigger'),page.locator('.ac-avatar')],
      animations:'disabled',
    });
  };
  for (const [locale,width] of [['en',1280],['zh-Hans',360],['zh-Hant',390],['es',320],['fr',375]]) {
    phase = locale+' translated receipt';
    const dict = locale === 'en' ? {} :
      JSON.parse(await readFile(new URL('../../packages/i18n/messages/'+locale+'.json',import.meta.url),'utf8'));
    const copy = key => dict[key] ?? key;
    const money = amount => sameLine(new Intl.NumberFormat(locale==='en'?'en-CA':locale,
      {style:'currency',currency:'USD',currencyDisplay:'code'}).format(amount/100));
    await context.addCookies([{url:origin,name:'djl_language',value:locale}]);
    await page.setViewportSize({width,height:width === 320 ? 568 : 812});
    await page.reload();
    await page.locator('html[lang="'+locale+'"]').waitFor();
    const review = button(copy('Review cancellation'));
    const confirm = button(copy('Confirm cancellation'));
    const estimate = async () => {
      phase = locale+' show both deadlines';
      const quoted = page.waitForResponse(r=>r.url().endsWith('/cancellation-quote'));
      await review.press('Enter');
      const response = await quoted;
      assert.equal(response.status(),201);
      const quote = await response.json();
      assert.ok(quote.tripId === tripId && quote.currency === 'USD' && quote.tier === 'fee');
      assert.equal(quote.feeMinor,7500);
      assert.equal(quote.refundMinor,37950);
      assert.ok(Date.parse(quote.expiresAt) < Date.parse(quote.deadlineAt));
      await confirm.waitFor();
      const text = sameLine(await receipt.innerText());
      for(const key of ['Cancellation deadline','Quote expires','Refund to original payment method']) {
        assert.ok(text.includes(sameLine(copy(key))),'Missing '+key);
      }
      for (const amount of [45450,7500,37950]) assert.ok(text.includes(money(amount)),'amount in minor units '+amount);
      assert.ok(text.includes('22:30'));
      phase = locale+' responsive controls';
      assert.ok(await page.evaluate(()=>document.documentElement.scrollWidth <= innerWidth+1), 'Horizontal overflow');
      const heading = receipt.getByRole('heading',{name:copy('Cancellation quote'),exact:true});
      await receipt.locator('h3:focus').waitFor();
      const top = await page.locator('.nav-frame').boundingBox();
      const titleBox = await heading.boundingBox();
      assert.ok(titleBox && top && titleBox.y>=top.y+top.height-1 && titleBox.y+titleBox.height<=page.viewportSize().height,
        'Decision heading must be visible below site navigation');
      for (const c of [confirm,button(copy('Keep booking'))]) {
        const bounds = await c.boundingBox();
        assert.ok(bounds && bounds.x>=-1 && bounds.x+bounds.width<=width+1 && bounds.height>=44);
      }
      assert.equal(cancellations,0);
      return quote;
    };
    const before = await estimate();
    phase = locale+' payment panel';
    await save(locale,width,'estimate');
    if (locale!=='fr') {
      await page.keyboard.press('Tab');
      assert.ok(await confirm.evaluate(node=>node.matches(':focus')));
      await page.keyboard.press('Tab');
      assert.ok(await button(copy('Keep booking')).evaluate(node=>node.matches(':focus')));
      await page.keyboard.press('Enter');
      await review.waitFor();
      await receipt.locator('button:focus').waitFor();
      assert.ok(await review.evaluate(node=>node.matches(':focus')));
      assert.equal(cancellations,0);
      console.log('PASS',locale,width,'disclosed total, fee, refund and deadlines. Kept booking.');
      continue;
    }
    if (realExpiry) {
      phase = 'five-minute timeout';
      console.log(new Date().toISOString(),'Waiting for actual estimate expiry.');
      await review.waitFor({timeout:320_000});
      assert.ok(Date.now()>=Date.parse(before.expiresAt)-1000);
      assert.equal(await confirm.count(),0);
      assert.ok(await review.evaluate(node=>node.matches(':focus')));
      assert.ok((await receipt.getByRole('alert').innerText()).includes(copy('This cancellation quote expired. Review cancellation again to see the current fee.')));
      assert.equal(cancellations,0);
      await save(locale,width,'expired');
      const after = await estimate();
      assert.ok(after.id!==before.id);
      console.log(new Date().toISOString(),'PASS released the expired estimate and obtained a fresh one');
    }
    phase = 'one confirmed cancellation';
    await confirm.click();
    await page.locator('[data-status=settled]').first().waitFor({timeout:30_000});
    assert.equal(cancellations,1);
    assert.equal(await confirm.count(),0);
    assert.ok(sameLine(await receipt.innerText()).includes(money(37950)));
    await save(locale,width,'settled');
    console.log('PASS',locale,width,'one confirmation and original-method refund settled');
  }
  phase = 'database reconciliation';
  const {rows:[row]} = await db.query(`
    SELECT count(*)::int records, count(distinct b.idempotency_key)::int attempts
    FROM travel_bookings b
    JOIN mock_payment_intents p ON p.booking_id=b.id
    JOIN mock_supplier_orders o ON o.booking_id=b.id
    JOIN travel_refunds f ON f.booking_id=b.id
    JOIN mock_payment_refunds r ON r.refund_id=f.id AND r.booking_id=f.booking_id
    WHERE b.id=$1 AND b.quote_id=$2 AND b.status='cancelled' AND b.supplier_state='cancelled'
      AND p.status='captured' AND o.status='cancelled' AND p.amount_minor=45450 AND b.total_minor=p.amount_minor
      AND f.beneficiary='original_tender' AND f.status='settled' AND f.amount_minor=37950
      AND r.amount_minor=f.amount_minor AND p.currency=b.currency AND b.currency='USD' AND r.currency=p.currency AND f.currency=p.currency`,
    [tripId,fare.id]);
  assert.deepEqual(row,{records:1,attempts:1});
  assert.deepEqual(pageErrors,[]);
  console.log('PASS one booking, one cancellation, USD 454.50 - 75.00 = 379.50');
  await context.close();
} catch(error) {
  // Never print Playwright traces, fixture identifiers, form values or URLs.
  console.error('FAIL',phase,error.name,'line',error.stack?.match(/cancellation-language\.mjs:(\d+)/)?.[1]);
  process.exitCode = 1;
} finally {
  await browser.close();
  await db.end();
}
