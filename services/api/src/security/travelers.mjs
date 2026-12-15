import { acceptStep, factorKey, base32 } from './totp.mjs';
import { authenticate, tokenDigest } from './core.mjs';
// Self-service traveler accounts with an email and password. Available in the synthetic
// environment, and in any environment when config.identity.passwordAuth is true.
// Staff accounts are never created here: staff are invited and approved in the staff console.
import { createHmac, randomBytes, randomInt, scrypt, timingSafeEqual } from 'node:crypto';
import { fail, openSession, requirePasswordAuth, transaction, writeAudit } from './core.mjs';
import { maxRawEmail, parseEmail } from './email.mjs';
import { identityThrottle, requestSource } from './throttle.mjs';
import { createWorkQueue } from './work-queue.mjs';

// OWASP Password Storage Cheat Sheet scrypt baseline: N=2^17, r=8, p=1.
const cost = { log2N: 17, r: 8, p: 1 };
const keyLength = 32;
const maxAttempts = 10;
const lockMs = 15 * 60_000;
// New travelers join the default service region so support and risk staff can service their bookings.
const serviceRegion = { org: 'north', team: 'coast' };
const aliasAlphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const common = new Set(['passwordpassword', 'password1234567', '123456789012345', '1234567890123456',
  'qwertyuiopasdfg', 'qwertyuiopasdfgh', 'iloveyouiloveyou', 'letmeinletmein1', 'correcthorsebatterystaple']);

// Each derivation needs about 128 MiB and a libuv worker thread. Running at most
// two at once keeps memory bounded and leaves threads for DNS, files and crypto.
export const hashQueue = createWorkQueue({ maxConcurrent: 2, maxQueue: 32, queueTimeoutMs: 10_000 });
// Stored verifiers outside these bounds are treated as invalid, never derived.
const verifierBounds = { log2N: [14, 20], r: [1, 16], p: [1, 4] };

function derive(password, salt, { log2N, r, p }) {
  return hashQueue.run(() => new Promise((resolve, reject) => scrypt(password, salt, keyLength,
    { N: 2 ** log2N, r, p, maxmem: 256 * 1024 * 1024 }, (error, key) => error ? reject(error) : resolve(key))));
}
async function createVerifier(password) {
  const salt = randomBytes(16);
  const key = await derive(password, salt, cost);
  return ['scrypt', cost.log2N, cost.r, cost.p, salt.toString('base64'), key.toString('base64')].join('$');
}
async function verify(password, verifier) {
  const [scheme, log2N, r, p, salt, expected] = String(verifier).split('$');
  if (scheme !== 'scrypt') return false;
  const params = { log2N: +log2N, r: +r, p: +p };
  if (Object.entries(verifierBounds).some(([name, [min, max]]) =>
    !Number.isInteger(params[name]) || params[name] < min || params[name] > max)) return false;
  const wanted = Buffer.from(expected, 'base64');
  const actual = await derive(password, Buffer.from(salt, 'base64'), params);
  return wanted.length === actual.length && timingSafeEqual(wanted, actual);
}
// Unknown emails still pay for one derivation so response time does not reveal which accounts exist.
let decoy;
async function decoyVerify(password) {
  if (!decoy) {
    decoy = createVerifier(randomBytes(24).toString('base64'));
    decoy.catch(() => { decoy = undefined; });
  }
  await verify(password, await decoy);
  return false;
}

