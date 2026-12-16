import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { createEnvLocalKeyProvider } from '../integrations/keys/env-local.mjs';
import { assertKeyProvider } from '../integrations/keys/port.mjs';
import { parseEmail } from './email.mjs';
import { isSafeName } from './names.mjs';
import { enrollStaff, issueChallenge, verifyStaffAssertion } from './passkeys.mjs';
import { allRoles, policy } from './policy.mjs';
import { identityThrottle, requestSource, targetKey } from './throttle.mjs';

// `field`, when given, names the request field a 4xx validation error refers to (rendered as Error.error.field).
export function fail(status, code, message = 'This action is unavailable.', field) {
  const err = new Error(message);
  Object.assign(err, { status, statusCode: status, code });
  if (typeof field === 'string') err.details = { field };
  throw err;
}
// The isolated synthetic environment: never a production process, always explicit.
export function syntheticEnvironment(env = process.env) {
  return env.NODE_ENV !== 'production' && env.DJL_ENVIRONMENT !== 'production' && env.DJL_LOCAL_MODE === 'synthetic';
}
export function localOnly() {
  if (!syntheticEnvironment()) {
    fail(503, 'MOCK_DISABLED', 'The synthetic identity provider requires the isolated local environment.');
  }
}
// config.identity.passwordAuth is true, false or absent. Only a real boolean counts:
// any other value is treated as absent, which keeps the synthetic-only rule.
export function passwordAuthSetting(config) {
  const setting = config?.identity?.passwordAuth;
  return typeof setting === 'boolean' ? setting : undefined;
}
// Email and password sign-up and sign-in. Explicitly on: available in any environment
// (still rate limited, with bounded hashing). Explicitly off: refused everywhere.
// Absent: available only in the synthetic environment, as before the setting existed.
export function requirePasswordAuth(config) {
  const setting = passwordAuthSetting(config);
  if (setting === true) return;
  if (setting === false) fail(403, 'PASSWORD_AUTH_DISABLED', 'Email and password sign-in is not available. Use another way to sign in.');
  localOnly();
}
const digest = value => createHash('sha256').update(value).digest();
export function tokenDigest(request) {
  const header = request.headers?.authorization || '';
  if (!/^Bearer [a-f0-9]{64}$/.test(header)) fail(401, 'SIGN_IN_REQUIRED', 'Sign in to continue.');
  return digest(header.slice(7));
}
// `method`, when given, also requires the session to have been opened that way.
export async function authenticate({ request, database, audience, method, now = new Date() }) {
  const token = tokenDigest(request);
  const result = await database.query(`
    UPDATE sec_sessions s SET last_seen=$2 FROM sec_people p
    WHERE digest=$1 AND p.alias=s.alias AND p.active AND p.version=s.person_version
      AND s.audience=p.audience AND ($3::text IS NULL OR s.audience=$3)
      AND (s.audience='traveler' OR s.authentication_method='staff_passkey')
      AND ($4::text IS NULL OR s.authentication_method=$4)
      AND (p.grant_until IS NULL OR p.grant_until>$2)
      AND s.created_at+INTERVAL '8 hours'>$2
      AND s.last_seen+INTERVAL '15 minutes'>$2
    RETURNING p.*,s.step_at`,[token,now,audience || null,method || null]);
  if (!result.rowCount) fail(401,'SESSION_UNAVAILABLE','Sign in again to continue.');
  const p=result.rows[0];
  const validRole = p.audience === 'traveler' ? p.role === 'traveler'
    : p.audience === 'staff' && allRoles.includes(p.role);
  if (!validRole || (audience && p.audience !== audience) || !p.alias) {
    fail(401,'SESSION_UNAVAILABLE','Sign in again to continue.');
  }
  return {...p,id:p.alias};
}
export async function openSession(c, p, method, now) {
  const token = randomBytes(32).toString('hex');
  await c.query(
    `INSERT INTO sec_sessions(digest,alias,audience,person_version,created_at,last_seen,authentication_method)
     VALUES ($1,$2,$3,$4,$5,$5,$6)`,
    [digest(token),p.alias,p.audience,p.version,now,method]);
  return token;
}
export function requireFresh(p, now) {
  if (!p.step_at || +now < +p.step_at || +now - +p.step_at >= 300_000) fail(403,'STEP_UP_REQUIRED','Confirm your staff session to continue.');
}
export async function transaction(db, fn) {
  const c=await db.connect();
  try { await c.query('BEGIN');const result=await fn(c);await c.query('COMMIT');return result; }
  catch(e) { await c.query('ROLLBACK');throw e; }
  finally { c.release(); }
}
const auditActions = new Set([...Object.keys(policy), 'staff_request', 'session_open', 'session_close',
  'fixture_session_idle','fixture_supersede_refund','fixture_repeat_callback','fixture_expire_hold','fixture_refund_outage','fixture_restore_refunds','fixture_qa_cleanup','staff_step_up', 'passkey_enroll', 'passkey_challenge', 'profile_consent', 'profile_read', 'booking_purchase',
  'cancellation_accepted', 'operation_review', 'operation_redrive', 'traveler_signup']);
