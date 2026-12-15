import { createHash, createHmac, randomBytes, randomUUID, timingSafeEqual } from 'node:crypto';
import { verifyAuthenticationResponse, verifyRegistrationResponse } from '@simplewebauthn/server';
import { decodeCredentialPublicKey } from '@simplewebauthn/server/helpers';
import { authenticate, fail, tokenDigest, transaction, writeAudit } from './core.mjs';
import { identityThrottle, requestSource, targetKey } from './throttle.mjs';
import { webauthnSettings } from './webauthn-settings.mjs';

const digest = value => createHash('sha256').update(value).digest();
const aliasPattern = /^[a-zA-Z][a-zA-Z0-9_]{2,39}$/;
const idPattern = /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const purposes = new Set(['sign_in', 'step_up', 'enroll']);
const algorithms = [-7,-257];

const identityUnavailable = () => fail(401, 'PASSKEY_UNAVAILABLE', 'Check the staff account and passkey, then try again.');

export function recoveryCodeFor(person) {
  const configured = process.env.DJL_LOCAL_IDENTITY_KEY || process.env.DJL_MOCK_KEY;
  if (!configured || !/^[a-f0-9]{64}$/i.test(configured)) fail(503, 'IDENTITY_UNAVAILABLE');
  return createHmac('sha256', Buffer.from(configured, 'hex'))
    .update(JSON.stringify(['local-staff-recovery-v1', person.alias, person.person_id, person.version]))
    .digest('base64url');
}

function decode(encoded, min, max) {
  if (typeof encoded !== 'string' || !/^[a-zA-Z0-9_-]+$/.test(encoded) || encoded.length > 2 * max) throw new Error();
  const decoded = Buffer.from(encoded, 'base64url');
  if (decoded.length < min || decoded.length > max || decoded.toString('base64url') !== encoded) throw new Error();
  return decoded;
}

const userHandle = person => digest(JSON.stringify(['local-staff-passkey-v1', person.alias]));
function same(a, b) { return a.length === b.length && timingSafeEqual(a, b); }

async function activePerson(connection, alias, now) {
  if (typeof alias !== 'string' || !aliasPattern.test(alias)) return null;
  const { rows: [person] } = await connection.query(
    `SELECT * FROM sec_people WHERE alias=$1 AND active AND audience='staff' AND role<>'unassigned'
      AND (grant_until IS NULL OR grant_until>$2) FOR UPDATE`, [alias, now]);
  return person;
}

async function identityAudit(connection, person, action, reasonCode, outcome, now) {
  await writeAudit(connection, { actorId: person?.alias, role: person?.role, action, objectId: person?.alias, reasonCode, outcome, now });
}

// Charges the per-source budgets before any database work. Sign-in and enrolment
// challenges are also limited per source and alias, below the per-alias cap of
// open challenges, so one source cannot use up another person's sign-in.
function throttleChallenge({ request, body, config, now }) {
  const source = requestSource(request, config);
  const entries = [['challengePerSource', source]];
  if (body.purpose !== 'step_up' && typeof body.alias === 'string') {
    entries.push(['challengePerSourceAlias', `${source}:${body.purpose}:${targetKey(body.alias.slice(0, 64).toLowerCase())}`]);
  }
  identityThrottle(config).check(entries, now);
}