const maxRawPassword = 512;
function invalid(message) { fail(400, 'INVALID_DETAILS', message); }
export function readInput(body) {
  if (!body || typeof body !== 'object' || Array.isArray(body) || Object.keys(body).some(key => !['email', 'password'].includes(key))) invalid('This request has an unsupported field.');
  if (typeof body.email !== 'string' || typeof body.password !== 'string') invalid('Enter an email and a password.');
  // Bound raw input before Unicode normalization so oversized values cost nothing.
  if (body.email.length > maxRawEmail) invalid('Enter a valid email address.');
  if (body.password.length > maxRawPassword) invalid('Use 128 characters or fewer for your password.');
  // The keyed lookup uses the lower-cased address, so sign-in is not case sensitive.
  const email = parseEmail(body.email)?.toLowerCase();
  if (!email || email.length > 254) invalid('Enter a valid email address.');
  const password = body.password.normalize('NFKC');
  return { email, password, length: [...password].length };
}
function lookupToken(config, email) {
  if (!Buffer.isBuffer(config?.lookupKey) || config.lookupKey.length !== 32) fail(503, 'KEY_UNAVAILABLE');
  return createHmac('sha256', config.lookupKey).update('traveler-email:' + email).digest();
}
export function checkNewPassword({ email, password, length }) {
  if (length < 15) invalid('Use at least 15 characters for your password.');
  if (length > 128) invalid('Use 128 characters or fewer for your password.');
  const folded = password.toLowerCase();
  const local = email.split('@')[0];
  if (common.has(folded.replace(/\s+/g, '')) || new Set(folded).size < 4 || (local.length > 3 && folded.includes(local))) {
    invalid('Choose a less predictable password. A short phrase of unrelated words works well.');
  }
}
function newAlias() {
  let suffix = '';
  for (let index = 0; index < 6; index++) suffix += aliasAlphabet[randomInt(aliasAlphabet.length)];
  return 'traveler_' + suffix;
}
async function audit(database, entry) {
  await transaction(database, c => writeAudit(c, entry));
}

async function createTraveler({ body, database, config, now }) {
  const input = readInput(body);
  checkNewPassword(input);
  const lookup = lookupToken(config, input.email);
  const verifier = await createVerifier(input.password);
  const created = await transaction(database, async c => {
    const { rowCount: taken } = await c.query('SELECT 1 FROM sec_traveler_credentials WHERE email_lookup=$1 FOR UPDATE', [lookup]);
    if (taken) return null;
    let person;
    for (let attempt = 0; attempt < 5 && !person; attempt++) {
      const alias = newAlias();
      ({ rows: [person] } = await c.query(
        `INSERT INTO sec_people(alias,person_id,audience,role,org,team) VALUES ($1,$1,'traveler','traveler',$2,$3)
         ON CONFLICT DO NOTHING RETURNING *`, [alias, serviceRegion.org, serviceRegion.team]));
    }
    if (!person) fail(503, 'UNAVAILABLE', 'The account could not be created. Try again.');
    const { rowCount } = await c.query(
      `INSERT INTO sec_traveler_credentials(alias,email_lookup,password_verifier,created_at) VALUES ($1,$2,$3,$4)
       ON CONFLICT (email_lookup) DO NOTHING`, [person.alias, lookup, verifier, now]);
    if (!rowCount) fail(409, 'EMAIL_UNAVAILABLE', 'An account already uses this email. Sign in instead.');
    await writeAudit(c, { actorId: person.alias, role: 'traveler', action: 'traveler_signup', objectId: person.alias,
      reasonCode: 'self_registration', outcome: 'allow', now });
    const token = await openSession(c, person, 'traveler_password', now);
    await writeAudit(c, { actorId: person.alias, role: 'traveler', action: 'session_open', objectId: person.alias,
      reasonCode: 'password_verified', outcome: 'allow', now });
    return { alias: person.alias, audience: 'traveler', role: 'traveler', token };
  });
  if (!created) {
    await audit(database, { role: 'traveler', action: 'traveler_signup', reasonCode: 'EMAIL_UNAVAILABLE', outcome: 'deny', now });
    fail(409, 'EMAIL_UNAVAILABLE', 'An account already uses this email. Sign in instead.');
  }
  return { status: 201, body: created };
}

const rejectedMessage = 'Check your email and password, then try again.';
const isLocked = (row, now) => Boolean(row.locked_until) && +row.locked_until > +now;
// 429 TOO_MANY_ATTEMPTS with Retry-After: the whole seconds left on the lock (1 to 900).
export function lockedOut(lockedUntil, now) {
  const left = Math.ceil((+lockedUntil - +now) / 1000);
  const seconds = Number.isFinite(left) ? Math.max(1, Math.min(lockMs / 1000, left)) : lockMs / 1000;
  const error = new Error('Too many attempts. Wait 15 minutes, then try again.');
  Object.assign(error, { status: 429, statusCode: 429, code: 'TOO_MANY_ATTEMPTS', retryAfterSeconds: seconds,
    headers: { 'Retry-After': String(seconds) } });
  return error;
}

