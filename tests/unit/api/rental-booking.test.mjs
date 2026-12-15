import assert from 'node:assert/strict';
import test from 'node:test';
import { finalRentalQuote, rentalResult } from '../../../services/api/src/integrations/travel/duffel-rentals.mjs';
import { toMinor } from '../../../services/api/src/integrations/travel/duffel.mjs';
import { rentalDriver } from '../../../services/api/src/modules/rentals/service.mjs';

const search = { pickupDate: '2027-02-06', dropoffDate: '2027-02-08', age: 30, residence: 'CA' };
const rate = { search, provider_rate: 'rae_Test' };
const fixture = {
  id: 'qut_Test', rate_id: rate.provider_rate, live_mode: false, payment_type: 'postpaid',
  pickup_date: search.pickupDate, dropoff_date: search.dropoffDate, pickup_time: '10:00', dropoff_time: '10:00',
  car: { name: 'Test car', max_passengers: 5 }, supplier: { name: 'Test drive' },
  pickup_location: { name: 'Test destination' }, dropoff_location: { name: 'Test destination' },
  total_currency: 'GBP', total_amount: '101.34', base_currency: 'GBP', base_amount: '95.22',
  conditions: [{ title: 'Cancellation Policy', text: 'Free cancellation.' }], mileage: { type: 'unlimited' },
};

test('a postpaid quote preserves the final price and only offers unconditional free cancellation', () => {
  const { summary } = finalRentalQuote(fixture,rate,toMinor);
  assert.equal(summary.totalMinor,10134);
  assert.equal(summary.freeCancellation,true);
  assert.equal(summary.currency,'GBP');
  assert.equal(JSON.stringify(summary).includes('qut_'),false);
  const conditional = { ...fixture, conditions:[{title:'Cancellation Policy',text:'Free cancellation up to 24 hours before pickup.'}] };
  assert.equal(finalRentalQuote(conditional,rate,toMinor).summary.freeCancellation,false);
  for (const change of [{payment_type:'prepaid'},{payment_type:'guarantee'},{live_mode:true},{rate_id:'rae_Other'},{total_amount:'-1'},{pickup_date:'2027-02-07'}]) {
    assert.throws(()=>finalRentalQuote({...fixture,...change},rate,toMinor));
  }
});

test('the driver age at pickup matches the searched age including the birthday boundary', () => {
  const driver={givenName:'Taylor',familyName:'Example',bornOn:'1997-02-06',email:'taylor@example.com',phone:'+14165550100'};
  assert.equal(rentalDriver(driver,search).given_name,'Taylor');
  for(const change of [{bornOn:'1997-02-07'},{phone:'123'},{email:'bad'},{payment:'card'}]) {
    assert.throws(()=>rentalDriver({...driver,...change},search));
  }
});

test('foreign, mismatched or ambiguous supplier responses never confirm a reservation',()=>{
  const response={id:'boo_Test', quote_id:fixture.id,live_mode:false,payment_type:'postpaid',metadata:{djl_booking_id:'match'},status:'confirmed'};
  assert.equal(rentalResult(response,'match',fixture.id).status,'confirmed');
  for(const change of [{metadata:{}},{quote_id:'qut_other'},{live_mode:true},{payment_type:'prepaid'}]){
    assert.throws(()=>rentalResult({...response,...change},'match',fixture.id),{code:'OUTCOME_UNKNOWN'});
  }
});

// RC-24H.H10. Exercise the edges even if an adapter is replaced.
test('an incomplete or contradictory quote cannot imply a usable return counter or free cancellation', () => {
  for (const change of [
    {dropoff_location:null}, {dropoff_location:{name:'   '}},
    {dropoff_location:{name:'Other counter'}}, {pickup_time:'09:00'},
    {dropoff_time:'23:00'}, {car:{name:' ',max_passengers:5}},
    {conditions:[]}, {base_amount:'-1'}, {supplier:{name:'   '}},
    {conditions:[{title:'Policy',text:''}]},
  ]) {
    assert.throws(()=> finalRentalQuote({...fixture,...change},rate,toMinor));
  }
  const contradictory = [...fixture.conditions, {title:'Cancellation Policy',text:'Penalty applies.'}];
  assert.equal(finalRentalQuote({...fixture,conditions:contradictory},rate,toMinor).summary.freeCancellation,false);
  const {summary}=finalRentalQuote(fixture,rate,toMinor);
  assert.equal(summary.terms.some(v=>/undefined|null/.test(v)),false);
  assert.ok(summary.terms.includes('Return · Test destination'));
});

test('a cancellation reply or lookup cannot replace the original supplier reservation', async()=>{
  const { rentalOperations } = await import('../../../services/api/src/integrations/travel/duffel-rentals.mjs');
  const row={id:'test',provider_booking:'boo_First',provider_quote:fixture.id,quote:{freeCancellation:true}};
  const reply={id:'boo_Other',quote_id:fixture.id,metadata:{djl_booking_id:'test'},live_mode:false,payment_type:'postpaid',status:'cancelled'};
  const ops=rentalOperations({mode:'sandbox',call:async()=>({data:reply})});
  for(const op of ['cancel','lookup']) await assert.rejects(ops[op](row),{code:'OUTCOME_UNKNOWN'});
});

test('only positive, identified postpaid rates can acquire a new opaque handle', async()=>{
  const { publishRates }=await import('../../../services/api/src/modules/rentals/service.mjs');
  const handles = [];
  const db = { async query(sql,values) {
    if (/DELETE FROM rental_rates/.test(sql)) return {rows:[]};
    handles.push(...values[0]);
    return {rows:values[0].map((provider_rate,i)=>({id:'local-'+i,provider_rate}))};
  } };
  const items=['prepaid','guarantee','postpaid','postpaid','postpaid'].map((paymentType,i)=>({
    paymentType,providerRate:'rae_'+i,rateKey:'supplied-key',currency:'GBP',vehicle:'Test',totalMinor:123,
  }));
  items[3].totalMinor=0;
  items[4].providerRate='wrong shape';
  const denied=await publishRates(db,items,search,new Date());
  assert.deepEqual(handles,[]);
  assert.equal(denied.some(r=>'rateKey' in r || 'providerRate' in r),false);
  const rates=await publishRates(db,items,search,new Date(),{counterRentals:true});
  assert.deepEqual(handles,['rae_2']);
  assert.deepEqual(rates.map(r=>r.rateKey),[undefined,undefined,'local-0',undefined,undefined]);
  assert.equal(JSON.stringify(rates).includes('providerRate'),false);
  const readOnly=await publishRates(db,[{...items[0],providerRate:null}],search,new Date());
  assert.equal('rateKey' in readOnly[0],false);
  assert.equal('providerRate' in readOnly[0],false);
});
