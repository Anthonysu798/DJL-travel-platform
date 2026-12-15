import assert from 'node:assert/strict';
import { createHash, randomUUID, randomBytes } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { spawnSync } from 'node:child_process';
import { after, before, test } from 'node:test';
import { mockConfig } from '../../services/api/src/config.mjs';
import { bookingApi } from '../../services/api/src/server.mjs';
import { openDatabase } from '../../services/api/src/db.mjs';
import { migrate } from '../../services/api/src/migrate.mjs';
import { orderWorker } from '../../services/api/src/workers/orders.mjs';
import { mockPayments } from '../../services/api/src/integrations/payments/mock.mjs';
import { mockPaymentProvider } from '../../services/api/src/integrations/payments/mock-port.mjs';
import { rotateEncryptedFields } from '../../services/api/src/security/rotate-fields.mjs';
import { allowed, allRoles, conflictingRoles } from '../../services/api/src/security/policy.mjs';
import * as security from '../../services/api/src/security/index.mjs';
import { provisionStaff } from './staff-authenticator.mjs';
import { hashQueue } from '../../services/api/src/security/travelers.mjs';

const databaseUrl = process.env.DJL_SECURITY_TEST_DATABASE_URL;
if (!databaseUrl || !/^\/djl_mock_security_[0-9a-f]{8}$/.test(new URL(databaseUrl).pathname)) throw new Error('Expected an isolated security test database.');
let now=new Date('2026-12-04T12:00:00Z');
const tick = ms => { now = new Date(+now+ms); };
const diagnostics = [];
const logger = { error: value=>diagnostics.push(JSON.parse(value)), warn: value=>diagnostics.push(JSON.parse(value)) };
// environment 'local' selects the synthetic adapters through the provider registry (it fails closed without it).
const config = { environment: 'local', now: () => now, idempotencyKey: Buffer.alloc(32, 7), webhookSecret: Buffer.alloc(32, 8), lookupKey: Buffer.alloc(32, 9) };
const database = openDatabase(databaseUrl);
const server = bookingApi(database, config, logger);
const worker = orderWorker(database, security,{logger,config});
const fixtures = new Map();
const prd = JSON.parse(await readFile(new URL('../../PRD.json', import.meta.url), 'utf8'));
const emailCanary = 'MockProtectedMailbox@example.invalid';
const noteCanary = 'MockProtectedNote';
let origin;
let caseId;
let southId;
let rotatedKey;

before(async () => {
  await migrate(database);
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  origin='http://127.0.0.1:'+server.address().port;
});
after(async () => {
  await new Promise(resolve=>server.close(resolve));
  await database.end();
});

async function request(path, { token, body, method=body?'POST':'GET', headers={} }={}) {
  const response = await fetch(origin+path, {
    method, headers: {...headers, ...(token?{Authorization:'Bearer '+token}:{}), 'Content-Type':'application/json'},
    ...(body?{body:JSON.stringify(body)}:{}),
  });
  assert.match(response.headers.get('cache-control'), /no-store/);
  return {status:response.status,data:await response.json()};
}

async function staff(alias) {
  if (!fixtures.has(alias)) fixtures.set(alias, await provisionStaff(request,database,alias));
  const authenticator=fixtures.get(alias);
  const signed=await authenticator.signIn();
  assert.equal(signed.status,200);
  return {authenticator,token:signed.data.token};
}

async function traveler(alias) {
  const opened=await request('/v1/session',{body:{audience:'traveler',alias}});
  assert.equal(opened.status,200);
  return opened.data.token;
}

// POST /v1/quotes requires dates. Each quote uses the offer's own sample dates from its
// details, so totals (and refund amounts derived from them) match the fixture prices.
async function quoteDates(offerId) {
  const offer=await request('/v1/offers/'+offerId);
  assert.equal(offer.status,200);
  const {startDate,endDate}=offer.data.details;
  assert.match(startDate,/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/);
  return endDate?{startDate,endDate}:{startDate};
}

async function buy(token,offerId,extra={}) {
  const quote=await request('/v1/quotes',{token,body:{offerId,...await quoteDates(offerId)}});
  assert.equal(quote.status,201,JSON.stringify(quote.data?.error));
  const purchased=await request('/v1/bookings',{token,headers:{'Idempotency-Key':randomUUID()},
    body:{quoteId:quote.data.id,acceptedTotalMinor:quote.data.totalMinor,paymentToken:'tok_mock_success',...extra}});
  assert.equal(purchased.status,202);
  return purchased.data;
}

async function drain() {
  for(let iteration=0;iteration<20&&await worker.runOnce(now);iteration++);
}