export async function issueChallenge({ request, database, body, now, config }) {
  if (!purposes.has(body.purpose) || Object.keys(body).some(key => !['purpose','alias','recoveryCode'].includes(key)) ||
      (body.alias !== undefined && typeof body.alias !== 'string') ||
      (body.recoveryCode !== undefined && (typeof body.recoveryCode !== 'string' || body.recoveryCode.length > 200))) {
    fail(400, 'INVALID_COMMAND');
  }
  const { rpId } = webauthnSettings(config);
  throttleChallenge({ request, body, config, now });
  const purpose = body.purpose;
  const result = await transaction(database, async connection => {
    const session = purpose === 'step_up' ? await authenticate({ request, database: connection, audience: 'staff', now }) : null;
    const person = await activePerson(connection, session?.alias ?? body.alias, now);
    if (!person || (session && session.version !== person.version)) return null;

    const { rows: [{ count }] } = await connection.query(
      'SELECT count(*)::int AS count FROM sec_passkey_challenges WHERE alias=$1 AND purpose=$2 AND expires_at>$3',
      [person.alias, purpose, now]);
    if (count >= 10) return null;
    if (purpose === 'enroll') {
      const supplied = Buffer.from(typeof body.recoveryCode === 'string' ? body.recoveryCode.slice(0, 100) : '');
      if (!same(supplied, Buffer.from(recoveryCodeFor(person)))) {
        await identityAudit(connection, person, 'passkey_challenge', 'recovery_rejected', 'deny', now);
        return null;
      }
    }
    const { rows: [passkey] } = await connection.query(`SELECT credential_id FROM sec_passkeys WHERE alias=$1 AND credential_format='verified_cose'`, [person.alias]);
    if (purpose !== 'enroll' && !passkey) return null;

    const id = randomUUID(), challenge = randomBytes(32).toString('base64url');
    await connection.query('DELETE FROM sec_passkey_challenges WHERE expires_at <= $1', [now]);
    await connection.query(
      `INSERT INTO sec_passkey_challenges(id,alias,person_version,purpose,challenge,session_digest,expires_at)
       VALUES($1,$2,$3,$4,$5,$6,$7)`,
      [id, person.alias, person.version, purpose, challenge, session ? tokenDigest(request) : null, new Date(+now + 120_000)]);
    return purpose === 'enroll' ? { id, challenge, rpId, userHandle: userHandle(person).toString('base64url') } :
      { id, challenge, rpId, credentialId: passkey.credential_id.toString('base64url') };
  });
  if (!result) identityUnavailable();
  return { status: 200, body: result };
}

function responseEnvelope(payload, response) {
  decode(payload.credentialId,16,1023);
  return {
    id:payload.credentialId, rawId:payload.credentialId, type:'public-key',
    clientExtensionResults:{}, response,
  };
}

async function registration(payload, challenge, { rpId, origins }) {
  // The verifier extracts and validates the credential ID and COSE key directly from the authenticator's attestation.
  const { clientData, attestationObject } = payload;
  const client=JSON.parse(decode(clientData,1,2048));
  if (client.crossOrigin || client.topOrigin) throw new Error();
  decode(attestationObject,1,10_240);
  const result=await verifyRegistrationResponse({
    response:responseEnvelope(payload,{clientDataJSON:clientData,attestationObject}),
    expectedChallenge:challenge, expectedOrigin:origins, expectedRPID:rpId, expectedType:'webauthn.create',
    requireUserPresence:true, requireUserVerification:true, supportedAlgorithmIDs:algorithms,
  });
  if (!result.verified || result.registrationInfo.credential.id !== payload.credentialId) throw new Error();
  const {id,publicKey,counter}=result.registrationInfo.credential;
  const algorithm=decodeCredentialPublicKey(publicKey).get(3);
  return {credential:Buffer.from(id,'base64url'),publicKey:Buffer.from(publicKey),algorithm,counter};
}

async function assertion(payload, challenge, passkey, person, { rpId, origins }) {
  if (!passkey || passkey.credential_format!=='verified_cose') throw new Error();
  const {clientData,authenticatorData,signature,userHandle:handle}=payload;
  const client=JSON.parse(decode(clientData,1,2048));
  if (client.crossOrigin || client.topOrigin) throw new Error();
  decode(authenticatorData,37,2048);
  decode(signature,1,1024);
  if (handle !== undefined && !same(decode(handle,32,32),userHandle(person))) throw new Error();
  if (!same(decode(payload.credentialId,16,1023),passkey.credential_id)) throw new Error();
  const result=await verifyAuthenticationResponse({
    response:responseEnvelope(payload,{clientDataJSON:clientData,authenticatorData,signature,userHandle:handle}),
    expectedChallenge:challenge, expectedOrigin:origins, expectedRPID:rpId, expectedType:'webauthn.get',
    requireUserVerification:true,
    credential:{ id:passkey.credential_id.toString('base64url'),publicKey:new Uint8Array(passkey.public_key),
      counter:Number(passkey.sign_count) },
  });
  if (!result.verified) throw new Error();
  return result.authenticationInfo.newCounter;
}

