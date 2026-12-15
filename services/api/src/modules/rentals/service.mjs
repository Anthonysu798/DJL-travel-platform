import { createHmac, randomUUID } from 'node:crypto';
import { ServiceError, unavailable } from '../../errors.mjs';
import { cleanEmail } from '../bookings/validation.mjs';
import { parseTravelers, parseContactPhone } from '../bookings/traveler-details.mjs';
import { providerCall } from '../providers.mjs';
import { recordId, strictFields } from '../../validation/schema.mjs';

const invalid = message => new ServiceError('INVALID_TRAVELER',400,message);
const conflict = () => new ServiceError('IDEMPOTENCY_CONFLICT',409,'Reservation details changed. Search again.');
export function rentalDriver(body,quote) {
  strictFields(body,['givenName','familyName','bornOn','email','phone']);
  const {givenName,familyName,bornOn,email,phone}=body;
  const [driver]=parseTravelers([{givenName,familyName,bornOn}]);
  const contact=cleanEmail(email), number=parseContactPhone(phone);
  if (!driver.bornOn || !contact || !number) throw invalid('Enter driver details, email and international phone number.');
  const date=quote.pickupDate;
  const age=Number(date.slice(0,4))-Number(bornOn.slice(0,4))-(date.slice(5)<bornOn.slice(5)?1:0);
  if (age!==quote.age) throw invalid('The date of birth must match the driver age at pick-up.');
  return {given_name:driver.givenName,family_name:driver.familyName,date_of_birth:bornOn,email:contact,phone_number:number};
}

// Persist opaque handles only for supported rates. Never expose supplier IDs to the clients.
export async function publishRates(db,items,search,now,{counterRentals=false,pickupAt=null}={}) {
  const expires = new Date(Math.min(+now+10*60000, pickupAt ? +pickupAt : Infinity));
  const eligible = r => counterRentals && expires > now && r.paymentType==='postpaid' &&
    Number.isSafeInteger(r.totalMinor) && r.totalMinor>0 && /^[A-Z]{3}$/.test(r.currency) &&
    typeof r.providerRate==='string' && /^rae_[a-zA-Z0-9]+$/.test(r.providerRate);
  // Rate handles are issued only here. Do not forward a handle supplied by
  // an adapter or attach a valid handle to an ineligible row with the same ID.
  const bookable=[...new Set(items.filter(eligible).map(r=>r.providerRate))];
  const expose = (item, ids) => {
    const {providerRate,rateKey:ignored,...rate}=item;
    const rateKey = eligible(item) && ids?.get(providerRate);
    return rateKey ? {...rate,rateKey} : rate;
  };
  if (!bookable.length) return items.map(item=>expose(item));
  await db.query('DELETE FROM rental_rates WHERE expires_at <= $1',[now]);
  const {rows}=await db.query(`INSERT INTO rental_rates (id,provider_rate,search,expires_at)
    SELECT gen_random_uuid(),ref,$2::jsonb,$3 FROM unnest($1::text[]) AS ref
    ON CONFLICT(provider_rate) DO UPDATE SET provider_rate=excluded.provider_rate
    WHERE rental_rates.search=excluded.search RETURNING id,provider_rate`,
    [bookable,search,expires]);
  const ids=new Map(rows.map(row=>[row.provider_rate,row.id]));
  return items.map(item=>expose(item,ids));
}