// The password is derived outside any transaction, so no pool connection or row lock
// is held while a derivation waits in the hash queue. The lockout is decided again
// under the row lock afterwards, from the current row:
// - failures are counted on the locked row, so parallel failures are never lost;
// - a lock set while this attempt was being checked wins, even over a correct password,
//   so parallel guesses gain nothing beyond the lockout budget;
// - a verifier that changed meanwhile is refused without counting.
async function signInWithPassword({ body, database, config, now }) {
  const {code,...credentials}=body ?? {};
  const input = readInput(credentials);
  if (input.length < 1 || input.length > 128) fail(401, 'SESSION_UNAVAILABLE', rejectedMessage);
  const lookup = lookupToken(config, input.email);
  const { rows: [seen] } = await database.query(
    `SELECT k.alias, k.password_verifier, k.locked_until FROM sec_traveler_credentials k
     JOIN sec_people p ON p.alias=k.alias WHERE k.email_lookup=$1 AND p.audience='traveler' AND p.active`, [lookup]);
  if (!seen) {
    await decoyVerify(input.password);
    await audit(database, { role: 'traveler', action: 'session_open', reasonCode: 'identity_rejected', outcome: 'deny', now });
    fail(401, 'SESSION_UNAVAILABLE', rejectedMessage);
  }
  if (isLocked(seen, now)) {
    await audit(database, { actorId: seen.alias, role: 'traveler', action: 'session_open', objectId: seen.alias,
      reasonCode: 'ACCOUNT_LOCKED', outcome: 'deny', now });
    throw lockedOut(seen.locked_until, now);
  }
  const matched = await verify(input.password, seen.password_verifier);
  const outcome = await transaction(database, async c => {
    const { rows: [row] } = await c.query(
      `SELECT p.*, k.factor_nonce, k.factor_step, k.password_verifier, k.failed_attempts, k.locked_until FROM sec_traveler_credentials k
       JOIN sec_people p ON p.alias=k.alias WHERE k.email_lookup=$1 AND p.audience='traveler' AND p.active
       FOR UPDATE OF k`, [lookup]);
    if (!row || row.alias !== seen.alias || row.password_verifier !== seen.password_verifier) {
      await writeAudit(c, { actorId: row?.alias, role: 'traveler', action: 'session_open', objectId: row?.alias,
        reasonCode: 'identity_rejected', outcome: 'deny', now });
      return { result: 'rejected' };
    }
    if (isLocked(row, now)) {
      await writeAudit(c, { actorId: row.alias, role: 'traveler', action: 'session_open', objectId: row.alias,
        reasonCode: 'ACCOUNT_LOCKED', outcome: 'deny', now });
      return { result: 'locked', lockedUntil: row.locked_until };
    }
    const enabled = row.factor_step != null;
    const step = enabled && matched ? acceptStep(factorKey(config,row.alias,row.factor_nonce), code, row.factor_step) : null;
    if (matched && enabled && code == null) return {result:'challenge'};
    if (!matched || (enabled && step == null)) {
      const failures = row.failed_attempts + 1;
      await c.query('UPDATE sec_traveler_credentials SET failed_attempts=$2,locked_until=$3 WHERE alias=$1',
        [row.alias, failures >= maxAttempts ? 0 : failures, failures >= maxAttempts ? new Date(+now + lockMs) : row.locked_until]);
      await writeAudit(c, { actorId: row.alias, role: 'traveler', action: 'session_open', objectId: row.alias,
        reasonCode: failures >= maxAttempts ? 'ACCOUNT_LOCKED' : 'identity_rejected', outcome: 'deny', now });
      return { result: 'rejected' };
    }
    if (enabled) await c.query('UPDATE sec_traveler_credentials SET factor_step=$2 WHERE alias=$1',[row.alias,step]);
    await c.query('UPDATE sec_traveler_credentials SET failed_attempts=0,locked_until=NULL WHERE alias=$1', [row.alias]);
    const token = await openSession(c, row, 'traveler_password', now);
    await writeAudit(c, { actorId: row.alias, role: 'traveler', action: 'session_open', objectId: row.alias,
      reasonCode: 'password_verified', outcome: 'allow', now });
    return { result: 'open', body: { alias: row.alias, audience: 'traveler', role: 'traveler', token } };
  });
  if (outcome.result === 'locked') throw lockedOut(outcome.lockedUntil, now);
  if (outcome.result === 'challenge') fail(400,'INVALID_DETAILS','Enter your authenticator code.','code');
  if (outcome.result !== 'open') fail(401, 'SESSION_UNAVAILABLE', rejectedMessage);
  return { status: 200, body: outcome.body };
}