test('passkey proof, one-use RP challenge, audience, recovery and server session expiry', async () => {
  assert.equal((await request('/v1/session',{body:{alias:'support',audience:'staff'}})).status,401);
  assert.equal((await request('/v1/staff/cases')).status,401);
  assert.equal((await request('/v1/staff/cases/random',{body:{action:'assign'}})).status,401);
  const {authenticator,token}=await staff('support');
  const travelerToken=await traveler('traveler_A');
  assert.equal((await request('/v1/staff',{token:travelerToken})).status,401);
  assert.equal((await request('/v1/trips',{token})).status,401);
  assert.equal((await request('/v1/quotes',{token,body:{offerId:'hotel-refund',...await quoteDates('hotel-refund')}})).status,401);
  assert.equal((await request('/v1/session/step-up',{token,body:{}})).status,403);
  for (const options of [
    {client:{origin:'http://localhost:9999'}},
    {client:{crossOrigin:true}},
    {rpId:'elsewhere.invalid'},
    {flags:1},
  ]) {
    const stale=authenticator.assertion(await authenticator.challenge('sign_in'),options);
    assert.equal((await request('/v1/session',{body:{alias:'support',audience:'staff',proof:stale}})).status,401);
  }
  const timed=authenticator.assertion(await authenticator.challenge('sign_in'));
  tick(120_000);
  assert.equal((await request('/v1/session',{body:{alias:'support',audience:'staff',proof:timed}})).status,401);
  const legacy = randomBytes(32).toString('hex');
  const legacyDigest = createHash('sha256').update(legacy).digest();
  await database.query(`INSERT INTO sec_sessions(digest,alias,audience,person_version,created_at,last_seen)
    SELECT $1,alias,audience,version,$2,$2 FROM sec_people WHERE alias='support'`,[legacyDigest,now]);
  assert.equal((await request('/v1/staff/cases',{token:legacy})).status,401);
  const assertion=authenticator.assertion(await authenticator.challenge('sign_in'));
  const input={body:{alias:'support',audience:'staff',proof:assertion}};
  assert.equal((await request('/v1/session',input)).status,200);
  assert.equal((await request('/v1/session',input)).status,401);
  const otherToken=(await staff('support')).token;
  const proof=authenticator.assertion(await authenticator.challenge('step_up', token));
  assert.equal((await request('/v1/session/step-up',{token:otherToken,body:proof})).status,403);
  assert.equal((await request('/v1/session/step-up',{token,body:proof})).status,200);
  const previous=fixtures.get('support');
  fixtures.set('support',await provisionStaff(request,database,'support'));
  assert.notEqual(previous,fixtures.get('support'));
  assert.equal((await request('/v1/staff/cases',{token})).status,401);
  const idle=(await staff('support')).token;
  tick(15*60_000);
  assert.equal((await request('/v1/staff/cases',{token:idle})).status,401);
  const absolute=(await staff('support')).token;
  for (let min=0;min<480;min+=10) {
    assert.equal((await request('/v1/session',{token:absolute})).status,200);
    tick(10*60_000);
  }
  assert.equal((await request('/v1/session',{token:absolute})).status,401);
  const logout=(await staff('support')).token;
  assert.equal((await request('/v1/session',{token:logout,method:'DELETE'})).status,200);
  assert.equal((await request('/v1/session',{token:logout})).status,401);
});

test('traveler self sign-up: validated input, keyed email lookup, hashed password, lockout and no staff creation', async () => {
  const email='Self.Signup+'+randomBytes(3).toString('hex')+'@Example.invalid';
  const password='quiet harbour lantern '+randomBytes(3).toString('hex');
  for (const body of [
    {email,password:'short phrase'},
    {email,password:'aaaaaaaaaaaaaaaaaaaa'},
    {email:'not-an-email',password},
    {email:'two words@example.invalid',password},
    {email,password,audience:'staff'},
    {email,password,role:'admin'},
    {email,password:42},
  ]) {
    const denied=await request('/v1/travelers',{body});
    assert.equal(denied.status,400,JSON.stringify(Object.keys(body)));
    assert.equal(denied.data.error.code,'INVALID_DETAILS');
  }
  const created=await request('/v1/travelers',{body:{email,password}});
  assert.equal(created.status,201);
  assert.match(created.data.alias,/^traveler_[A-Z2-9]{6}$/);
  assert.deepEqual([created.data.audience,created.data.role],['traveler','traveler']);
  const alias=created.data.alias;
  const {rows:[person]}=await database.query('SELECT audience,role,org,team FROM sec_people WHERE alias=$1',[alias]);
  assert.deepEqual(person,{audience:'traveler',role:'traveler',org:'north',team:'coast'});
  const {rows:[stored]}=await database.query('SELECT row_to_json(k)::text AS row FROM sec_traveler_credentials k WHERE alias=$1',[alias]);
  assert.ok(!stored.row.toLowerCase().includes(email.toLowerCase().split('@')[0]),'Email stored in clear.');
  assert.ok(!stored.row.includes(password),'Password stored in clear.');
  assert.match(stored.row,/scrypt\$17\$8\$1\$/);
  assert.equal((await request('/v1/staff',{token:created.data.token})).status,401);
  assert.equal((await request('/v1/session',{token:created.data.token})).data.alias,alias);
  assert.equal((await request('/v1/trips',{token:created.data.token})).status,200);
  const duplicate=await request('/v1/travelers',{body:{email:'  '+email.toUpperCase(),password}});
  assert.equal(duplicate.status,409);
  assert.equal(duplicate.data.error.code,'EMAIL_UNAVAILABLE');
  assert.equal((await database.query("SELECT 1 FROM sec_audit WHERE action='traveler_signup' AND outcome='deny' AND reason_code='EMAIL_UNAVAILABLE'")).rowCount>0,true);
  assert.equal((await database.query("SELECT 1 FROM sec_audit WHERE action='traveler_signup' AND outcome='allow' AND object_id=$1",[alias])).rowCount,1);
  assert.equal((await request('/v1/session/password',{body:{email:'nobody@example.invalid',password}})).status,401);
  assert.equal((await request('/v1/session/password',{body:{email,password,audience:'staff'}})).status,400);
  assert.equal((await request('/v1/session',{body:{alias,audience:'staff'}})).status,401);
  // The alias-only synthetic sign-in refuses a password account exactly like an unknown alias, and audits the refusal;
  // a seeded passwordless fixture traveler still signs in with it.
  const rejectedBefore=(await database.query("SELECT count(*)::int n FROM sec_audit WHERE action='session_open' AND reason_code='identity_rejected' AND outcome='deny'")).rows[0].n;
  const aliasOnly=await request('/v1/session',{body:{alias,audience:'traveler'}});
  const unknownAlias=await request('/v1/session',{body:{alias:'traveler_NOBODY',audience:'traveler'}});
  assert.deepEqual([aliasOnly.status,aliasOnly.data],[401,{error:{code:'SESSION_UNAVAILABLE',message:'Check the account and passkey, then try again.'}}]);
  assert.deepEqual(aliasOnly.data,unknownAlias.data);
  assert.equal((await database.query("SELECT count(*)::int n FROM sec_audit WHERE action='session_open' AND reason_code='identity_rejected' AND outcome='deny'")).rows[0].n,rejectedBefore+2);
  assert.equal((await database.query("SELECT 1 FROM sec_sessions WHERE alias=$1 AND authentication_method='synthetic_traveler'",[alias])).rowCount,0);
  assert.equal(typeof await traveler('traveler_A'),'string');
  assert.equal((await request('/v1/travelers',{method:'GET'})).status,405);
  const reopened=await request('/v1/session/password',{body:{email:email.toLowerCase(),password}});
  assert.equal(reopened.status,200);
  assert.equal(reopened.data.alias,alias);
  for (let attempt=1;attempt<=10;attempt++) {
    assert.equal((await request('/v1/session/password',{body:{email,password:password+' wrong'}})).status,401);
  }
  const locked=await request('/v1/session/password',{body:{email,password}});
  assert.equal(locked.status,429);
  assert.equal(locked.data.error.code,'TOO_MANY_ATTEMPTS');
  tick(15*60_000);
  assert.equal((await request('/v1/session/password',{body:{email,password}})).status,200);
  const {rows:sessions}=await database.query("SELECT DISTINCT authentication_method FROM sec_sessions WHERE alias=$1",[alias]);
  assert.deepEqual(sessions.map(row=>row.authentication_method),['traveler_password']);
  await assert.rejects(database.query(`INSERT INTO sec_traveler_credentials(alias,email_lookup,password_verifier,created_at)
    VALUES ('support',$1,'scrypt$17$8$1$AA==$AA==',$2)`,[randomBytes(32),now]),/traveler_only/);
});