async function consumeChallenge(connection, { challengeId, purpose, now, person, sessionDigest }) {
  if (typeof challengeId !== 'string' || !idPattern.test(challengeId)) return null;
  const { rows: [row] } = await connection.query(
    `DELETE FROM sec_passkey_challenges WHERE id=$1 AND purpose=$2 AND alias=$3
     AND person_version=$4 AND expires_at>$5 AND session_digest IS NOT DISTINCT FROM $6::bytea
     RETURNING challenge`,
    [challengeId, purpose, person.alias, person.version, now, sessionDigest ?? null]);
  return row?.challenge;
}

export async function verifyStaffAssertion(connection, { body, person, purpose, now, sessionDigest, config }) {
  const settings = webauthnSettings(config);
  const challenge = await consumeChallenge(connection, { challengeId: body?.challengeId, purpose, person, now, sessionDigest });
  if (!challenge) return false;
  const { rows: [passkey] } = await connection.query('SELECT * FROM sec_passkeys WHERE alias=$1', [person.alias]);
  let signCount;
  try { signCount = await assertion(body, challenge, passkey, person, settings); } catch { return false; }
  await connection.query('UPDATE sec_passkeys SET sign_count=$2 WHERE alias=$1', [person.alias, signCount]);
  return true;
}

async function cborCredentialLock(connection,id) {
  await connection.query('SELECT pg_advisory_xact_lock(hashtextextended($1,0))', ['staff-passkey:'+id.toString('base64url')]);
}

// POST /v1/session/enroll carries a passkey registration (contract PasskeyEnrollment, additionalProperties false).
export const enrollmentFields = Object.freeze(['challengeId', 'credentialId', 'clientData', 'attestationObject']);

export async function enrollStaff({ database, body, now, config }) {
  if (!body || typeof body !== 'object' || Object.keys(body).some(key => !enrollmentFields.includes(key))) fail(400, 'INVALID_COMMAND');
  const settings = webauthnSettings(config);
  if (typeof body.challengeId !== 'string' || !idPattern.test(body.challengeId)) identityUnavailable();
  const success = await transaction(database, async connection => {
    const candidate = await connection.query(
      "SELECT alias FROM sec_passkey_challenges WHERE id=$1 AND purpose='enroll'", [body.challengeId]);
    const person = await activePerson(connection, candidate.rows[0]?.alias, now);
    if (!person) return false;
    const challenge = await consumeChallenge(connection, { challengeId: body.challengeId, purpose: 'enroll', person, now });
    if (!challenge) return false;
    let passkey;
    try { passkey = await registration(body, challenge, settings); } catch {
      await identityAudit(connection, person, 'passkey_enroll', 'proof_rejected', 'deny', now);
      return false;
    }
    await cborCredentialLock(connection,passkey.credential);
    const collision = await connection.query('SELECT 1 FROM sec_passkeys WHERE credential_id=$1 AND alias<>$2',
      [passkey.credential,person.alias]);
    if (collision.rowCount) {
      await identityAudit(connection,person,'passkey_enroll','proof_rejected','deny',now);
      return false;
    }
    const { rowCount } = await connection.query(
      `INSERT INTO sec_passkeys AS p(alias,credential_id,public_key,algorithm,sign_count,credential_format)
       VALUES($1,$2,$3,$4,$5,'verified_cose')
       ON CONFLICT (alias) DO UPDATE SET credential_id=excluded.credential_id,public_key=excluded.public_key,
        algorithm=excluded.algorithm,sign_count=excluded.sign_count,credential_format=excluded.credential_format
       WHERE p.credential_id<>excluded.credential_id OR p.credential_format<>'verified_cose'`,
      [person.alias, passkey.credential, passkey.publicKey, passkey.algorithm, passkey.counter]);
    if (rowCount !== 1) return false;
    await connection.query('UPDATE sec_people SET version=version+1 WHERE alias=$1', [person.alias]);
    await identityAudit(connection, person, 'passkey_enroll', 'independent_recovery', 'allow', now);
    return true;
  });
  if (!success) identityUnavailable();
  return { status: 200, body: {} };
}
