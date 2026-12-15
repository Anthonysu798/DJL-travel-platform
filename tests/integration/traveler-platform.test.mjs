// node --test tests/integration/traveler-platform.test.mjs
// PostgreSQL 16+ on PATH. A fresh private Unix socket, never DATABASE_URL.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtempSync, rmSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { randomBytes, randomUUID } from 'node:crypto';
import { openDatabase } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { createEnvLocalKeyProvider } from '../../services/api/src/integrations/keys/env-local.mjs';
import { platformRoutes } from '../../services/api/src/routes/platform.mjs';
import { checkFareWatch, expirePlatformRows } from '../../services/api/src/modules/platform/worker.mjs';

const now = new Date('2027-01-02T12:00:00Z');
const hour = 3600_000;
const root = mkdtempSync('/tmp/djl-platform-');
const data = root + '/data';
const run = (cmd, ...args) => execFileSync(cmd, args, { env: { PATH: process.env.PATH, LC_ALL: 'C' }, stdio: 'pipe' });
let db, route, alice, bob, staff, started;
async function session(alias, method = 'synthetic_traveler') {
  const { rows: [person] } = await db.query('SELECT * FROM sec_people WHERE alias=$1', [alias]);
  return { authorization: 'Bearer ' + await security.openSession(db, person, method, now) };
}
before(async () => {
  run('initdb', '-D', data, '-U', 'localtester', '--no-sync', '-E', 'UTF8', '--auth-local=trust', '--auth-host=reject');
  run('pg_ctl', '-D', data, '-l', root + '/postgres.log', '-o', `-h '' -k ${root} -p 55376`, '-w', 'start');
  started = true;
  db = openDatabase(`postgresql://localtester@localhost:55376/postgres?host=${encodeURIComponent(root)}`);
  await migrate(db);
  await migrate(db);
  await db.query("INSERT INTO destinations(id,active) VALUES ('toronto',true) ON CONFLICT DO NOTHING");
  security.useKeyProvider(createEnvLocalKeyProvider({ env: { DJL_LOCAL_MODE: 'synthetic', DJL_MOCK_KEY: randomBytes(32).toString('hex') } }));
  route = platformRoutes({ database: db, config: { environment: 'local', platformEnabled: true }, security });
  alice = await session('traveler_A');
  bob = await session('traveler_B');
  staff = await session('support', 'staff_passkey');
});
after(async () => {
  await db?.end();
  if (started) run('pg_ctl', '-D', data, '-m', 'fast', '-w', 'stop');
  rmSync(root, { recursive: true, force: true });
});

async function call(headers, method, path, body = {}, query = {}, at = now) {
  const result = await route({ request: { headers }, method, path: '/v1/' + path, body, query, now: at });
  assert.ok(result && result.status >= 200 && result.status < 300);
  return JSON.parse(JSON.stringify(result.body));
}
const guest = async () => ({ 'x-djl-guest': (await call({}, 'POST', 'guest-sessions')).token });

test('guest and account scopes, explicit merge, single use, replay and expiry', async () => {
  const a = await guest(), b = await guest();
  const { rows: [destination] } = await db.query('SELECT id FROM destinations WHERE active LIMIT 1');
  assert.ok(destination, 'seed an active destination');
  const item = 'favorites/travel/destination/' + destination.id;
  await assert.rejects(call({}, 'GET', 'favorites'), { status: 401 });
  await assert.rejects(call({ ...a, ...staff }, 'GET', 'favorites'), { status: 401 });
  await assert.rejects(call({ ...a, authorization: 'Bearer invalid' }, 'GET', 'favorites'), { status: 401 });
  await assert.rejects(call(a, 'PUT', 'favorites/travel/destination/never-a-city'), { status: 404 });
  await Promise.all([call(a, 'PUT', item), call(a, 'PUT', item)]);
  assert.equal((await call(a, 'GET', 'favorites')).items.length, 1);
  assert.deepEqual((await call(b, 'GET', 'favorites')).items, []);
  assert.deepEqual((await call({ ...a, ...alice }, 'GET', 'favorites')).items, []);
  await assert.rejects(call({ ...a, ...alice }, 'POST', 'favorites/merge', { consent: false }), { status: 403 });
  const merge = owner => call({ ...a, ...owner }, 'POST', 'favorites/merge', { consent: true });
  const saved = await merge(alice);
  assert.deepEqual(saved.items, [{ domain: 'travel', type: 'destination', id: destination.id }]);
  assert.deepEqual(await merge(alice), saved);
  await assert.rejects(merge(bob), { status: 401 });
  await assert.rejects(call(a, 'GET', 'favorites'), { status: 401 });
  assert.deepEqual((await call(bob, 'GET', 'favorites')).items, []);
  assert.deepEqual((await call(alice, 'DELETE', item)).items, []);
  await call(b, 'GET', 'favorites', {}, {}, new Date(+now + 89 * 24 * hour));
  await call(b, 'GET', 'favorites', {}, {}, new Date(+now + 91 * 24 * hour));
  const later = new Date(+now + 182 * 24 * hour);
  await assert.rejects(call(b, 'GET', 'favorites', {}, {}, later), { status: 401 });
  await expirePlatformRows(db, later);
  assert.equal((await db.query('SELECT 1 FROM platform_guests')).rowCount, 0);
});