const auditReasons = new Set(['identity_rejected', 'passkey_verified', 'synthetic_identity', 'password_verified', 'self_registration',
  'EMAIL_UNAVAILABLE', 'ACCOUNT_LOCKED', 'INVALID_DETAILS', 'proof_rejected', 'logout',
  'independent_recovery', 'recovery_rejected', 'opt_in', 'erase', 'quote_confirmed', 'synthetic_recovery',
  'itinerary_verified','payment_verified','identity_mismatch','unable_to_verify','operator_assessment','supplier_disruption','incorrect_charge','synthetic_drill','eligible', 'fixture_decline', 'manual_review',
  // QA cleanup (infra/local/qa-cleanup-holds.mjs and the cleanup at the end of each QA run) declines held QA bookings.
  'fixture_qa_cleanup', 'high_velocity', 'decision_unavailable', 'RISK_UNAVAILABLE',
  'scoped_query', 'case_note', 'contact_followup', 'support_reply', 'support_resolved', 'reassign', 'service_adjustment',
  'release', 'decline', 'approve', 'reject', 'request', 'invite', 'suspend', 'revoke',
  'MOCK_PROVIDER_OUTAGE', 'PROVIDER_UNAVAILABLE', 'UNAVAILABLE', 'SESSION_UNAVAILABLE', 'SIGN_IN_REQUIRED',
  'ACTION_DENIED', 'STEP_UP_REQUIRED', 'STALE_VERSION', 'INVALID_COMMAND', 'METHOD_UNAVAILABLE',
  'INVALID_QUERY', 'LOOKUP_LIMIT', 'PURPOSE_REQUIRED', 'CONTACT_UNAVAILABLE', 'ACCESS_DENIED', 'LAST_ADMIN',
  'GRANT_DENIED', 'GRANT_CONFLICT', 'INVALID_ALIAS', 'INVALID_NOTE', 'INVALID_REFUND', 'DECISION_REQUIRED',
  'APPROVAL_DENIED', 'BINDING_CHANGED', 'REFUND_LIMIT', 'STALE_REQUEST', 'REFUND_APPROVAL_REQUIRED', 'TRIP_NOT_SERVICEABLE']);
const auditRoles = new Set([...allRoles, 'traveler', 'service']);
// Read-only views of the audit allowlists for parity checks.
export const isAuditAction = name => auditActions.has(name);
export const isAuditReason = code => auditReasons.has(code);
const auditOutcomes = new Set(['allow', 'deny', 'hold', 'decline', 'review']);
const internalActors = new Set(['local_operator', 'local_worker']);
const staticObjects = new Set(['cases', 'risk', 'refunds', 'access', 'audit', 'workspace']);
const opaqueObject = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$|^[0-9]{1,18}$/;

