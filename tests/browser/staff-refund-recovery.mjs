import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {orderWorker} from '../../services/api/src/workers/orders.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import {feedbackAlert} from './lib/staff-session.mjs';
// Selectors come from the staff selector contract (PM decision 38; this journey joined it with PM decision 51f).
import * as ui from './lib/staff-selectors.mjs';

export async function refundRecovery({db,support,finance,origin,step,saved}) {
  const api='http://127.0.0.1:'+Number(process.env.DJL_LOCAL_API_PORT);
  async function request(path,body,token,headers={}){
    const r=await fetch(api+'/v1/'+path,{method:body?'POST':'GET',headers:{'Content-Type':'application/json',...(token?{Authorization:'Bearer '+token}:{}),...headers},...(body?{body:JSON.stringify(body)}:{})});
    assert.ok(r.ok,'Fixture request '+path.split('/')[0]+' returned '+r.status);return r.json();
  }
  const token=(await request('session',{alias:'traveler_A',audience:'traveler'})).token;
  // Quotes require explicit travel dates: use the offer's own sample dates (hotels need both).
  const offerId='hotel-refund-outage';
  const {details:{startDate,endDate}}=await request('offers/'+offerId,undefined,token);
  assert.ok(startDate&&endDate,'Offer '+offerId+' has no sample dates');
  const q=await request('quotes',{offerId,startDate,endDate},token);
  const trip=await request('bookings',{quoteId:q.id,acceptedTotalMinor:q.totalMinor,paymentToken:'tok_mock_success'},token,{'Idempotency-Key':randomUUID()});
  const wait=async(check,seconds=8)=>{
    const deadline=Date.now()+seconds*1000;
    do {if(await check()) return;await new Promise(r=>setTimeout(r,250));}while(Date.now()<deadline);
    assert.fail('Expected local reconciliation transition did not occur');
  };
  await wait(async()=> (await request('trips/'+trip.id,undefined,token)).status==='confirmed');
  // Two requests bind to the same booking version. Only one may be approved
  // after settlement of the other request changes the remaining balance.
  await support.goto(origin+'/staff/cases/'+trip.id);await step(support);
  const btn=(p,name)=>p.getByRole('button',{name,exact:true});
  const submit=(p,name)=>p.locator(ui.hooks.form).getByRole('button',{name,exact:true}).click();
  for(const amount of ['12.00','8.00']){
    await btn(support,ui.buttons.requestRefund).click();await support.getByLabel(ui.labels.refundAmount).fill(amount);
    await support.getByLabel(ui.labels.refundReason).fill('supplier_disruption');await submit(support,ui.buttons.requestRefund);
    await support.getByText(ui.messages.refundRequested).waitFor();
    await support.locator(ui.hooks.form).waitFor({state:'detached'});
  }
  const {rows}=await db.query('SELECT id,amount_minor FROM sec_refund_requests WHERE booking_id=$1 ORDER BY amount_minor DESC',[trip.id]);
  assert.equal(rows.length,2);
  await db.query('INSERT INTO mock_booking_faults VALUES ($1,true)',[trip.id]);
  await finance.goto(origin+'/staff/refunds/'+rows[0].id);
  await db.query("UPDATE sec_sessions SET step_at=now()-interval '6 min' WHERE alias='finance'");
  async function approve(){
    await btn(finance,ui.buttons.reviewRefund).click();
    await finance.locator(ui.inForm(ui.hooks.decisionSelect)).selectOption('approve');
    await submit(finance,ui.buttons.reviewRefund);
  }
  // feedbackAlert skips the Next.js route announcer (also role=alert), which would otherwise match at once.
  await approve();await feedbackAlert(finance).waitFor();
  await saved(finance,'step-up-expired');await step(finance);
  await submit(finance,ui.buttons.reviewRefund);await finance.getByText(ui.messages.refundDecision).waitFor();
  await wait(async()=> (await db.query("SELECT 1 FROM travel_outbox WHERE booking_id=$1 AND kind='refund' AND status='review'",[trip.id])).rowCount===1,40);
  await btn(finance,ui.buttons.refreshStatus).click();await finance.getByText(ui.fieldValues.review,{exact:true}).first().waitFor();
  await saved(finance,'refund-worker-review');
  const pending=await request('trips/'+trip.id,undefined,token);
  assert.equal(pending.details.refundStatus,'pending');assert.equal(pending.refundedMinor,0);
  await db.query('UPDATE mock_booking_faults SET refund_outage=false WHERE booking_id=$1',[trip.id]);
  const job=(await db.query("SELECT id FROM travel_outbox WHERE booking_id=$1 AND kind='refund' AND status='review'",[trip.id])).rows[0];
  await orderWorker(db,security,{config:(await import('../../services/api/src/config.mjs')).mockConfig()}).redrive(job.id,new Date());
  await wait(async()=> (await request('trips/'+trip.id,undefined,token)).refundedMinor===1200);
  await finance.goto(origin+'/staff/refunds/'+rows[1].id);await step(finance);await approve();
  await feedbackAlert(finance).filter({hasText:ui.staleRecordFeedback}).waitFor();
  await saved(finance,'stale-refund-denied');
  assert.equal((await db.query('SELECT count(*)::int AS n FROM mock_payment_refunds WHERE booking_id=$1',[trip.id])).rows[0].n,1);
  console.log('PASS expired finance step-up, five retries to review, pending traveler status, audited redrive, one settlement and stale approval denial.');
}
