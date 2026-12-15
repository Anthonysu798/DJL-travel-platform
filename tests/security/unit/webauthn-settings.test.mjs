import assert from 'node:assert/strict';
import { createHash, generateKeyPairSync, randomBytes, sign } from 'node:crypto';
import { createRequire } from 'node:module';
import { test } from 'node:test';
import { validOrigin, validRpId, webauthnSettings } from '../../../services/api/src/security/webauthn-settings.mjs';
import { verifyStaffAssertion } from '../../../services/api/src/security/passkeys.mjs';

const require = createRequire(new URL('../../../services/api/package.json', import.meta.url));
const { isoCBOR } = require('@simplewebauthn/server/helpers');
const digest = value => createHash('sha256').update(value).digest();

test('without config.webauthn the local defaults are unchanged', () => {
  assert.deepEqual(webauthnSettings(undefined, {}), { rpId: 'localhost', origins: ['http://localhost:3001'] });
  assert.deepEqual(webauthnSettings({}, { DJL_STAFF_ORIGIN: 'http://localhost:4001' }), { rpId: 'localhost', origins: ['http://localhost:4001'] });
  for (const origin of ['http://127.0.0.1:3001', 'http://localhost:99999', 'http://localhost:3001/', 'http://evil.test']) {
    assert.throws(() => webauthnSettings({}, { DJL_STAFF_ORIGIN: origin }), { code: 'IDENTITY_UNAVAILABLE', status: 503 }, origin);
  }
});

test('configured RP ID and origins are validated and used', () => {
  const config = { environment: 'production', webauthn: { rpId: 'staff.example.test', origins: ['https://staff.example.test', 'https://eu.staff.example.test'] } };
  assert.deepEqual(webauthnSettings(config, {}), config.webauthn);
  const invalid = [
    { rpId: '192.0.2.10', origins: ['https://192.0.2.10'] },
    { rpId: 'Staff.Example.test', origins: ['https://staff.example.test'] },
    { rpId: 'staff.example.test', origins: [] },
    { rpId: 'staff.example.test', origins: 'https://staff.example.test' },
    { rpId: 'staff.example.test', origins: ['https://example.test'] },
    { rpId: 'staff.example.test', origins: ['https://staff.example.test.evil.test'] },
    { rpId: 'staff.example.test', origins: ['http://staff.example.test'] },
    { rpId: 'localhost', origins: ['http://localhost:3001'] },
  ];
  for (const webauthn of invalid) {
    assert.throws(() => webauthnSettings({ environment: 'production', webauthn }, {}), { code: 'IDENTITY_UNAVAILABLE' }, JSON.stringify(webauthn));
  }
  assert.deepEqual(webauthnSettings({ environment: 'local', webauthn: { rpId: 'localhost', origins: ['http://localhost:3001'] } }, {}).origins,
    ['http://localhost:3001']);
});

test('origin and RP ID predicates', () => {
  assert.equal(validRpId('localhost'), true);
  assert.equal(validRpId('a'.repeat(64) + '.test'), false);
  assert.equal(validOrigin('https://staff.example.test:8443', 'example.test'), true);
  assert.equal(validOrigin('https://staff.example.test/path', 'example.test'), false);
  assert.equal(validOrigin('https://user@staff.example.test', 'example.test'), false);
  assert.equal(validOrigin('http://localhost:3001', 'localhost', { production: true }), false);
});

// A synthetic platform authenticator that signs assertions for a given origin.
function fixtureAuthenticator(rpId) {
  const { privateKey, publicKey } = generateKeyPairSync('ec', { namedCurve: 'prime256v1' });
  const jwk = publicKey.export({ format: 'jwk' });
  const cose = Buffer.from(isoCBOR.encode(new Map([
    [1, 2], [3, -7], [-1, 1], [-2, Buffer.from(jwk.x, 'base64url')], [-3, Buffer.from(jwk.y, 'base64url')],
  ])));
  const credential = randomBytes(32);
  return {
    passkey: { alias: 'support', credential_id: credential, public_key: cose, sign_count: 0, credential_format: 'verified_cose' },
    assertion(challenge, origin) {
      const authData = Buffer.alloc(37);
      digest(rpId).copy(authData);
      authData.writeUInt8(5, 32);
      authData.writeUInt32BE(1, 33);
      const clientData = Buffer.from(JSON.stringify({ type: 'webauthn.get', challenge, origin }));
      const signature = sign('sha256', Buffer.concat([authData, digest(clientData)]), privateKey);
      return { challengeId: '00000000-0000-4000-8000-000000000001', credentialId: credential.toString('base64url'),
        clientData: clientData.toString('base64url'), authenticatorData: authData.toString('base64url'), signature: signature.toString('base64url') };
    },
  };
}

// An in-memory stand-in for the two queries verifyStaffAssertion makes.
function fakeConnection(challenge, passkey) {
  const updates = [];
  return {
    updates,
    async query(sql) {
      if (sql.includes('DELETE FROM sec_passkey_challenges')) return { rows: [{ challenge }] };
      if (sql.startsWith('SELECT * FROM sec_passkeys')) return { rows: [passkey] };
      if (sql.startsWith('UPDATE sec_passkeys')) { updates.push(sql); return { rowCount: 1 }; }
      throw new Error('Unexpected query');
    },
  };
}

test('staff assertions verify only for the configured RP ID and origin', async () => {
  const rpId = 'staff.example.test';
  const config = { environment: 'production', webauthn: { rpId, origins: ['https://staff.example.test'] } };
  const person = { alias: 'support', version: 1 };
  const authenticator = fixtureAuthenticator(rpId);
  const challenge = randomBytes(32).toString('base64url');
  const check = (origin, settings = config) => {
    const connection = fakeConnection(challenge, authenticator.passkey);
    return verifyStaffAssertion(connection, { body: authenticator.assertion(challenge, origin), person, purpose: 'sign_in', now: new Date(), config: settings })
      .then(ok => ({ ok, updates: connection.updates.length }));
  };
  assert.deepEqual(await check('https://staff.example.test'), { ok: true, updates: 1 });
  assert.deepEqual(await check('https://evil.example.test'), { ok: false, updates: 0 });
  assert.deepEqual(await check('http://localhost:3001'), { ok: false, updates: 0 });
  const otherRp = { environment: 'production', webauthn: { rpId: 'example.test', origins: ['https://staff.example.test'] } };
  assert.deepEqual(await check('https://staff.example.test', otherRp), { ok: false, updates: 0 }, 'the RP ID hash must match');
});
