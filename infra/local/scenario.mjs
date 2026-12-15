// Fixture-only operations for UI drills. Invoke via scenario.py so configuration stays local.
import { randomUUID } from 'node:crypto';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase, transaction } from '../../services/api/src/db.mjs';
import { writeAudit } from '../../services/api/src/security/index.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { acceptWebhook, webhookSignature } from '../../services/api/src/workers/inbox.mjs';
const config=mockConfig(), db=openDatabase(config.databaseUrl);
const [action,id]=process.argv.slice(2);
const now=config.now();
try {
  if(action==='arm-response-loss' && ['traveler_A','traveler_B'].includes(id)){
    await db.query("INSERT INTO mock_response_loss VALUES ($1,$2::timestamptz+interval '10 minutes') ON CONFLICT(owner_id) DO UPDATE SET expires_at=excluded.expires_at",[id,now]);
    console.log('Armed one synthetic Old Port Lodge response loss for ten minutes.');
  } else if(action==='idle-staff-session' && ['support','support_peer','manager','finance','risk_analyst','admin_A','admin_B','auditor'].includes(id)){
    const expired=await transaction(db,async c=>{
      const result=await c.query(`UPDATE sec_sessions SET last_seen=$2::timestamptz-interval '16 minutes'
      WHERE digest=(SELECT digest FROM sec_sessions WHERE alias=$1 AND audience='staff' ORDER BY last_seen DESC LIMIT 1)`,[id,now]);
      if(result.rowCount) await writeAudit(c,{actorId:'local_operator',role:'service',action:'fixture_session_idle',objectId:id,reasonCode:'synthetic_drill',outcome:'allow',now});
      return result;
    });
    if(!expired.rowCount)throw new Error('No eligible synthetic staff session.');
    console.log('Advanced the latest synthetic staff session beyond its idle deadline.');
  } else if(action==='supersede-refund' && /^[0-9a-f-]{36}$/i.test(id)){
    const changed=await transaction(db,async c=>{
      const result=await c.query(`UPDATE sec_refund_requests SET amount_minor=amount_minor-1,version=version+1
      WHERE id=$1 AND status='pending' AND amount_minor>1 RETURNING version,amount_minor,currency,booking_id`,[id]);
      if(result.rowCount){
        const r=result.rows[0];
        await writeAudit(c,{actorId:'local_operator',role:'service',action:'fixture_supersede_refund',objectId:id,reasonCode:'synthetic_drill',outcome:'allow',now,details:{version:r.version,amountMinor:r.amount_minor,currency:r.currency,bookingId:r.booking_id}});
      }
      return result;
    });
    if(!changed.rowCount)throw new Error('No eligible pending synthetic request.');
    console.log('Changed amount and version on the pending synthetic request.');
  } else {
  if(!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id||'')) throw new Error('Supply an opaque synthetic trip UUID.');
  const booking=(await db.query('SELECT id,quote_id,scenario,status FROM travel_bookings WHERE id=$1',[id])).rows[0];
  if(!booking) throw new Error('No synthetic fixture matches that trip.');
  const record=(c,code)=>writeAudit(c,{actorId:'local_operator',role:'service',action:code,objectId:id,reasonCode:'synthetic_drill',outcome:'allow',now});
  if(action==='repeat-callback'){
    const body={id:'fixture-'+randomUUID(),bookingId:id,kind:'booking_updated',occurredAt:now.toISOString()};
    const raw=Buffer.from(JSON.stringify(body)),source='travel',secret=config.webhookSecret;
    const event={source,secret,raw,signature:webhookSignature(secret,source,raw),body,now};
    const first=await acceptWebhook(db,event),repeat=await acceptWebhook(db,event);
    if(first.duplicate||!repeat.duplicate) throw new Error('Unexpected inbox deduplication outcome');
    await record(db,'fixture_repeat_callback');
  } else if(action==='expire-held-quote' && booking.status==='held'){
    await transaction(db,async c=>{
      await c.query("UPDATE travel_quotes SET expires_at=$2::timestamptz - INTERVAL '1 second' WHERE id=$1",[booking.quote_id,now]);
      await record(c,'fixture_expire_hold');
    });
  } else if(['refund-outage','restore-refunds'].includes(action) && booking.scenario==='refund_processor_unavailable'){
    // Per-booking dependency override, isolated from other concurrent UI journeys.
    await transaction(db,async c=>{
      await c.query('INSERT INTO mock_booking_faults(booking_id,refund_outage) VALUES($1,$2) ON CONFLICT(booking_id) DO UPDATE SET refund_outage=excluded.refund_outage',[booking.id,action==='refund-outage']);
      await record(c,action==='refund-outage'?'fixture_refund_outage':'fixture_restore_refunds');
    });
    if(action==='restore-refunds') {
      const {rows}=await db.query("SELECT id FROM travel_outbox WHERE booking_id=$1 AND status='review' AND kind='refund'",[id]);
      for(const r of rows) await orderWorker(db,security,{config}).redrive(r.id,now);
    }
  } else throw new Error('Fixture action is unavailable for this booking state.');
  console.log('Completed '+action+' on the synthetic fixture.');
  }
} catch(e) { console.error(e.status?'Fixture operation unavailable.':e.message);process.exitCode=1; }
finally {await db.end();}
