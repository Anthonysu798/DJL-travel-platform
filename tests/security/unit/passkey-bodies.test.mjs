import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { test } from 'node:test';
import { assertionFields, identityRoute } from '../../../services/api/src/security/core.mjs';
import { enrollmentFields } from '../../../services/api/src/security/passkeys.mjs';
import { fakeDatabase, sourceRequest, synthetic, withEnv } from './fake-database.mjs';

// PM decision 33: POST /v1/session/step-up and POST /v1/session/enroll accept exactly the contract's Assertion and
// PasskeyEnrollment fields (additionalProperties false). Any other field is 400 INVALID_COMMAND before a session,
// challenge or passkey is read. A step-up with a refused body still spends the step-up budget (charged first).

const now = new Date('2026-12-07T12:00:00Z');
const outcome = promise => promise.then(result => ({ status: result.status }), error => ({ status: error.status, code: error.code }));
const assertion = { challengeId: '0f8fad5b-d9cb-469f-a165-70867728950e', credentialId: 'AAAAAAAAAAAAAAAAAAAAAA', clientData: 'AAAA',
  authenticatorData: 'AAAA', signature: 'AAAA', userHandle: 'AAAA' };
const enrollment = { challengeId: '0f8fad5b-d9cb-469f-a165-70867728950e', credentialId: 'AAAAAAAAAAAAAAAAAAAAAA', clientData: 'AAAA', attestationObject: 'AAAA' };

test('the accepted step-up and enrollment fields are exactly the contract schemas', async () => {
  const { readFileSync } = await import('node:fs');
  const openapi = JSON.parse(readFileSync(new URL('../../../packages/contracts/openapi.json', import.meta.url), 'utf8'));
  const { Assertion, PasskeyEnrollment } = openapi.components.schemas;
  assert.deepEqual([...assertionFields].sort(), Object.keys(Assertion.properties).sort());
  assert.equal(Assertion.additionalProperties, false);
  assert.deepEqual([...enrollmentFields].sort(), Object.keys(PasskeyEnrollment.properties).sort());
  assert.equal(PasskeyEnrollment.additionalProperties, false);
});

test('step-up: an unknown field is 400 INVALID_COMMAND with no database work; the assertion fields are judged as a proof', async () => {
  await withEnv(synthetic, async () => {
    const database = fakeDatabase({ authenticated: ({ audience }) => (audience === 'staff' ? [staff] : []) });
    const staff = database.addStaff('staff_support');
    const config = {};
    const headers = { authorization: 'Bearer ' + randomBytes(32).toString('hex') };
    const stepUp = body => outcome(identityRoute({ request: sourceRequest('127.0.0.1', headers), method: 'POST', path: '/v1/session/step-up', body, database, config, now }));
    for (const body of [{ ...assertion, extra: 'x' }, { proof: assertion }, { challengeId: assertion.challengeId, alias: 'staff_support' }]) {
      assert.deepEqual(await stepUp(body), { status: 400, code: 'INVALID_COMMAND' }, Object.keys(body).join(','));
    }
    assert.deepEqual(database.state.statements, [], 'no session, challenge or passkey was read');
    // Allowed shapes reach the proof check: the full assertion, a partial one, and an empty body.
    for (const body of [assertion, { challengeId: assertion.challengeId }, {}, undefined]) {
      assert.deepEqual(await stepUp(body), { status: 403, code: 'STEP_UP_REQUIRED' }, JSON.stringify(body));
    }
    assert.equal(database.state.audit.filter(row => row.reason === 'proof_rejected').length, 4);
    // The three refused bodies were charged to the per-session budget of ten (3 + 4 so far): three more pass, then 429.
    for (let index = 0; index < 3; index++) assert.equal((await stepUp({})).status, 403);
    assert.deepEqual(await stepUp({}), { status: 429, code: 'RATE_LIMITED' });
  });
});

test('enroll: an unknown field is 400 INVALID_COMMAND with no database work; the enrollment fields reach the challenge', async () => {
  await withEnv(synthetic, async () => {
    const database = fakeDatabase();
    const enroll = body => outcome(identityRoute({ request: sourceRequest(), method: 'POST', path: '/v1/session/enroll', body, database, config: {}, now }));
    for (const body of [{ ...enrollment, alias: 'staff_support' }, { ...enrollment, recoveryCode: 'x' }, { attestation: 'AAAA' }]) {
      assert.deepEqual(await enroll(body), { status: 400, code: 'INVALID_COMMAND' }, Object.keys(body).join(','));
    }
    assert.deepEqual(database.state.statements, []);
    // A malformed challenge id is refused as before (401), without reading anything.
    assert.deepEqual(await enroll({ ...enrollment, challengeId: 'not-a-uuid' }), { status: 401, code: 'PASSKEY_UNAVAILABLE' });
    assert.deepEqual(await enroll({}), { status: 401, code: 'PASSKEY_UNAVAILABLE' });
    assert.deepEqual(database.state.statements, []);
  });
});
