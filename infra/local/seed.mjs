// Populate representative queues through the same domain services used by the API.
import { createHmac } from 'node:crypto';
import { mockConfig } from '../../services/api/src/config.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { bookingsService } from '../../services/api/src/modules/bookings/service.mjs';
import { getOffer } from '../../services/api/src/integrations/travel/mock.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { PAYMENT_METHOD_FIELD, recordHistory } from '../../services/api/src/modules/bookings/store.mjs';
const config=mockConfig(), db=openDatabase(config.databaseUrl);
const bookings=bookingsService(db,security,config);
const worker=orderWorker(db,security,{config});
const fixtureToken='tok_mock_success';
// A packaged demonstration is resumable. Only deliberate fixture setup
// should create another risk hold when a previous one has aged out.
const preserveFixtures=process.argv.includes('--preserve-fixtures');
const purchaseFixture=async(owner,offerId,key)=>{
  // Quotes always carry explicit travel dates; the fixtures use each offer's own sample dates.
  const {startDate,endDate}=getOffer(offerId,{},{now:config.now()}).details;
  const q=await bookings.quote(owner,{offerId,startDate,...(endDate?{endDate}:{})},config.now());
  const trip=await bookings.purchase(owner,{quoteId:q.id,paymentToken:fixtureToken,acceptedTotalMinor:q.totalMinor,passengerName:'Synthetic Guest',contactEmail:'fixture@example.invalid'},key,config.now());
  return trip.id;
};
// The risk_hold fixture must be releasable to ticketed/captured. A hold seeded before checkout verified payment methods
// carries no stored verified method, so a release would end in recovery (PAYMENT_METHOD_UNVERIFIED). Re-seeding repairs
// such a hold: the payment provider verifies the fixture token for this booking and amount (read-only, nothing held),
// then the method is stored encrypted exactly as checkout stores it. A hold whose quote has expired can never be
// released into fulfilment (resolveRisk moves it to recovery with QUOTE_EXPIRED_AFTER_REVIEW), so it is replaced by a
// fresh hold, as is a risk_hold fixture already released into recovery for either reason. A fresh hold is releasable
// until its quote expires (15 minutes after seeding). A hold that has its method and a current quote, or a released and
// ticketed fixture, is left alone.
const replaceAfter=['PAYMENT_METHOD_UNVERIFIED','QUOTE_EXPIRED_AFTER_REVIEW'];
async function repairRiskHold(id){
  const {rows:[booking]}=await lock.query(`SELECT b.id,b.status,b.total_minor,b.currency,b.traveler_fields,b.version,q.expires_at AS quote_expires_at
    FROM travel_bookings b JOIN travel_quotes q ON q.id=b.quote_id WHERE b.id=$1`,[id]);
  if(!booking) return 'missing';
  if(booking.status==='held'){
    if(booking.quote_expires_at<=config.now()) return 'replace';
    if(booking.traveler_fields?.[PAYMENT_METHOD_FIELD]) return 'ok';
    const check=await bookings.providers.payments.verifyPaymentMethod({paymentMethodRef:fixtureToken,bookingId:booking.id,amountMinor:booking.total_minor,currency:booking.currency},{now:config.now()});
    if(check?.status!=='usable') throw new Error('The synthetic payment provider did not verify the fixture method.');
    const envelope=await security.encryptField({recordId:booking.id,field:PAYMENT_METHOD_FIELD,value:check.methodRef??fixtureToken});
    await lock.query('BEGIN');
    try {
      const updated=await lock.query(`UPDATE travel_bookings SET traveler_fields=COALESCE(traveler_fields,'{}'::jsonb)||jsonb_build_object($2::text,$3::jsonb)
        WHERE id=$1 AND status='held' AND NOT COALESCE(traveler_fields ? $2::text,false) RETURNING id,status`,[booking.id,PAYMENT_METHOD_FIELD,JSON.stringify(envelope)]);
      if(updated.rowCount) await recordHistory(lock,updated.rows[0],'FIXTURE_PAYMENT_METHOD_VERIFIED',config.now());
      await lock.query('COMMIT');
    } catch(error) { await lock.query('ROLLBACK'); throw error; }
    return 'repaired';
  }
  const unreleasable=await lock.query('SELECT 1 FROM travel_booking_history WHERE booking_id=$1 AND event_code=ANY($2::text[])',[booking.id,replaceAfter]);
  return booking.status==='recovery_required'&&unreleasable.rowCount?'replace':'ok';
}
const lock=await db.connect();
try {
  await lock.query("SELECT pg_advisory_lock(hashtext('djl_fixture_seed_v1'))");
  await lock.query('CREATE TABLE IF NOT EXISTS local_demo_fixtures(name text PRIMARY KEY,booking_id uuid NOT NULL UNIQUE REFERENCES travel_bookings(id))');
  // Recover a previous seed interruption after purchase but before recording its fixture: the purchase key replays.
  const keyed=async(owner,key)=>{
    const digest=createHmac('sha256',config.idempotencyKey).update('key:'+key).digest('hex');
    return (await lock.query('SELECT id FROM travel_bookings WHERE owner_id=$1 AND idempotency_key=$2',[owner,digest])).rows[0]?.id;
  };
  for(const [name,owner,offerId] of [['assigned_contact','traveler_A','hotel-refund'],['risk_hold','traveler_A','flight-risk'],['other_team','traveler_B','hotel-refund']]) {
    const recorded=(await lock.query('SELECT booking_id FROM local_demo_fixtures WHERE name=$1',[name])).rows[0];
    if(recorded) {
      if(preserveFixtures||name!=='risk_hold') continue;
      const outcome=await repairRiskHold(recorded.booking_id);
      if(outcome==='repaired') console.log('Repaired the risk_hold fixture: stored its verified synthetic payment method.');
      if(outcome!=='replace') continue;
      // A fresh hold under a new purchase key; the replaced booking keeps its history (an expired hold stays held and
      // releases into recovery, as any hold past its quote does).
      // Skip replacement keys already used by an earlier replacement that has since been consumed; reuse one that is
      // still held (an interrupted earlier re-seed).
      let id;
      for(let generation=2;!id;generation++) {
        const key='demo-fixture-v1-'+name+'-r'+generation;
        const previous=await keyed(owner,key);
        if(!previous) id=await purchaseFixture(owner,offerId,key);
        else if(previous!==recorded.booking_id&&await repairRiskHold(previous)!=='replace'
          &&(await lock.query("SELECT 1 FROM travel_bookings WHERE id=$1 AND status='held'",[previous])).rowCount) id=previous;
      }
      await lock.query('UPDATE local_demo_fixtures SET booking_id=$2 WHERE name=$1',[name,id]);
      console.log('Replaced the risk_hold fixture with a fresh hold that has a verified synthetic payment method.');
      continue;
    }
    const key='demo-fixture-v1-'+name;
    const id=(await keyed(owner,key)) ?? await purchaseFixture(owner,offerId,key);
    await lock.query('INSERT INTO local_demo_fixtures VALUES ($1,$2)',[name,id]);
    if(name==='risk_hold'&&await repairRiskHold(id)==='repaired') console.log('Repaired the risk_hold fixture: stored its verified synthetic payment method.');
  }
  for(let i=0;i<8&&await worker.runOnce(config.now());i++){}
  console.log('Synthetic assigned case, risk hold and second-team case are seeded.');
} finally {
  await lock.query("SELECT pg_advisory_unlock(hashtext('djl_fixture_seed_v1'))");
  lock.release();await db.end();
}
