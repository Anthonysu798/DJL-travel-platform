import assert from 'node:assert/strict';
import test from 'node:test';
import { catalogRoutes } from '../../../services/api/src/routes/catalog.mjs';
import { createDuffelSupplier } from '../../../services/api/src/integrations/travel/duffel.mjs';

const query = { pickup: 'TEST', pickupDate: '2027-02-06', dropoffDate: '2027-02-08', age: '31', residence: 'GB' };
const request = { method: 'GET', path: '/v1/car-rates', now: new Date('2026-12-12T12:00:00Z'), query };
function routes(environment, travel) {
  return catalogRoutes({ config: { environment, providers: { travel: 'duffel' } }, bookings: { providers: { travel } } });
}
test('rental rates use the exact airport or the explicit test location and never expose IDs or booking actions', async () => {
  const bodies = [];
  const travel = createDuffelSupplier({}, {
    mode: 'sandbox', accessToken: 'duffel_test_fixture', baseUrl: 'https://example.invalid',
    fetch: async (url, options) => {
      if (String(url).includes('suggestions')) return Response.json({data: [
        { type: 'city', iata_code: 'YYC', latitude: 50, longitude: 0 },
        { type: 'airport', iata_code: 'YYC', latitude: 51, longitude: -114 },
      ]});
      bodies.push(JSON.parse(options.body).data);
      const rate = { id: 'private', car: { name: 'Compact', max_passengers: 4 }, total_amount: '18.25',
        total_currency: 'CAD', payment_type: 'prepaid', supplier: { name: 'Test supplier' } };
      return Response.json({data: { live_mode: false, rates: [rate, { ...rate, total_amount: '-1' }] }});
    },
  });
  const run = routes('local',travel);
  const result = await run(request);
  assert.deepEqual(result.body, {testLocation:true,items:[{vehicle:'Compact',supplier:'Test supplier',category:'',transmission:'',
    seats:4,currency:'CAD',totalMinor:1825,paymentType:'prepaid'}]});
  assert.equal(bodies[0].pickup_location.geographic_coordinates.latitude,-24.38);
  assert.deepEqual(bodies[0].driver,{age:31,residence_country_code:'GB'});
  const airport = await run({...request,query:{...query,pickup:'YYC'}});
  assert.equal(airport.body.testLocation,false);
  assert.equal(bodies[1].pickup_location.geographic_coordinates.latitude,51);
  assert.deepEqual(bodies[1].pickup_location,bodies[1].dropoff_location);
});
test('refuses unsupported providers, test location outside local, and invalid filters before network calls', async () => {
  const travel = {carRates() {assert.fail('no provider call expected')}};
  await assert.rejects(routes('production',travel)(request),{ code:'INVALID_QUERY' });
  await assert.rejects(routes('local',{})(request),{ code:'NOT_SUPPORTED' });
  for (const bad of [{age:'19'}, {residence:'123'}, {pickup:'XYZ'}, {dropoffDate:query.pickupDate}]) {
    await assert.rejects(routes('local',travel)({...request,query:{...query,...bad}}), {status:400});
  }
});

test('same-day search respects the selected airport clock and refuses unsupported one-way and shifted-time requests', async () => {
  let calls=0;
  const search=routes('local',{ carRates:async()=>{ calls++;return []; } });
  for (const [pickup, instant] of [['LHR','2027-02-06T10:00:00Z'], ['YYZ','2027-02-06T15:00:00Z'],['YVR','2027-07-06T17:00:00Z']]) {
    const day=instant.slice(0,10), back=day.slice(0,8)+'08';
    const input={...request, query:{ ...query,pickup,pickupDate:day,dropoffDate:back },now:new Date(instant)};
    await assert.rejects(search(input),{ code:'INVALID_DATES' });
    assert.equal((await search({...input,now:new Date(+input.now-1)})).status,200);
  }
  for (const change of [{dropoff:'LHR'},{pickupTime:'08:30'},{dropoffTime:'17:45'}]) {
    await assert.rejects(search({...request,query:{...query,...change}}),{code:'INVALID_QUERY'});
  }
  assert.equal(calls,3);
});

test('only the matching local supplier profile may publish a reservable handle', async () => {
  const stubs = { carRates:async()=>[{providerRate:'rae_synthetic',paymentType:'postpaid',totalMinor:4100,currency:'GBP'}],
    rentals:{quote(){},reserve(){},lookup(){},cancel(){}} };
  const settings = {environment:'local',providers:{travel:'duffel',payments:'stripe'},
    providerSettings:{payments:{DJL_STRIPE_PUBLISHABLE_KEY:'pk_test_x'}}};
  for (const enabled of [false,true]) {
    const config=enabled?settings:{...settings,providers:{...settings.providers,payments:'mock'}};
    const database={async query(sql,args) {
      assert.ok(enabled);
      if(sql.includes('DELETE'))return {rows:[]};
      assert.equal(args[2].toISOString(),'2027-02-06T15:00:00.000Z');
      return {rows:[{provider_rate:'rae_synthetic',id:'local'}]};
    }};
    const search=catalogRoutes({config,bookings:{providers:{travel:stubs}},database});
    const result=await search({...request,query:{...query,pickup:'YYZ'},now:new Date('2027-02-06T14:55:00Z')});
    assert.equal(result.body.items[0].rateKey,enabled?'local':undefined);
    assert.equal(JSON.stringify(result.body).includes('rae_synthetic'),false);
  }
});
