import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, randomBytes, sign } from 'node:crypto';
import { createRequire } from 'node:module';
const require = createRequire(new URL('../../services/api/package.json', import.meta.url));
const { isoCBOR } = require('@simplewebauthn/server/helpers');
import { recoveryCodeFor } from '../../services/api/src/security/passkeys.mjs';

const digest = value => createHash('sha256').update(value).digest();

export async function provisionStaff(request, database, alias) {
  const { rows: [person] } = await database.query('SELECT * FROM sec_people WHERE alias=$1', [alias]);
  const recovered = await request('/v1/session/challenge', { body: {
    purpose: 'enroll', alias, recoveryCode: recoveryCodeFor(person),
  } });
  assert.equal(recovered.status, 200, JSON.stringify(recovered.data?.error));
  const registration = recovered.data;
  const credential = randomBytes(32);
  const credentialId = credential.toString('base64url');
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const origin = process.env.DJL_STAFF_ORIGIN ?? 'http://localhost:3001';
  const clientData = (challenge, type, changes = {}) => Buffer.from(JSON.stringify({
    type, challenge: challenge.challenge, origin, ...changes,
  }));
  const registrationData = Buffer.alloc(55);
  digest(registration.rpId).copy(registrationData);
  registrationData.writeUInt8(0x45, 32);
  registrationData.writeUInt16BE(credential.length, 53);
  const jwk=publicKey.export({format:'jwk'});
  // P-256 coordinates from the fixture key, encoded as the authenticator's COSE_Key.
  const cose=isoCBOR.encode(new Map([
    [1,2],[3,-7],[-1,1],[-2,Buffer.from(jwk.x,'base64url')],[-3,Buffer.from(jwk.y,'base64url')],
  ]));
  const attestation=Buffer.from(isoCBOR.encode(new Map([
    ['fmt','none'],['attStmt',new Map()],['authData',Buffer.concat([registrationData,credential,cose])],
  ])));
  const enrolled = await request('/v1/session/enroll', { body: {
    challengeId: registration.id, credentialId, attestationObject:attestation.toString('base64url'),
    clientData: clientData(registration, 'webauthn.create').toString('base64url'),
  } });
  assert.equal(enrolled.status, 200, JSON.stringify(enrolled.data?.error));
  let count = 0;
  function assertion(challenge, { client = {}, flags = 5, rpId = challenge.rpId } = {}) {
    assert.equal(challenge.credentialId, credentialId);
    const authData = Buffer.alloc(37);
    digest(rpId).copy(authData);
    authData.writeUInt8(flags, 32);
    authData.writeUInt32BE(++count, 33);
    const data = clientData(challenge, 'webauthn.get', client);
    const signature = sign('sha256', Buffer.concat([authData, digest(data)]), privateKey);
    return { challengeId: challenge.id, credentialId, clientData: data.toString('base64url'),
      authenticatorData: authData.toString('base64url'), signature: signature.toString('base64url') };
  }
  async function challenge(purpose, token) {
    const result = await request('/v1/session/challenge', {
      token, body: purpose === 'sign_in' ? { purpose, alias } : { purpose },
    });
    assert.equal(result.status, 200, JSON.stringify(result.data?.error));
    return result.data;
  }
  return {
    assertion, challenge,
    async signIn() {
      return request('/v1/session', { body: { audience: 'staff', alias, proof: assertion(await challenge('sign_in')) } });
    },
    async stepUp(token) {
      return request('/v1/session/step-up', { token, body: assertion(await challenge('step_up', token)) });
    },
  };
}