export async function travelerRoute(ctx) {
  if (ctx.path === '/v1/account/authenticator') return manageFactor(ctx);
  if (ctx.path !== '/v1/travelers' && ctx.path !== '/v1/session/password') return null;
  // Production-capable only when config.identity.passwordAuth is true; see requirePasswordAuth.
  requirePasswordAuth(ctx.config);
  if (ctx.method !== 'POST') fail(405, 'METHOD_UNAVAILABLE');
  const signUp = ctx.path === '/v1/travelers';
  identityThrottle(ctx.config).check([[signUp ? 'signUpPerSource' : 'passwordPerSource', requestSource(ctx.request, ctx.config)]], ctx.now);
  return signUp ? createTraveler(ctx) : signInWithPassword(ctx);
}

async function manageFactor({request,database,config,now,body,method}) {
  if (method!=='GET' && method!=='POST') fail(405,'METHOD_UNAVAILABLE');
  if (method==='POST' && Object.keys(body??{}).some(k=>!['action','password','code'].includes(k))) invalid('Unexpected field.');
  requirePasswordAuth(config);
  const {alias}=await authenticate({request,database,now,audience:'traveler',method:'traveler_password'});
  const {rows:[seen]}=await database.query('SELECT password_verifier,factor_step FROM sec_traveler_credentials WHERE alias=$1',[alias]);
  if(!seen) fail(403,'PASSWORD_AUTH_DISABLED');
  if(method==='GET') return {status:200,body:{enabled:seen.factor_step!=null}};
  if(method!=='POST') fail(405,'METHOD_UNAVAILABLE');
  identityThrottle(config).check([['passwordPerSource',requestSource(request,config)]],now);
  if(Object.keys(body??{}).some(k=>!['action','password','code'].includes(k))) invalid('Unsupported field.');
  const {action,password,code}=body??{};
  if(!['begin','confirm','disable'].includes(action)) invalid('Choose a security action.');
  const matched=action==='confirm'||(typeof password==='string' && password.length<=maxRawPassword &&
    await verify(password.normalize('NFKC'),seen.password_verifier));
  const owner=tokenDigest(request);
  const result=await transaction(database,async c=>{
    const {rows:[row]}=await c.query('SELECT * FROM sec_traveler_credentials WHERE alias=$1 FOR UPDATE',[alias]);
    if(!row || row.password_verifier!==seen.password_verifier) return null;
    if(isLocked(row,now)) throw lockedOut(row.locked_until,now);
    const enabled=row.factor_step!=null;
    if(enabled!==(action==='disable')) return null;
    if(action==='begin' && matched){
      const nonce=randomBytes(32);
      await c.query('UPDATE sec_traveler_credentials SET factor_nonce=$2,factor_owner=$3,factor_pending_until=$4 WHERE alias=$1',
        [alias,nonce,owner,new Date(Date.now()+600000)]);
      return {enabled:false,secret:base32(factorKey(config,alias,nonce))};
    }
    if(action==='confirm' && (!row.factor_owner?.equals(owner)||+row.factor_pending_until<=Date.now())) return null;
    const step=matched && row.factor_nonce ? acceptStep(factorKey(config,alias,row.factor_nonce),code,row.factor_step) : null;
    if(step==null){
      const count=row.failed_attempts+1;
      await c.query('UPDATE sec_traveler_credentials SET failed_attempts=$2,locked_until=$3 WHERE alias=$1',
        [alias,count>=maxAttempts?0:count,count>=maxAttempts?new Date(+now+lockMs):null]);
      return null;
    }
    await c.query('UPDATE sec_traveler_credentials SET factor_nonce=$2,factor_step=$3,factor_pending_until=NULL,factor_owner=NULL,failed_attempts=0,locked_until=NULL WHERE alias=$1',
      [alias,enabled?null:row.factor_nonce,enabled?null:step]);
    await c.query('DELETE FROM sec_sessions WHERE alias=$1 AND digest<>$2',[alias,owner]);
    return {enabled:!enabled};
  });
  if(!result) invalid('Check your password and use a fresh code.');
  return {status:200,body:result};
}