export async function writeAudit(c, { actorId, role, action, objectId, reasonCode, outcome, now, details = {} }) {
  const safeDetails = {};
  if (['release','decline'].includes(details.decision)) safeDetails.decision=details.decision;
  for (const field of ['version', 'amountMinor']) {
    if (Number.isSafeInteger(details[field]) && details[field] >= 0) safeDetails[field] = details[field];
  }
  if (typeof details.currency === 'string' && /^(CAD|USD)$/.test(details.currency)) safeDetails.currency = details.currency;
  if (details.beneficiary === 'original_tender') safeDetails.beneficiary = details.beneficiary;
  if (typeof details.bookingId === 'string' && opaqueObject.test(details.bookingId)) safeDetails.bookingId = details.bookingId;
  for (const field of ['maker', 'checker', 'previousAssignee', 'assignee']) {
    if (typeof details[field] !== 'string') continue;
    const { rowCount } = await c.query('SELECT 1 FROM sec_people WHERE alias=$1', [details[field]]);
    if (rowCount) safeDetails[field] = details[field];
  }
  // The supplied values are either fixed server codes, database references or opaque identifiers.
  await c.query(`INSERT INTO sec_audit(org,team,actor,role,action,object_id,reason_code,outcome,recorded_at,details)
    SELECT coalesce(p.org,'system'),coalesce(p.team,'system'),coalesce(p.alias,$8),
      CASE WHEN p.alias IS NOT NULL OR $8<>'anonymous' THEN $2 ELSE 'anonymous' END,$3,
      CASE WHEN $4::text IS NOT NULL AND (p.alias=$4 OR t.alias IS NOT NULL OR $9) THEN $4 ELSE 'redacted' END,$5,$6,$7,$10
    FROM (SELECT 1) entry LEFT JOIN sec_people p ON p.alias=$1 LEFT JOIN sec_people t ON t.alias=$4`,
    [typeof actorId === 'string' ? actorId : null, auditRoles.has(role) ? role : 'anonymous',
      auditActions.has(action) ? action : 'staff_request', typeof objectId === 'string' ? objectId : null,
      auditReasons.has(reasonCode) ? reasonCode : 'redacted', auditOutcomes.has(outcome) ? outcome : 'deny',
      now || new Date(), internalActors.has(actorId) ? actorId : 'anonymous',
      typeof objectId === 'string' && (opaqueObject.test(objectId) || staticObjects.has(objectId)), safeDetails]);
}
// Field envelopes: a fresh data key per field, wrapped by the key provider port.
// The default is the synthetic env-local emulator; the composition root can
// install a configured provider with useKeyProvider() at boot.
let keyProvider;
export function useKeyProvider(provider) {
  keyProvider = provider === undefined ? undefined : assertKeyProvider(provider);
}
function keys() {
  keyProvider ??= assertKeyProvider(createEnvLocalKeyProvider());
  return keyProvider;
}
export function activeKeyVersion() {
  return keys().activeVersion();
}
function seal(key, text, aad) {
  const iv=randomBytes(12), cipher=createCipheriv('aes-256-gcm',key,iv,{authTagLength:16});
  cipher.setAAD(Buffer.from(aad));
  const payload=Buffer.concat([cipher.update(text),cipher.final()]);
  return {nonce:iv.toString('base64'),tag:cipher.getAuthTag().toString('base64'),ciphertext:payload.toString('base64')};
}
function open(key, box, aad) {
  const nonce=Buffer.from(box.nonce,'base64');
  if(nonce.length!==12) throw new Error();
  const cipher=createDecipheriv('aes-256-gcm',key,nonce,{authTagLength:16});
  cipher.setAAD(Buffer.from(aad));cipher.setAuthTag(Buffer.from(box.tag,'base64'));
  return Buffer.concat([cipher.update(Buffer.from(box.ciphertext,'base64')),cipher.final()]);
}
export function encryptField({recordId,field,value}) {
  const provider=keys(), version=provider.activeVersion(), data=randomBytes(32);
  const context=JSON.stringify(['djl-v1',recordId,field,version]);
  try {return {version,wrappedKey:provider.wrap({version,dataKey:data,context}),...seal(data,Buffer.from(value),'field'+context)};}
  finally {data.fill(0);}
}
export function decryptField({recordId,field,envelope}) {
  const version=envelope?.version;
  const context=JSON.stringify(['djl-v1',recordId,field,version]);
  // The provider reports KEY_UNAVAILABLE or KEY_CONTEXT_INVALID for the wrapped key itself.
  const data=keys().unwrap({version,box:envelope?.wrappedKey,context});
  try {return open(data,envelope,'field'+context).toString('utf8');}
  catch {fail(503,'KEY_CONTEXT_INVALID');}
  finally {data.fill(0);}
}
// Prior bookings by one owner in the previous minute that put the next one on hold.
export const defaultVelocityLimit = 12;
const riskTestKnobs = ['DJL_VELOCITY_LIMIT', 'DJL_RISK_UNAVAILABLE'];
// The risk thresholds in force. DJL_VELOCITY_LIMIT and DJL_RISK_UNAVAILABLE are synthetic
// test knobs. Outside the synthetic environment (or when config says production) they are
// refused: their presence fails closed, holding every booking for review, so a stray
// variable can never loosen risk checks. `refused` names them for diagnostics.
export function riskSettings(env = process.env, config) {
  const present = riskTestKnobs.filter(name => env[name] !== undefined && env[name] !== '');
  if (config?.environment === 'production' || !syntheticEnvironment(env)) {
    return { limit: defaultVelocityLimit, failClosed: present.length > 0, refused: present };
  }
  const limit = Number(env.DJL_VELOCITY_LIMIT ?? defaultVelocityLimit);
  return { limit, failClosed: env.DJL_RISK_UNAVAILABLE === '1' || !Number.isSafeInteger(limit) || limit < 1, refused: [] };
}
export async function evaluateRisk({connection,ownerId,kind,totalMinor,scenario,now,config}) {
  const {limit,failClosed}=riskSettings(process.env,config);
  if(failClosed) return {decision:'hold',reason:'decision_unavailable'};
  if(scenario==='risk_decline') return {decision:'decline',reason:'fixture_decline'};
  const {rows}=await connection.query("SELECT count(*)::int AS n FROM travel_bookings WHERE owner_id=$1 AND created_at BETWEEN $2::timestamptz - interval '1 minute' AND $2",[ownerId,now]);
  if (scenario==='high_velocity' || rows[0].n>=limit) return {decision:'hold',reason:'high_velocity'};
  if (scenario==='risk_hold') return {decision:'hold',reason:'manual_review'};
  return {decision:'allow',reason:'eligible'};
}
const accountFields = ['saved', 'name', 'email'];
const maxName = 254;
// A saved name follows the platform's one name rule (security/names.mjs): no Cc, Cf, Zl, Zp or lone surrogates.
export { isSafeName };
// PUT /v1/account body: only the consent flag and the two saved details. Details are
// read only when saving; on erase they are ignored. Returns the values to store.
export function readAccountUpdate(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) fail(400, 'CONSENT_REQUIRED', 'Choose whether to save your details.');
  if (Object.keys(body).some(key => !accountFields.includes(key))) fail(400, 'INVALID_DETAILS', 'This request has an unsupported field.');
  if (typeof body.saved !== 'boolean') fail(400, 'CONSENT_REQUIRED', 'Choose whether to save your details.');
  if (!body.saved) return { saved: false };
  const name = typeof body.name === 'string' && body.name.length <= maxName ? body.name.trim() : '';
  if (!name || !isSafeName(name)) fail(400, 'INVALID_DETAILS', 'Enter a name of up to 254 characters.', 'name');
  const email = parseEmail(body.email);
  if (!email) fail(400, 'INVALID_DETAILS', 'Enter a valid email address.', 'email');
  return { saved: true, name, email };
}
const identityPaths = ['/v1/session', '/v1/session/challenge', '/v1/session/enroll', '/v1/session/step-up', '/v1/account'];
// POST /v1/session/step-up carries a passkey assertion (contract Assertion, additionalProperties false).
export const assertionFields = Object.freeze(['challengeId', 'credentialId', 'clientData', 'authenticatorData', 'signature', 'userHandle']);
export async function identityRoute({request,method,path,body,database,config,now=new Date()}) {
  if (!identityPaths.includes(path)) return null;
  // Reading or closing a session and the saved account also serve password sessions when
  // password auth is explicitly on, in any environment. Every route that opens a session
  // through the synthetic or passkey emulator stays local only.
  const signedInRoute = path === '/v1/account' || (path === '/v1/session' && (method === 'GET' || method === 'DELETE'));
  if (!signedInRoute || passwordAuthSetting(config) !== true) localOnly();
  // Outside the synthetic environment the only sessions are traveler password sessions.
  const scope = syntheticEnvironment() ? {} : { audience: 'traveler', method: 'traveler_password' };
  if (path === '/v1/session/challenge' || path === '/v1/session/enroll') {
    if (method !== 'POST') fail(405, 'METHOD_UNAVAILABLE');
    return path.endsWith('challenge') ? issueChallenge({request,database,body,now,config}) : enrollStaff({database,body,now,config});
  }
  if (path === '/v1/session' && method === 'POST') {
    // Charged before the body is read, so malformed or wrong-proof attempts spend the budget too.
    identityThrottle(config).check([['sessionPerSource', requestSource(request, config)]], now);
    if (!body || typeof body !== 'object' || Array.isArray(body) ||
        !['staff','traveler'].includes(body.audience) || typeof body.alias !== 'string' || body.alias.length > 40 ||
        Object.keys(body).some(key => !['alias','audience','proof'].includes(key))) fail(400,'INVALID_FIXTURE');
    const session = await transaction(database, async c => {
      // The alias-only traveler sign-in serves seeded fixture travelers. A traveler who has a password (a self-created
      // account) signs in with it (POST /v1/session/password): the alias alone is refused like an unknown alias.
      const { rows: [p] } = await c.query(
        `SELECT * FROM sec_people WHERE alias=$1 AND audience=$2 AND active AND role<>'unassigned'
         AND (grant_until IS NULL OR grant_until>$3)
         AND ($2<>'traveler' OR NOT EXISTS (SELECT 1 FROM sec_traveler_credentials k WHERE k.alias=sec_people.alias)) FOR UPDATE`,
        [body.alias,body.audience,now]);
      if (!p || p.audience === 'staff' && !await verifyStaffAssertion(c, { body: body.proof, person: p, purpose: 'sign_in', now, config })) {
        await writeAudit(c, {actorId:p?.alias,role:p?.role,action:'session_open',reasonCode:'identity_rejected',outcome:'deny',now});
        return null;
      }
      const token = await openSession(c, p, p.audience==='staff'?'staff_passkey':'synthetic_traveler', now);
      await writeAudit(c, {actorId:p.alias,role:p.role,action:'session_open',objectId:p.alias,
        reasonCode:p.audience === 'staff' ? 'passkey_verified' : 'synthetic_identity',outcome:'allow',now});
      return {alias:p.alias,audience:p.audience,role:p.role,token};
    });
    if (!session) fail(401, 'SESSION_UNAVAILABLE', 'Check the account and passkey, then try again.');
    return {status:200,body:session};
  }
  if (path.endsWith('step-up') && method === 'POST') {
    const bearer = request.headers?.authorization;
    const limits = [['stepUpPerSource', requestSource(request, config)]];
    if (typeof bearer === 'string' && /^Bearer [a-f0-9]{64}$/.test(bearer)) limits.push(['stepUpPerSession', targetKey(bearer.slice(7))]);
    identityThrottle(config).check(limits, now);
    // Charged first, like sign-in. Any field outside the assertion is refused before the session or a challenge is read.
    if (Object.keys(body ?? {}).some(key => !assertionFields.includes(key))) fail(400, 'INVALID_COMMAND');
    const verified = await transaction(database, async c => {
      const p = await authenticate({request,database:c,audience:'staff',now});
      const { rowCount } = await c.query('SELECT 1 FROM sec_people WHERE alias=$1 AND version=$2 AND active FOR UPDATE', [p.alias,p.version]);
      const sessionDigest = tokenDigest(request);
      const ok = rowCount === 1 && await verifyStaffAssertion(c, {body,person:p,purpose:'step_up',now,sessionDigest,config});
      if (ok) await c.query('UPDATE sec_sessions SET step_at=$1 WHERE digest=$2', [now,sessionDigest]);
      await writeAudit(c, {actorId:p.alias,role:p.role,action:'staff_step_up',objectId:p.alias,
        reasonCode:ok ? 'passkey_verified' : 'proof_rejected',outcome:ok ? 'allow' : 'deny',now});
      return ok;
    });
    if (!verified) fail(403,'STEP_UP_REQUIRED','Verify your passkey to continue.');
    return {status:200,body:{}};
  }
  if (path === '/v1/session' && method === 'DELETE') {
    await transaction(database, async c => {
      const p = await authenticate({request,database:c,now,...scope});
      await c.query('DELETE FROM sec_sessions WHERE digest=$1', [tokenDigest(request)]);
      await writeAudit(c, {actorId:p.alias,role:p.role,action:'session_close',objectId:p.alias,
        reasonCode:'logout',outcome:'allow',now});
    });
    return {status:200,body:{}};
  }
  const p=await authenticate({request,database,now,method:scope.method,
    audience:path==='/v1/account'?'traveler':path.endsWith('step-up')?'staff':scope.audience});
  if(path==='/v1/session'&&method==='GET') return {status:200,body:{alias:p.alias,audience:p.audience,role:p.role}};
  if(path==='/v1/account'){
    if(method==='GET') return transaction(database,async c=>{
      const {rows:[row]}=await c.query('SELECT fields FROM sec_accounts WHERE alias=$1',[p.alias]);
      const profile={saved:!!row};
      for(const field of ['name','email']){
        if (row?.fields[field]) profile[field]=decryptField({recordId:p.alias,field,envelope:row.fields[field]});
      }
      await writeAudit(c,{actorId:p.alias,role:p.role,action:'profile_read',objectId:p.alias,
        reasonCode:'scoped_query',outcome:'allow',now});
      return {status:200,body:profile};
    });
    if(method==='PUT'){
      const update=readAccountUpdate(body);
      const fields={};
      if(update.saved) for(const f of ['name','email']) fields[f]=encryptField({recordId:p.alias,field:f,value:update[f]});
      await transaction(database,async c=>{
        if(update.saved) await c.query(
          `INSERT INTO sec_accounts(alias,fields,renewed_at) VALUES ($1,$2,$3) ON CONFLICT(alias) DO UPDATE
           SET fields=EXCLUDED.fields,generation=EXCLUDED.generation,renewed_at=EXCLUDED.renewed_at`,[p.alias,fields,now]);
        else await c.query('DELETE FROM sec_accounts WHERE alias=$1',[p.alias]);
        await writeAudit(c,{actorId:p.alias,role:p.role,action:'profile_consent',objectId:p.alias,reasonCode:update.saved?'opt_in':'erase',outcome:'allow',now});
      });
      return {status:200,body:update};
    }
  }
  fail(405,'METHOD_UNAVAILABLE');
}