test('history opt-in, bounded encrypted owner rows, deletion and consent withdrawal', async () => {
  const data = { vertical: 'flight', place: 'YYZ-YVR', start: '2027-02-05', party: 2 };
  const post = body => call(alice, 'POST', 'search-history', body);
  assert.deepEqual(await call(alice, 'GET', 'preferences'), { syncHistory: false });
  await assert.rejects(post(data), { status: 403 });
  await assert.rejects(call(await guest(), 'GET', 'search-history'), { status: 401 });
  await call(alice, 'PUT', 'preferences', { syncHistory: true });
  await assert.rejects(post({ ...data, ownerId: 'traveler_B' }), { code: 'INVALID_REQUEST' });
  await assert.rejects(post({ ...data, start: '2027-02-30' }), { code: 'INVALID_DATES' });
  await Promise.all(Array.from({ length: 7 }, (_, index) => post({ ...data, vertical: 'hotel', place: 'city' + index })));
  await post(data);
  const { items } = await post(data);
  assert.equal(items.length, 5);
  assert.deepEqual(items[0], { ...data, id: items[0].id });
  assert.equal(items.filter(v => v.place === data.place).length, 1);
  assert.ok(!JSON.stringify((await db.query('SELECT * FROM platform_history')).rows).includes(data.place));
  assert.deepEqual((await call(bob, 'GET', 'search-history')).items, []);
  await assert.rejects(call(bob, 'DELETE', 'search-history/' + items[0].id), { status: 404 });
  assert.equal((await call(alice, 'DELETE', 'search-history/' + items[0].id)).items.length, 4);
  await call(alice, 'PUT', 'preferences', { syncHistory: false });
  assert.equal((await db.query('SELECT 1 FROM platform_history')).rowCount, 0);
});