test('all PRD role/action cells, scoped workspace counts, lookup, direct links and reassignment', async () => {
  for (const entry of prd.staff_access.routes) {
    for (const role of allRoles) assert.equal(allowed(entry.action,role),entry.roles.includes(role),role+' '+entry.action);
  }
  assert.equal(conflictingRoles('support','finance'),true);
  assert.equal(conflictingRoles('risk_analyst','finance'),true);
  const north=await traveler('traveler_A');
  const south=await traveler('traveler_B');
  caseId=(await buy(north,'hotel-refund',{passengerName:'Synthetic Guest',contactEmail:emailCanary})).id;
  southId=(await buy(south,'hotel-refund')).id;
  await drain();
  const support=(await staff('support')).token;
  const peer=(await staff('support_peer')).token;
  const manager=(await staff('manager')).token;
  const finance=(await staff('finance')).token;
  const analyst=(await staff('risk_analyst')).token;
  const auditor=(await staff('auditor')).token;
  const admin=(await staff('admin_A')).token;
  const byRole=[
    ['cases',support],['cases',manager],['refunds',finance],['risk',analyst],['audit',auditor],['access',admin],
  ];
  for (const [scope,token] of byRole) {
    assert.deepEqual(Object.keys((await request('/v1/staff',{token})).data.counts),[scope]);
    for (const group of ['cases','refunds','risk','audit','access']) {
      assert.equal((await request('/v1/staff/'+group,{token})).status,scope===group?200:404);
    }
  }
  const casePath='/v1/staff/cases/'+caseId;
  assert.equal((await request(casePath,{token:peer})).status,404);
  const foreign=await request('/v1/staff/cases/'+southId,{token:manager});
  const absent=await request('/v1/staff/cases/'+randomUUID(),{token:manager});
  assert.deepEqual(foreign,absent);
  assert.deepEqual((await request('/v1/staff/cases?q='+southId,{token:manager})).data.items,[]);
  assert.equal((await request('/v1/staff',{token:manager})).data.counts.cases,1);
  const current=await request(casePath,{token:manager});
  const assign={action:'assign',target:'support_other',version:current.data.version};
  assert.equal((await request(casePath,{token:manager,body:assign})).status,404);
  assign.target='support_peer';
  assert.equal((await request(casePath,{token:manager,body:assign})).status,200);
  assert.equal((await request(casePath,{token:support,body:{action:'add_note',reason:noteCanary,version:1}})).status,404);
  const visible=await request(casePath,{token:peer});
  assert.equal(visible.status,200);
  assert.equal(visible.data.fields.contact,'Masked');
  assert.equal((await request('/v1/staff',{token:support})).data.counts.cases,0);
  assert.equal((await request(casePath,{token:peer,body:{action:'add_note',reason:noteCanary,version:visible.data.version}})).status,200);
});

test('independent admin approval, incompatible grants, own privileges, revocation and durable denied outcomes', async () => {
  const a=await staff('admin_A'), b=await staff('admin_B');
  assert.equal((await a.authenticator.stepUp(a.token)).status,200);
  assert.equal((await b.authenticator.stepUp(b.token)).status,200);
  const queue='/v1/staff/access';
  const make=target=>({action:'invite_suspend_revoke',decision:'invite',version:0,target});
  assert.equal((await request(queue,{token:a.token,body:make('test_staff')})).status,200);
  assert.equal((await request('/v1/session',{body:{audience:'staff',alias:'test_staff'}})).status,401);
  const self=await request(queue+'/admin_A',{token:a.token,body:{action:'invite_suspend_revoke',decision:'revoke',version:2}});
  assert.equal(self.status,403);
  const grant=(version,decision,role)=>({action:'request_or_approve_grant',version,decision,...(role?{role}:{})});
  const pending=await request(queue+'/test_staff',{token:a.token,body:grant(1,'request','support')});
  assert.equal(pending.status,200);
  const grantPath=queue+'/'+pending.data.id;
  assert.equal((await request(grantPath,{token:a.token,body:grant(1,'approve')})).status,403);
  assert.equal((await request(grantPath,{token:b.token,body:grant(1,'approve')})).status,200);
  const learner=await staff('test_staff');
  assert.equal((await request(queue+'/test_staff',{token:a.token,body:{
    action:'invite_suspend_revoke',decision:'suspend',version:3,
  }})).status,200);
  assert.equal((await request('/v1/staff/cases',{token:learner.token})).status,401);
  assert.equal((await request('/v1/staff/cases/random',{token:learner.token,body:{action:'add_note'}})).status,401);
  assert.equal((await request(queue,{token:a.token,body:make('duplicate_person')})).status,200);
  await database.query("UPDATE sec_people SET person_id='finance' WHERE alias='duplicate_person'");
  const conflict=await request(queue+'/duplicate_person',{token:a.token,body:grant(1,'request','support')});
  assert.equal(conflict.data.error.code,'GRANT_CONFLICT');
  const audit=(await staff('auditor')).token;
  const events=await request('/v1/staff/audit?q=request_or_approve_grant',{token:audit});
  const allowed=events.data.items.find(value=>value.id&&value.fields.objectId===pending.data.id&&value.fields.checker==='admin_B');
  assert.ok(allowed);
  assert.ok(events.data.items.some(value=>value.status==='deny'));
  assert.equal((await request('/v1/staff/audit/'+allowed.id,{token:audit,body:{action:'add_note'}})).status,403);
  await database.query("INSERT INTO sec_people(alias,person_id,audience,role,org,team,grant_until) VALUES ('admin_temporary','admin_temporary','staff','admin','north','coast',$1)",
    [new Date(+now+60_000)]);
  const temporary=await staff('admin_temporary');
  assert.equal((await temporary.authenticator.stepUp(temporary.token)).status,200);
  await database.query("UPDATE sec_people SET grant_until=$1 WHERE alias='admin_B'", [new Date(+now+60_000)]);
  try {
    const last=await request(queue+'/admin_A',{token:temporary.token,body:{action:'invite_suspend_revoke',decision:'revoke',version:2}});
    assert.equal(last.data.error.code,'LAST_ADMIN');
  } finally { await database.query("UPDATE sec_people SET grant_until=NULL WHERE alias='admin_B'"); }
});

