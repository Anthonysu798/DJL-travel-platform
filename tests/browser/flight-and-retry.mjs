import {chromium} from 'playwright-core';
import {existsSync} from 'node:fs';
import {basename,join} from 'node:path';
import {createOutput} from './lib/output.mjs';
import {travelPlan} from './lib/dates.mjs';
import {randomUUID} from 'node:crypto';
import assert from 'node:assert/strict';
import {mockConfig} from '../../services/api/src/config.mjs';
import {openDatabase} from '../../services/api/src/db.mjs';
import {acceptWebhook,webhookSignature} from '../../services/api/src/workers/inbox.mjs';
const config=mockConfig(),db=openDatabase(config.databaseUrl);
assert.ok(process.env.DJL_CLEAN_UI==='1' && new URL(config.databaseUrl).port!=='55439');
const origin='http://127.0.0.1:'+Number(process.env.DJL_LOCAL_WEB_PORT);
// Dates relative to today (lib/dates.mjs); the invalid return is always the day before departure.
const {stay,shortStay,flight}=travelPlan();
// Disposable output by default. When the clean-check publishes a batch (DJL_QA_PUBLISH=1 and
// DJL_QA_OUTPUT=docs/qa/screenshots/staff_web/<batch>) keep the evidence layout desktop_web/<batch>.
const base=createOutput();
const captureRoot=base.publishing
  ?createOutput({env:{...process.env,DJL_QA_OUTPUT:join(base.root,'../../desktop_web',basename(base.root))}}).dir()
  :base.dir('desktop_web','flight-and-retry');
const browser=await chromium.launch({executablePath:process.env.DJL_CHROME||['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome','/usr/bin/google-chrome','/usr/bin/chromium'].find(existsSync)});
try {
  const ctx=await browser.newContext({viewport:{width:1440,height:900},reducedMotion:'reduce'});
  const p=await ctx.newPage();const button=n=>p.getByRole('button',{name:n});
  await p.goto(origin+'/account');await p.locator('select[name=profile]').selectOption('traveler_B');await button(/^Sign in$/).click();
  await button('Sign out').waitFor();
  // Deliberately deny the illustrated image request to observe the running fallback.
  await p.route('**/images/harbour-house.webp',route=>route.abort('failed'));
  await p.goto(origin+'/hotels/hotel-nonrefundable?startDate='+stay.startDate+'&endDate='+stay.endDate+'&guests=2');
  await p.getByText('Photo unavailable',{exact:true}).waitFor();
  await p.screenshot({path:join(captureRoot,'image-unavailable.png')});
  await p.goto(origin+'/flights?origin=JFK&destination=BZE&startDate='+flight.startDate+'&endDate='+flight.endDate+'&journey=round-trip');
  await p.getByRole('region',{name:'Flight search'}).getByLabel('Return',{exact:true}).fill(flight.returnBeforeDeparture);await button('Search flights').click();
  await p.getByRole('alert').filter({hasText:'return date after departure'}).waitFor();
  await p.goto(origin+'/checkout?offer=flight-overnight&kind=flights&origin=YYZ&destination=BZE&startDate='+flight.startDate+'&endDate='+flight.endDate+'&guests=2');
  const quoting=p.waitForResponse(r=>new URL(r.url()).pathname==='/backend/v1/quotes' && r.ok());
  await button('Check final price').click();const quote=await (await quoting).json();
  await db.query("UPDATE travel_quotes SET expires_at=now()-interval '1 second' WHERE id=$1 AND owner_id='traveler_B'",[quote.id]);
  await p.getByRole('checkbox').check();await button(/^Pay USD/).click();
  await p.getByRole('alert').filter({hasText:'quote expired'}).waitFor();
  await p.screenshot({path:join(captureRoot,'expired-flight-quote.png')});await button('Check again').click();
  await p.getByRole('heading',{name:'Review final price'}).waitFor();
  assert.equal(await p.getByRole('checkbox').isChecked(),false);
  assert.equal((await db.query('SELECT 1 FROM travel_bookings WHERE quote_id=$1',[quote.id])).rowCount,0);
  await db.query("INSERT INTO mock_response_loss VALUES('traveler_B',now()+interval '10 minutes')");
  await p.goto(origin+'/checkout?offer=hotel-timeout&kind=hotels&startDate='+shortStay.startDate+'&endDate='+shortStay.endDate+'&guests=1');
  await button('Check final price').click();await p.getByRole('checkbox').check();await button(/^Pay USD/).click();
  await p.getByRole('alert').filter({hasText:/could not be reached/i}).waitFor();await p.screenshot({path:join(captureRoot,'lost-purchase-response.png')});
  await p.reload();await p.getByText(/checkout may already have reached us/).waitFor();await p.screenshot({path:join(captureRoot,'restored-checkout.png')});
  await p.getByRole('checkbox').check();await button(/^Pay USD/).click();await p.waitForURL('**/trips/*');
  const id=new URL(p.url()).pathname.split('/').pop();
  const now=new Date(),body={id:randomUUID(),bookingId:id,kind:'booking_updated',occurredAt:now.toISOString()};
  const raw=Buffer.from(JSON.stringify(body));const event={source:'travel',secret:config.webhookSecret,signature:webhookSignature(config.webhookSecret,'travel',raw),body,raw,now};
  assert.equal((await acceptWebhook(db,event)).duplicate,false);assert.equal((await acceptWebhook(db,event)).duplicate,true);
  await p.getByText('Confirmed',{exact:true}).waitFor();
  const r=await db.query("SELECT (SELECT count(*) FROM mock_supplier_orders WHERE booking_id=$1)::int n,(SELECT count(*) FROM mock_payment_intents WHERE booking_id=$1 AND status='captured')::int c",[id]);
  assert.deepEqual(r.rows[0],{n:1,c:1});
  console.log('PASS broken image fallback, invalid return, expired flight quote and fresh consent, lost checkout response and browser reload, repeated callback and a single captured confirmed order.');
}finally{await browser.close();await db.end();}