test('lifecycle inbox commits with booking, refund and rental changes, deduplicates and respects ownership', async () => {
  const {linkVerifiedCustomer,deliverNext}=await import('../../services/api/src/modules/platform/bridge.mjs');
  const customerId=randomUUID();
  const link=(travelerAlias,consent=true)=>linkVerifiedCustomer(db,async()=>({customerId,travelerAlias,consent}));
  await assert.rejects(link('traveler_A',false));
  await assert.rejects(link('support'));
  await link('traveler_A');
  await link('traveler_A');
  await assert.rejects(link('traveler_B'));
  const booking = randomUUID(), quote = randomUUID(), refund = randomUUID(), rental = randomUUID();
  await db.query(`INSERT INTO travel_quotes(id,owner_id,offer_id,offer,scenario,expires_at)
    VALUES ($1,'traveler_A','flight-xyz','{"kind":"flight"}','test',$2)`, [quote, now]);
  await db.query(`INSERT INTO travel_bookings(id,owner_id,quote_id,idempotency_key,request_fingerprint,kind,offer,
    scenario,total_minor,currency,payment_fixture,passenger_count,status,risk_state,created_at)
    VALUES ($1,'traveler_A',$2,'synthetic','test','flight','{}','test',5000,'CAD','success',1,'pending','allow',$3)`,
  [booking, quote, now]);
  await assert.rejects(security.transaction(db, async c => {
    await c.query("UPDATE travel_bookings SET status='ticketed' WHERE id=$1", [booking]);
    throw new Error('rollback');
  }), /rollback/);
  assert.equal((await call(alice, 'GET', 'notifications/unread-count')).unreadCount, 0);
  const ticket = () => db.query("UPDATE travel_bookings SET status='ticketed' WHERE id=$1", [booking]);
  await ticket();
  await ticket();
  await db.query(`INSERT INTO travel_refunds(id,booking_id,source,status,amount_minor,currency,beneficiary,created_at)
    VALUES ($1,$2,'traveler','pending',1500,'CAD','original_tender',$3)`, [refund, booking, now]);
  await db.query("UPDATE travel_refunds SET status='settled' WHERE id=$1", [refund]);
  await db.query(`INSERT INTO rental_reservations(id,owner_id,rate_id,provider_quote,quote,expires_at,status)
    VALUES ($1,'traveler_A',$2,'private-supplier-reference','{}',$3,'confirmed')`, [rental, randomUUID(), now]);
  const sent=[];
  await assert.rejects(deliverNext(db,async()=>{throw new Error('offline')}));
  await db.query("UPDATE platform_notification_outbox SET next_attempt=now() WHERE attempts=1");
  await Promise.all(Array.from({length:6},()=>deliverNext(db,async e=>sent.push(e))));
  assert.equal(new Set(sent.map(e=>e.eventId)).size,4);
  assert.equal(sent.length,4);
  assert.ok(sent.every(e=>e.customerId===customerId && e.domain==='travel'));
  const first = await call(alice, 'GET', 'notifications', {}, { limit: '2' });
  assert.equal(first.unreadCount, 4);
  const second = await call(alice, 'GET', 'notifications', {}, { limit: '2', cursor: first.nextCursor });
  assert.equal(second.nextCursor, null);
  const items = first.items.concat(second.items);
  assert.equal(new Set(items.map(v => v.id)).size, 4);
  assert.deepEqual(items.map(v => v.kind).sort(), ['booking', 'refund', 'refund', 'rental']);
  assert.ok(items.every(item => item.resourceId === (item.kind === 'rental' ? rental : booking) && item.target === 'trips'));
  assert.ok(!JSON.stringify(items).includes('private-supplier-reference'));
  assert.equal((await call(await guest(), 'GET', 'notifications')).unreadCount, 0);
  const path = 'notifications/' + items[0].id;
  await assert.rejects(call(bob, 'PUT', path + '/read'), { status: 404 });
  await assert.rejects(call(bob, 'DELETE', path), { status: 404 });
  await assert.rejects(call(bob, 'GET', 'notifications', {}, { cursor: first.nextCursor }), { status: 404 });
  assert.equal((await call(alice, 'PUT', path + '/read')).unreadCount, 3);
  assert.equal((await call(alice, 'PUT', path + '/read')).unreadCount, 3);
  await call(alice, 'DELETE', path);
  assert.equal((await call(alice, 'GET', 'notifications')).items.length, 3);
  assert.equal((await call(alice, 'POST', 'notifications/read-all')).unreadCount, 0);
});

test('watch claims, supplier observations, currency, six-hour checks, 5% drops, daily cap, deletion', async () => {
  const input = { origin: 'YYZ', destination: 'YVR', startDate: '2027-02-05', guests: 1, cabin: 'economy' };
  const add = body => call(bob, 'POST', 'fare-watches', body);
  await assert.rejects(add({ ...input, totalMinor: 1 }), { status: 400 });
  await assert.rejects(add({ ...input, guests: 0 }), { status: 400 });
  await assert.rejects(call(await guest(), 'POST', 'fare-watches', input), { status: 401 });
  const [{ items }, replay] = await Promise.all([add(input), add(input)]);
  assert.deepEqual(items, replay.items);
  assert.equal(items.length, 1);
  const resource = 'fare-watches/' + items[0].id;
  await assert.rejects(call(alice, 'DELETE', resource), { status: 404 });
  let attempts = 0;
  const tick = (hours, totalMinor, currency = 'USD', beforeReturn) => checkFareWatch({
    database: db, security, now: new Date(+now + hours * hour), providers: { travel: {
      async search(kind, query) {
        attempts++;
        assert.equal(kind, 'flight');
        assert.equal(query.origin, input.origin);
        await beforeReturn?.();
        return [{ id: 'flight-test', details: { cabin: 'Economy' }, currency, totalMinor }];
      },
    } },
  });
  const counts = () => call(bob, 'GET', 'notifications/unread-count').then(v => v.unreadCount);
  await Promise.all([tick(0, 10000), tick(0, 10000)]);
  assert.equal(attempts, 1);
  assert.equal(await tick(5, 5000), false);
  await tick(6, 9500);
  assert.equal(await counts(), 1);
  await tick(12, 8000);
  assert.equal(await counts(), 1);
  await tick(30, 7000, 'JPY');
  assert.equal(await counts(), 1);
  await tick(36, 6999, 'JPY');
  assert.equal(await counts(), 1);
  await tick(42, 6000, 'JPY');
  assert.equal(await counts(), 2);
  assert.match((await call(bob, 'GET', 'notifications')).items[0].detail, /6,000/);
  await tick(72, 2000, 'JPY', () => call(bob, 'DELETE', resource));
  assert.equal(await counts(), 2);
  assert.equal(await tick(80, 1000), false);
});