test('record context, encrypted fields and notes, two-version rotation and retirement', async () => {
  const account=await traveler('traveler_A');
  const token=(await staff('support_peer')).token;
  for (const body of [
    {saved:true,name:'Cafe Mock Canary',email:emailCanary,alias:'traveler_B'},
    {saved:true,name:'Cafe Mock Canary',email:'not-an-email'},
  ]) {
    const refused=await request('/v1/account',{token:account,method:'PUT',body});
    assert.deepEqual([refused.status,refused.data.error.code],[400,'INVALID_DETAILS']);
  }
  const saved=await request('/v1/account',{token:account,method:'PUT',body:{saved:true,name:' Cafe Mock Canary ',email:emailCanary}});
  assert.equal(saved.status,200);
  assert.deepEqual(saved.data,{saved:true,name:'Cafe Mock Canary',email:emailCanary});
  const booking=(await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1',[caseId])).rows[0].traveler_fields;
  const oldEnvelope=booking.contactEmail;
  assert.equal(security.decryptField({recordId:caseId,field:'contactEmail',envelope:oldEnvelope}),emailCanary);
  for (const input of [
    {recordId:southId,field:'contactEmail',envelope:oldEnvelope},
    {recordId:caseId,field:'passengerName',envelope:oldEnvelope},
    {recordId:caseId,field:'contactEmail',envelope:{...oldEnvelope,tag:Buffer.alloc(16).toString('base64')}},
    {recordId:caseId,field:'contactEmail',envelope:{...oldEnvelope,version:null}},
  ]) assert.throws(()=>security.decryptField(input),{code:'KEY_CONTEXT_INVALID'});
  const probe=security.encryptField({recordId:caseId,field:'contactEmail',value:emailCanary});
  assert.notEqual(probe.nonce,oldEnvelope.nonce);
  assert.notEqual(probe.wrappedKey.nonce,oldEnvelope.wrappedKey.nonce);
  assert.equal((await request('/v1/staff/cases/'+caseId,{token})).data.fields.contact,'Masked');

  const url=new URL(databaseUrl);
  const dump=spawnSync('pg_dump',['--no-owner','--no-privileges','--dbname',url.pathname.slice(1)],{
    env:{PATH:process.env.PATH,PGHOST:url.hostname,PGPORT:url.port,PGUSER:url.username,PGPASSWORD:decodeURIComponent(url.password)},
    maxBuffer:5*1024*1024,
  });
  assert.equal(dump.status,0);
  for (const forbidden of [emailCanary,noteCanary,'Cafe Mock Canary']) assert.equal(dump.stdout.includes(forbidden),false);

  const oldKey=process.env.DJL_MOCK_KEY;
  const oldVersion=process.env.DJL_KEY_VERSION;
  process.env.DJL_KEY_VERSION='v2';
  rotatedKey=randomBytes(32).toString('hex');
  process.env.DJL_MOCK_KEY_V2=rotatedKey;
  try {
    assert.equal((await request('/v1/account',{token:account})).data.email,emailCanary);
    const result=await rotateEncryptedFields(database);
    assert.ok(result.fields>=4);
    assert.equal(result.notes,1);
    delete process.env.DJL_MOCK_KEY;
    assert.throws(()=>security.decryptField({recordId:caseId,field:'contactEmail',envelope:oldEnvelope}),{code:'KEY_UNAVAILABLE'});
    assert.equal((await request('/v1/account',{token:account})).data.email,emailCanary);
    const newEnvelope=(await database.query('SELECT traveler_fields FROM travel_bookings WHERE id=$1',[caseId])).rows[0].traveler_fields.contactEmail;
    assert.equal(newEnvelope.version,'v2');
    assert.doesNotThrow(()=>mockConfig({...process.env,DATABASE_URL:databaseUrl,
      DJL_IDEMPOTENCY_KEY:'07'.repeat(32),DJL_WEBHOOK_KEY:'08'.repeat(32),
      DJL_LOCAL_IDENTITY_KEY:'09'.repeat(32)}));
    assert.equal(security.decryptField({recordId:caseId,field:'contactEmail',envelope:newEnvelope}),emailCanary);
    delete process.env.DJL_MOCK_KEY_V2;
    assert.equal((await request('/v1/account',{token:account})).data.error.code,'KEY_UNAVAILABLE');
  } finally {
    process.env.DJL_MOCK_KEY=oldKey;
    if (oldVersion===undefined) delete process.env.DJL_KEY_VERSION;
    else process.env.DJL_KEY_VERSION=oldVersion;
  }
});

test('audit insertion failure prevents disclosure and mutation, history is append-only', async () => {
  process.env.DJL_MOCK_KEY_V2=rotatedKey;
  const agent=await staff('support_peer');
  assert.equal((await agent.authenticator.stepUp(agent.token)).status,200);
  const token=(await staff('manager')).token;
  const current=await request('/v1/staff/cases/'+caseId,{token});
  const version=current.data.version;
  const reveal={action:'reveal_contact',reason:'contact_followup',version};
  const revealed=await request('/v1/staff/cases/'+caseId,{token:agent.token,body:reveal});
  assert.equal(revealed.data.fields.contact,emailCanary);
  assert.equal(+new Date(revealed.data.fields.revealExpiresAt)-+now,15_000);
  assert.equal((await request('/v1/staff/cases/'+caseId,{token:agent.token})).data.fields.contact,'Masked');
  const body={action:'add_note',reason:'LogSensitiveCanary',version};
  await database.query(`CREATE FUNCTION sec_test_audit_unavailable() RETURNS trigger LANGUAGE plpgsql
    AS $$ BEGIN RAISE EXCEPTION 'test_audit_outage'; END; $$;
    CREATE TRIGGER sec_test_audit_unavailable BEFORE INSERT ON sec_audit FOR EACH STATEMENT
    EXECUTE FUNCTION sec_test_audit_unavailable()`);
  try {
    const blocked=await request('/v1/staff/cases/'+caseId,{token:agent.token,body:reveal});
    assert.equal(blocked.status,500);
    assert.equal(JSON.stringify(blocked.data).includes(emailCanary),false);
    assert.equal((await request('/v1/staff/cases/'+caseId,{token,body})).status,500);
    assert.equal((await request('/v1/staff/cases/'+caseId,{token})).status,500);
  } finally {
    await database.query('DROP TRIGGER sec_test_audit_unavailable ON sec_audit; DROP FUNCTION sec_test_audit_unavailable()');
  }
  assert.equal((await request('/v1/staff/cases/'+caseId,{token})).data.version,version);
  assert.equal((await request('/v1/staff/cases/'+caseId,{token,body})).status,200);
  await assert.rejects(database.query("UPDATE sec_audit SET outcome='allow'"),/append_only/);
  await assert.rejects(database.query('DELETE FROM sec_audit'),/append_only/);
  delete process.env.DJL_MOCK_KEY_V2;
  for (const value of ['LogSensitiveCanary','test_audit_outage',emailCanary,noteCanary]) {
    assert.equal(JSON.stringify(diagnostics).includes(value),false);
    assert.equal(JSON.stringify((await database.query('SELECT * FROM sec_audit')).rows).includes(value),false);
  }
});

test('risk allow, hold, decline and outage, competing assigned analysts and delayed quote recovery', async () => {
  const actor=await traveler('traveler_A');
  const one=await staff('risk_analyst'), two=await staff('risk_peer'), manager=await staff('manager');
  assert.equal((await one.authenticator.stepUp(one.token)).status,200);
  assert.equal((await two.authenticator.stepUp(two.token)).status,200);
  tick(60_001);
  const low=await buy(actor,'hotel-refund');
  assert.equal(low.riskStatus,'allow');
  const decline=await buy(actor,'flight-risk-decline');
  assert.equal(decline.status,'declined');
  const prior=process.env.DJL_VELOCITY_LIMIT;
  process.env.DJL_VELOCITY_LIMIT='1';
  let held;
  try { held=await buy(actor,'hotel-refund'); }
  finally { if (prior===undefined) delete process.env.DJL_VELOCITY_LIMIT; else process.env.DJL_VELOCITY_LIMIT=prior; }
  assert.equal(held.status,'held');
  process.env.DJL_RISK_UNAVAILABLE='1';
  let dubious;
  try { dubious=await buy(actor,'flight-risk-decline'); } finally { delete process.env.DJL_RISK_UNAVAILABLE; }
  assert.equal(dubious.status,'held');
  const path='/v1/staff/risk/'+held.id;
  assert.equal((await request(path,{token:manager.token})).status,404);
  assert.equal((await request(path,{token:two.token})).status,200);
  await drain();
  for (const booking of [held, decline, dubious]) {
    const instances=await database.query('SELECT booking_id FROM mock_supplier_orders WHERE booking_id=$1 UNION ALL SELECT booking_id FROM mock_payment_intents WHERE booking_id=$1',[booking.id]);
    assert.equal(instances.rowCount,0);
  }
  const command={action:'hold_release_or_decline',decision:'release',reason:'Caller Supplied Review Text',version:held.version};
  const decisions=await Promise.all([one,two].map(a=>request(path,{token:a.token,body:command})));
  assert.deepEqual(decisions.map(a=>a.status).sort(),[200,404]);
  await drain();
  const accepted=await request('/v1/trips/'+held.id,{token:actor});
  assert.equal(accepted.data.status,'confirmed');
  assert.equal((await database.query('SELECT 1 FROM mock_payment_intents WHERE booking_id=$1',[held.id])).rowCount,1);
  const expired=await buy(actor,'flight-risk');
  await database.query('UPDATE travel_quotes SET expires_at=$2 WHERE id=(SELECT quote_id FROM travel_bookings WHERE id=$1)',[expired.id,now]);
  const late=await request('/v1/staff/risk/'+expired.id,{token:one.token,body:{...command,version:expired.version}});
  assert.equal(late.data.status,'recovery_required');
  assert.equal((await request('/v1/trips/'+expired.id,{token:actor})).data.status,'recovery_required');
  const auditRows=(await database.query('SELECT * FROM sec_audit WHERE object_id=$1',[held.id])).rows;
  assert.ok(auditRows.some(row=>row.reason_code==='high_velocity'));
  assert.equal(auditRows.filter(row=>row.action==='hold_release_or_decline').length,1);
  assert.equal(JSON.stringify(auditRows).includes(command.reason),false);
});

async function staffWithStepUp(alias) {
  const session = await staff(alias);
  assert.equal((await session.authenticator.stepUp(session.token)).status, 200);
  return session.token;
}

async function refundRequestFor(booking, maker, checker) {
  const route = '/v1/staff/cases/' + booking.id;
  const detail = await request(route, { token: maker });
  assert.equal(detail.status, 200);
  const result = await request(route, { token: maker, body: {
    action: 'request_refund', version: detail.data.version, amountMinor: 1100,
    currency: booking.currency, reason: 'service_adjustment',
  } });
  assert.equal(result.status, 200);
  const queue = await request('/v1/staff/refunds', { token: checker });
  const refund = queue.data.items.find(item => item.fields.bookingId === booking.id);
  assert.ok(refund);
  assert.equal(refund.status, 'pending');
  return refund;
}

test('PRD staff role and action denials are enforced over HTTP on live synthetic objects', async () => {
  tick(60_001);
  const travelerToken = await traveler('traveler_A');
  const tokens = new Map();
  for (const role of allRoles) tokens.set(role, await staffWithStepUp(role === 'admin' ? 'admin_A' : role));
  const secondAdmin = await staffWithStepUp('admin_B');
  const support = tokens.get('support');
  const admin = tokens.get('admin');
  const booking = await buy(travelerToken, 'hotel-refund', { contactEmail: emailCanary });
  const held = await buy(travelerToken, 'flight-risk');
  assert.equal(held.status, 'held');
  await drain();
  const refund = await refundRequestFor(booking, support, tokens.get('finance'));
  const casePath = '/v1/staff/cases/' + booking.id;
  const { data: caseRecord } = await request(casePath, { token: support });
  const riskPath = '/v1/staff/risk/' + held.id;
  assert.equal((await request(riskPath, { token: tokens.get('risk_analyst') })).status, 200);
  const refundPath = '/v1/staff/refunds/' + refund.id;
  const invite = target => ({ action: 'invite_suspend_revoke', decision: 'invite', version: 0, target });
  for (const target of ['matrix_grant_target', 'matrix_invited_member']) {
    assert.equal((await request('/v1/staff/access', { token: admin, body: invite(target) })).status, 200);
  }
  const grantRequest = (version, decision) => ({
    action: 'request_or_approve_grant', decision, version, ...(decision === 'request' ? { role: 'support' } : {}),
  });
  const grant = await request('/v1/staff/access/matrix_grant_target', { token: admin, body: grantRequest(1, 'request') });
  assert.equal(grant.status, 200);
  const grantPath = '/v1/staff/access/' + grant.data.id;
  assert.equal((await request(grantPath, { token: secondAdmin })).data.status, 'pending');
  const { data: audit } = await request('/v1/staff/audit?q=request_or_approve_grant', { token: tokens.get('auditor') });
  assert.ok(audit.items.length);

  const read = path => ({ path });
  const command = (path, action, version, fields = {}) => ({ path, body: { action, version, ...fields } });
  const matrix = new Map([
    ['open_workspace', [read('/v1/staff')]],
    ['list_lookup', [read('/v1/staff/cases'), read('/v1/staff/cases?q=' + booking.id)]],
    ['read_masked', [read(casePath)]],
    ['assign', [command(casePath, 'assign', caseRecord.version, { target: 'support_peer' })]],
    ['add_note', [command(casePath, 'add_note', caseRecord.version, { reason: noteCanary })]],
    ['reveal_contact', [command(casePath, 'reveal_contact', caseRecord.version, { reason: 'contact_followup' })]],
    ['request_refund', [command(casePath, 'request_refund', caseRecord.version, {
      amountMinor: 900, currency: booking.currency, reason: 'service_adjustment',
    })]],
    ['list_assigned', [read('/v1/staff/risk'), read(riskPath)]],
    ['hold_release_or_decline', ['release', 'decline'].map(decision => command(riskPath, 'hold_release_or_decline',
      held.version, { decision, reason: 'operator_assessment' }))],
    ['list_pending', [read('/v1/staff/refunds')]],
    ['approve_or_reject', ['approve', 'reject'].map(decision => command(refundPath, 'approve_or_reject', refund.version, { decision }))],
    ['read_reconciliation', [read(refundPath)]],
    ['invite_suspend_revoke', [
      read('/v1/staff/access'), read('/v1/staff/access/matrix_invited_member'),
      { path: '/v1/staff/access', body: invite('matrix_denied_invite') },
      ...['suspend', 'revoke'].map(decision => command('/v1/staff/access/matrix_invited_member', 'invite_suspend_revoke', 1, { decision })),
    ]],
    ['request_or_approve_grant', [
      read(grantPath),
      { path: '/v1/staff/access/matrix_invited_member', body: grantRequest(1, 'request') },
      { path: grantPath, body: grantRequest(grant.data.version, 'approve') },
    ]],
    ['read_filtered_history', [read('/v1/staff/audit?q=request_or_approve_grant'), read('/v1/staff/audit/' + audit.items[0].id)]],
  ]);
  assert.deepEqual([...matrix.keys()], prd.staff_access.routes.map(entry => entry.action));

  let denials = 0;
  let acceptedReads = 0;
  for (const { action, roles } of prd.staff_access.routes) {
    for (const [role, token] of tokens) {
      for (const { path, body } of matrix.get(action)) {
        if (roles.includes(role) && body) continue; // Leave fixtures unchanged for the remaining denial checks.
        const result = await request(path, { token, body });
        const label = role + ' ' + action + ' ' + (body?.decision ?? (body ? 'POST' : 'GET'));
        if (roles.includes(role)) {
          assert.equal(result.status, 200, label);
          acceptedReads++;
          continue;
        }
        const sameModule = (role === 'support' && action === 'assign') || (role === 'manager' && action === 'reveal_contact');
        assert.equal(result.status, sameModule ? 403 : 404, label);
        assert.deepEqual(Object.keys(result.data), ['error'], label);
        assert.equal(result.data.error.code, sameModule ? 'ACTION_DENIED' : 'UNAVAILABLE', label);
        denials++;
      }
    }
  }
  assert.ok(denials >= 100);
  assert.ok(acceptedReads >= 20);
  assert.deepEqual((await request(casePath, { token: support })).data, caseRecord);
  assert.equal((await request(riskPath, { token: tokens.get('risk_analyst') })).data.status, 'held');
  assert.equal((await request(refundPath, { token: tokens.get('finance') })).data.status, 'pending');
  assert.equal((await request(grantPath, { token: secondAdmin })).data.status, 'pending');
  assert.equal((await request('/v1/staff/access/matrix_invited_member', { token: admin })).data.fields.role, 'unassigned');
  assert.equal((await request('/v1/staff/access/matrix_denied_invite', { token: admin })).status, 404);
  assert.equal((await database.query('SELECT count(*)::int AS n FROM sec_refund_requests WHERE booking_id=$1', [booking.id])).rows[0].n, 1);
  await database.query(`INSERT INTO sec_people(alias,person_id,audience,role,org,team)
    VALUES ('matrix_support_inland','matrix_support_inland','staff','support','north','inland'),
           ('matrix_finance_inland','matrix_finance_inland','staff','finance','north','inland')`);
  const otherTeamSupport = (await staff('matrix_support_inland')).token;
  const otherTeamFinance = (await staff('matrix_finance_inland')).token;
  assert.deepEqual((await request('/v1/staff', { token: otherTeamSupport })).data.counts, { cases: 0 });
  assert.deepEqual((await request('/v1/staff', { token: otherTeamFinance })).data.counts, { refunds: 0 });
  assert.deepEqual((await request('/v1/staff/cases?q=' + booking.id, { token: otherTeamSupport })).data.items, []);
  assert.deepEqual((await request('/v1/staff/refunds?q=' + refund.id, { token: otherTeamFinance })).data.items, []);
  assert.equal((await request(casePath, { token: otherTeamSupport })).status, 404);
  assert.equal((await request(refundPath, { token: otherTeamFinance })).status, 404);
  console.log(`HTTP staff matrix: ${matrix.size} PRD actions, ${denials} denials, ${acceptedReads} allowed reads.`);
});

test('refund execution checks current approval authority and reconciles already-posted funds without reissuing', async () => {
  tick(60_001);
  const buyer = await traveler('traveler_A');
  const support = await staffWithStepUp('support');
  const manager = await staffWithStepUp('manager');
  const admin = await staffWithStepUp('admin_A');
  const checker = await staffWithStepUp('finance');
  await database.query(`INSERT INTO sec_people(alias,person_id,audience,role,org,team)
    VALUES ('finance_worker_check','finance_worker_check','staff','finance','north','coast')`);
  const temporaryChecker = await staffWithStepUp('finance_worker_check');

  const bookingIds = {};
  for (const scenario of ['assignment', 'checker', 'binding', 'version', 'posted']) {
    bookingIds[scenario] = await buy(buyer, 'hotel-refund');
  }
  await drain();
  const approved = {};
  for (const [scenario, booking] of Object.entries(bookingIds)) {
    const reviewer = scenario === 'checker' || scenario === 'posted' ? temporaryChecker : checker;
    const pending = await refundRequestFor(booking, support, reviewer);
    const path = '/v1/staff/refunds/' + pending.id;
    if (scenario === 'binding') {
      const changed = await request(path, { token: reviewer, body: {
        action: 'approve_or_reject', decision: 'approve', version: pending.version, amountMinor: 1101,
      } });
      assert.equal(changed.status, 409);
      assert.equal(changed.data.error.code, 'BINDING_CHANGED');
      assert.equal((await request(path, { token: reviewer })).data.status, 'pending');
    }
    const result = await request(path, { token: reviewer, body: {
      action: 'approve_or_reject', decision: 'approve', version: pending.version,
    } });
    assert.equal(result.status, 200);
    const { rows: [refund] } = await database.query('SELECT * FROM travel_refunds WHERE external_request_id=$1', [pending.id]);
    assert.equal(refund.status, 'pending');
    assert.equal(refund.amount_minor, 1100);
    assert.equal(refund.beneficiary, 'original_tender');
    approved[scenario] = refund;
  }

  const casePath = '/v1/staff/cases/' + bookingIds.assignment.id;
  const { data: caseRecord } = await request(casePath, { token: manager });
  const reassigned = await request(casePath, { token: manager, body: {
    action: 'assign', version: caseRecord.version, target: 'support_peer',
  } });
  assert.equal(reassigned.status, 200);
  assert.equal((await request(casePath, { token: support })).status, 404);
  const provider = mockPayments(database);
  // Simulate a payment provider response committed before a local worker crash.
  const posted = await provider.refund(approved.posted);
  assert.equal(posted.amount_minor, 1100);
  const accessPath = '/v1/staff/access/finance_worker_check';
  const { data: staffRecord } = await request(accessPath, { token: admin });
  const revoked = await request(accessPath, { token: admin, body: {
    action: 'invite_suspend_revoke', version: staffRecord.version, decision: 'revoke',
  } });
  assert.equal(revoked.status, 200);
  assert.equal((await request('/v1/staff/refunds', { token: temporaryChecker })).status, 401);
  // A later revision invalidates the recorded approval even at the same amount.
  await database.query('UPDATE sec_refund_requests SET version=version+1 WHERE id::text=$1',[approved.version.external_request_id]);
  // Exercise a changed queued amount without mutating the original approval.
  await database.query('UPDATE travel_refunds SET amount_minor=amount_minor+1 WHERE id=$1', [approved.binding.id]);

  // The worker's payment port is the synthetic PaymentProvider adapter with a spy on refund (port shape: refundId).
  const paymentCalls = [];
  const paymentPort = mockPaymentProvider({ db: database, webhookSecret: config.webhookSecret });
  const guardedWorker = orderWorker(database, security, { logger, config, payments: {
    ...paymentPort,
    refund(request, context) {
      paymentCalls.push(request.refundId);
      return paymentPort.refund(request, context);
    },
  } });

  for (const _ of Object.values(approved)) assert.equal(await guardedWorker.runOnce(now), true);
  assert.equal(await guardedWorker.runOnce(now), false);
  assert.deepEqual(paymentCalls, []);
  for (const scenario of ['assignment', 'checker', 'binding', 'version']) {
    const refund = approved[scenario];
    const { rows: [status] } = await database.query(
      'SELECT r.status refund,o.status job,o.safe_code FROM travel_refunds r JOIN travel_outbox o ON o.refund_id=r.id WHERE r.id=$1', [refund.id]);
    assert.deepEqual(status, { refund:'rejected', job:'done', safe_code:'REFUND_APPROVAL_REVOKED' }, scenario);
    assert.equal((await database.query('SELECT 1 FROM mock_payment_refunds WHERE booking_id=$1', [refund.booking_id])).rowCount, 0, scenario);
    assert.equal((await database.query(`SELECT 1 FROM travel_operational_events
      WHERE booking_id=$1 AND event_code='REFUND_APPROVAL_REVOKED'`, [refund.booking_id])).rowCount, 1, scenario);
    const trip = await request('/v1/trips/' + refund.booking_id, { token: buyer });
    assert.equal(trip.data.refundedMinor, 0, scenario);
  }

  const settled = approved.posted;
  await database.query("UPDATE travel_outbox SET status='pending' WHERE refund_id=$1", [settled.id]);
  assert.equal(await guardedWorker.runOnce(now), true);
  assert.deepEqual(paymentCalls, []);
  assert.equal((await database.query('SELECT 1 FROM mock_payment_refunds WHERE booking_id=$1', [settled.booking_id])).rowCount, 1);
  assert.equal((await database.query('SELECT status FROM travel_refunds WHERE id=$1', [settled.id])).rows[0].status, 'settled');
  assert.equal((await request('/v1/trips/' + settled.booking_id, { token: buyer })).data.refundedMinor, 1100);
});

test('identity endpoints throttle per source with 429 RATE_LIMITED and bound concurrent password hashing', async () => {
  // A second API instance that trusts one proxy hop, so each test source is a distinct X-Forwarded-For address.
  const proxied = bookingApi(database, { ...config, trustProxy: true }, logger);
  await new Promise(resolve => proxied.listen(0, '127.0.0.1', resolve));
  const base = 'http://127.0.0.1:' + proxied.address().port;
  const from = async (source, path, body) => {
    const response = await fetch(base + path, { method: 'POST', body: JSON.stringify(body),
      headers: { 'Content-Type': 'application/json', 'X-Forwarded-For': '203.0.113.250, ' + source } });
    return { status: response.status, data: await response.json() };
  };
  try {
    for (let attempt = 1; attempt <= 10; attempt++) {
      assert.equal((await from('198.51.100.7', '/v1/travelers', { email: 'not-an-email', password: 'x' })).status, 400);
    }
    const limited = await from('198.51.100.7', '/v1/travelers', { email: 'not-an-email', password: 'x' });
    assert.equal(limited.status, 429);
    assert.equal(limited.data.error.code, 'RATE_LIMITED');
    assert.match(limited.data.error.message, /Try again in [0-9]+ seconds?/);
    assert.equal((await from('198.51.100.8', '/v1/travelers', { email: 'not-an-email', password: 'x' })).status, 400);

    for (let attempt = 1; attempt <= 30; attempt++) {
      assert.equal((await from('198.51.100.9', '/v1/session/password', { email: 'nobody@example.invalid' })).status, 400);
    }
    const password = await from('198.51.100.9', '/v1/session/password', { email: 'nobody@example.invalid' });
    assert.deepEqual([password.status, password.data.error.code], [429, 'RATE_LIMITED']);
    assert.equal((await from('198.51.100.10', '/v1/session/password', { email: 'nobody@example.invalid' })).status, 400);

    // POST /v1/session: 60 sign-in attempts per source per minute, then 429 without touching the database.
    for (let attempt = 1; attempt <= 60; attempt++) {
      assert.equal((await from('198.51.100.13', '/v1/session', { audience: 'traveler', alias: 'traveler_unknown' })).status, 401);
    }
    const signIn = await from('198.51.100.13', '/v1/session', { audience: 'traveler', alias: 'traveler_A' });
    assert.deepEqual([signIn.status, signIn.data.error.code], [429, 'RATE_LIMITED']);
    assert.equal((await from('198.51.100.14', '/v1/session', { audience: 'traveler', alias: 'traveler_A' })).status, 200);

    // Challenge spam for one alias from one source stays under the per-alias cap of open challenges.
    await staff('support');
    let issued = 0;
    for (let attempt = 1; attempt <= 12; attempt++) {
      const spam = await from('198.51.100.11', '/v1/session/challenge', { purpose: 'sign_in', alias: 'support' });
      if (spam.status === 200) issued++;
      else assert.deepEqual([spam.status, spam.data.error.code], [429, 'RATE_LIMITED']);
    }
    assert.equal(issued, 8);
    assert.equal((await from('198.51.100.12', '/v1/session/challenge', { purpose: 'sign_in', alias: 'support' })).status, 200);

    const peakBefore = hashQueue.stats().peak;
    assert.ok(peakBefore <= 2);
    const suffix = randomBytes(3).toString('hex');
    const created = await Promise.all([1, 2, 3, 4, 5].map(index => from('198.51.100.' + (20 + index), '/v1/travelers', {
      email: `parallel.${index}.${suffix}@example.invalid`, password: 'amber meadow transit ' + suffix + index })));
    assert.deepEqual(created.map(result => result.status), [201, 201, 201, 201, 201]);
    assert.ok(hashQueue.stats().peak <= 2, 'More than two password derivations ran at once.');
    assert.equal(hashQueue.stats().active, 0);
  } finally {
    await new Promise(resolve => proxied.close(resolve));
    tick(120_001);
  }
});