export function rentalService(db,security,config,adapter) {
  const byId=async(owner,id)=>{
    const {rows:[row]}=await db.query('SELECT * FROM rental_reservations WHERE id=$1 AND owner_id=$2',[recordId(id),owner]);
    if (!row) throw unavailable();
    return row;
  };
  const present=async row=>({
    ...row.quote,id:row.id,status:row.status,expiresAt:row.expires_at.toISOString(),
    ...(row.confirmation?{confirmation:row.confirmation}:{}),
    ...(row.confirmed_at?{confirmedAt:row.confirmed_at.toISOString()}:{}),
    ...(row.driver_name?{driverName:await security.decryptField({recordId:row.id,field:'passengerName',envelope:row.driver_name})}:{}),
  });
  async function settle(row,action) {
    let result;
    let refused=false;
    try {result=await providerCall('travel',action);}
    catch (error) {
      // An ambiguous mutation is never sent a second time. Read the supplier by metadata on the next list.
      if (error.disposition!=='definitive' || error.status>=500) return row;
      refused=true;
      result={status:row.status==='cancelling'?'confirmed':'failed'};
    }
    if (!refused && (!result || !/^boo_[a-zA-Z0-9]+$/.test(result.ref) ||
        (row.provider_booking && result.ref!==row.provider_booking) ||
        !['failed','pending','confirmed','cancelled'].includes(result.status) ||
        (row.status==='cancelling' && result.status!=='cancelled'))) return row;
    const {rows:[current]}=await db.query(`UPDATE rental_reservations SET status=$3, provider_booking=coalesce($4,provider_booking),
      confirmation=coalesce($5,confirmation),confirmed_at=coalesce($6,confirmed_at)
      WHERE id=$1 AND status=$2 RETURNING *`,[row.id,row.status,result.status,result.ref,result.confirmation,result.confirmedAt]);
    return current ?? byId(row.owner_id,row.id);
  }
  return {
    async quote(owner,id,now){
      const {rows:[rate]}=await db.query('SELECT * FROM rental_rates WHERE id=$1 AND expires_at>$2',[recordId(id),now]);
      if (!rate) throw unavailable();
      const {providerQuote,summary}=await providerCall('travel',()=>adapter.quote(rate));
      const {rows:[row]}=await db.query(`INSERT INTO rental_reservations(id,owner_id,rate_id,provider_quote,quote,expires_at)
        VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT(owner_id,rate_id) DO UPDATE SET rate_id=excluded.rate_id RETURNING *`,
        [randomUUID(),owner,id,providerQuote,summary,rate.expires_at]);
      return present(row);
    },
    async reserve(owner,body,now){
      const row=await byId(owner,body.quoteId);
      if (body.acceptedTotalMinor!==row.quote.totalMinor || body.currency!==row.quote.currency) throw conflict();
      const driver=rentalDriver(body.driver,row.quote);
      const hash=createHmac('sha256',config.idempotencyKey).update(JSON.stringify([owner,row.id,driver])).digest('hex');
      const encrypted=await security.encryptField({recordId:row.id,field:'passengerName',value:driver.given_name+' '+driver.family_name});
      const {rows:[claim]}=await db.query(`UPDATE rental_reservations SET request_hash=$3, driver_name=$4,status='pending'
        WHERE id=$1 AND owner_id=$2 AND status='quoted' AND expires_at>$5 RETURNING *`,[row.id,owner,hash,encrypted,now]);
      if (!claim){
        const existing=await byId(owner,row.id);
        if (existing.status==='quoted') throw new ServiceError('QUOTE_EXPIRED',409,'Search again for a current quote.');
        if (existing.request_hash!==hash) throw conflict();
        return present(existing);
      }
      return present(await settle(claim,()=>adapter.reserve(claim,driver)));
    },
    async list(owner){
      const {rows}=await db.query(`SELECT * FROM rental_reservations WHERE owner_id=$1 AND status<>'quoted'
        ORDER BY created_at DESC LIMIT 50`,[owner]);
      const items=[];
      for(let row of rows){
        if (['pending','cancelling'].includes(row.status)){
          try { const result=await adapter.lookup(row); if (result) row=await settle(row,async()=>result); } catch { /* keep pending */ }
        }
        items.push(await present(row));
      }
      return {items};
    },
    async cancel(owner,id){
      const row=await byId(owner,id);
      if (!row.quote.freeCancellation) throw new ServiceError('NOT_CANCELLABLE',409,'Free cancellation is unavailable.');
      const {rows:[claim]}=await db.query(`UPDATE rental_reservations SET status='cancelling'
        WHERE id=$1 AND owner_id=$2 AND status='confirmed' RETURNING *`,[row.id,owner]);
      return present(claim?await settle(claim,()=>adapter.cancel(claim)):await byId(owner,id));
    },
  };
}