test('published catalog: real images, translations, retry, ranking, rollback and isolated guest inbox',async()=>{
  const {prepare,publish}=await import('../../services/api/scripts/publish-discovery.mjs');
  const {discoveryRoutes}=await import('../../services/api/src/routes/discovery.mjs');
  const {rankDestinations,countDestination}=await import('../../services/api/src/modules/discovery/feed.mjs');
  const {createValidator}=await import('../../packages/contracts/schema-validator.mjs');
  const {readFileSync}=await import('node:fs');
  const contract=JSON.parse(readFileSync(new URL('../../packages/contracts/openapi.json',import.meta.url)));
  const validate=createValidator(contract);
  const mediaRoot=root+'/photos';
  const release=await prepare(undefined,{write:true,dir:mediaRoot});
  await publish(db,release);
  await publish(db,release);
  const routes=discoveryRoutes({database:db,config:{discoveryEnabled:true,environment:'local'}});
  const get=path=>routes({method:'GET',path,query:{locale:'en'},now});
  const firstGuide=await get('/v1/discovery/guide');
  assert.deepEqual(validate(contract.components.schemas.GuidePage,firstGuide.body),[]);
  assert.ok(firstGuide.body.nextCursor);
  const secondGuide=await routes({method:'GET',path:'/v1/discovery/guide',query:{locale:'en',cursor:firstGuide.body.nextCursor},now});
  assert.equal(secondGuide.body.revision,firstGuide.body.revision);
  assert.ok(secondGuide.body.items.every(row=>!firstGuide.body.items.some(other=>other.id===row.id)));
  const response=await get('/v1/discovery/home');
  assert.deepEqual(validate(contract.components.schemas.DiscoveryHome,response.body),[]);
  assert.equal(response.body.defaults.weekends[0].start,'2027-01-08');
  assert.equal(response.body.destinations[0].id,'banff');
  const {servePhoto}=await import('../../services/api/src/modules/discovery/media.mjs');
  for(const d of response.body.destinations){
    const photo=await servePhoto({mediaRoot},d.image.url.split('/').at(-1));
    assert.equal(photo.bytes.toString('ascii',8,12),'WEBP');
  }
  await assert.rejects(servePhoto({mediaRoot},'../unknown'),{status:404});
  const deals=await Promise.all([get('/v1/discovery/flight-deals'),get('/v1/discovery/flight-deals')]);
  assert.ok(deals[0].body.items.length);
  assert.equal(deals[0].body,deals[1].body);
  for(let i=0;i<20;i++)await countDestination(db,{destination:'YUL'},now);
  await rankDestinations(db,now);
  assert.equal((await get('/v1/destinations/popular')).body.items[0].id,'montreal');
  const source=await guest(),other=await guest();
  const path='favorites/travel/destination/banff';
  await call(source,'PUT',path);
  await call(source,'PUT',path);
  const inbox=await call(source,'GET','notifications');
  assert.equal(inbox.items.length,1);
  assert.equal(inbox.items[0].target,'saved');
  assert.equal(inbox.unreadCount,1);
  await assert.rejects(call(other,'DELETE','notifications/'+inbox.items[0].id),{status:404});
  assert.equal((await call(source,'POST','notifications/read-all')).unreadCount,0);
  await call(source,'DELETE',path);
  assert.equal((await call(source,'GET','notifications')).items.length,0);
  const newer=structuredClone(release);
  newer.revision='new-revision';newer.manifest.defaults.flightLead++;
  await publish(db,newer);
  assert.equal(await publish(db,release,{bootstrap:true}),newer.revision);
  assert.notEqual((await get('/v1/discovery/home')).body.defaults.flightDate,response.body.defaults.flightDate);
  await publish(db,{revision:release.revision});
  assert.equal((await get('/v1/discovery/home')).body.defaults.flightDate,response.body.defaults.flightDate);
  await assert.rejects(publish(db,{revision:'missing'}));
  assert.equal((await get('/v1/discovery/home')).body.revision,release.revision);
});
