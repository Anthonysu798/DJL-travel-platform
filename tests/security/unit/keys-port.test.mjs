import assert from 'node:assert/strict';
import { createCipheriv, randomBytes } from 'node:crypto';
import { afterEach, beforeEach, test } from 'node:test';
import { createEnvLocalKeyProvider } from '../../../services/api/src/integrations/keys/env-local.mjs';
import { keyProviderFor, keyProviderProblems } from '../../../services/api/src/integrations/keys/index.mjs';
import { assertKeyProvider, isKeyFailure } from '../../../services/api/src/integrations/keys/port.mjs';
import { createUnconfiguredKeyProvider } from '../../../services/api/src/integrations/keys/unconfigured.mjs';
import { activeKeyVersion, decryptField, encryptField, useKeyProvider } from '../../../services/api/src/security/core.mjs';

const keyA = 'a1'.repeat(32);
const keyB = 'b2'.repeat(32);
const localEnv = (extra = {}) => ({ DJL_LOCAL_MODE: 'synthetic', DJL_MOCK_KEY: keyA, ...extra });

// The envelope format written by builds before the key port existed, reproduced
// independently so the test proves existing ciphertexts still open.
function legacySeal(key, text, aad) {
  const iv = randomBytes(12), cipher = createCipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
  cipher.setAAD(Buffer.from(aad));
  const payload = Buffer.concat([cipher.update(text), cipher.final()]);
  return { nonce: iv.toString('base64'), tag: cipher.getAuthTag().toString('base64'), ciphertext: payload.toString('base64') };
}
function legacyEncrypt(hexKey, { recordId, field, value, version = 'v1' }) {
  const wrap = Buffer.from(hexKey, 'hex'), data = randomBytes(32);
  const context = JSON.stringify(['djl-v1', recordId, field, version]);
  return { version, wrappedKey: legacySeal(wrap, data, 'wrap' + context), ...legacySeal(data, Buffer.from(value), 'field' + context) };
}

const saved = {};
beforeEach(() => {
  for (const name of ['DJL_LOCAL_MODE', 'DJL_MOCK_KEY', 'DJL_MOCK_KEY_V2', 'DJL_KEY_VERSION', 'NODE_ENV']) saved[name] = process.env[name];
  Object.assign(process.env, localEnv());
  delete process.env.DJL_MOCK_KEY_V2;
  delete process.env.DJL_KEY_VERSION;
  delete process.env.NODE_ENV;
  useKeyProvider(undefined);
});
afterEach(() => {
  for (const [name, value] of Object.entries(saved)) {
    if (value === undefined) delete process.env[name]; else process.env[name] = value;
  }
  useKeyProvider(undefined);
});

test('env-local adapter satisfies the port and round-trips a data key bound to its context', () => {
  const provider = assertKeyProvider(createEnvLocalKeyProvider({ env: localEnv() }));
  const dataKey = randomBytes(32);
  const box = provider.wrap({ version: 'v1', dataKey, context: 'ctx' });
  assert.deepEqual(Object.keys(box).sort(), ['ciphertext', 'nonce', 'tag']);
  assert.deepEqual(provider.unwrap({ version: 'v1', box, context: 'ctx' }), dataKey);
  assert.throws(() => provider.unwrap({ version: 'v1', box, context: 'other' }), { code: 'KEY_CONTEXT_INVALID', status: 503 });
  assert.throws(() => provider.unwrap({ version: 'v1', box: undefined, context: 'ctx' }), { code: 'KEY_CONTEXT_INVALID' });
  assert.deepEqual(provider.status(), { ok: true });
});

test('env-local adapter reports bad versions, missing keys and non-synthetic use distinctly', () => {
  const provider = createEnvLocalKeyProvider({ env: localEnv() });
  const dataKey = randomBytes(32);
  assert.throws(() => provider.wrap({ version: 'v0', dataKey, context: 'c' }), { code: 'KEY_CONTEXT_INVALID' });
  assert.throws(() => provider.wrap({ version: null, dataKey, context: 'c' }), { code: 'KEY_CONTEXT_INVALID' });
  assert.throws(() => provider.wrap({ version: 'v2', dataKey, context: 'c' }), { code: 'KEY_UNAVAILABLE' });
  assert.throws(() => provider.wrap({ version: 'v1', dataKey: Buffer.alloc(8), context: 'c' }), { code: 'KEY_CONTEXT_INVALID' });
  const malformed = createEnvLocalKeyProvider({ env: localEnv({ DJL_MOCK_KEY: 'short' }) });
  assert.throws(() => malformed.wrap({ version: 'v1', dataKey, context: 'c' }), { code: 'KEY_UNAVAILABLE' });
  assert.deepEqual(malformed.status(), { ok: false, code: 'KEY_UNAVAILABLE' });
  // DJL_ENVIRONMENT=production disables the emulator exactly as NODE_ENV=production does (security/core.mjs
  // syntheticEnvironment()), so a production process with a stray DJL_LOCAL_MODE never unwraps with mock keys.
  for (const env of [localEnv({ NODE_ENV: 'production' }), localEnv({ DJL_ENVIRONMENT: 'production' }), localEnv({ DJL_LOCAL_MODE: 'live' }), localEnv({ DJL_LOCAL_MODE: undefined })]) {
    const guarded = createEnvLocalKeyProvider({ env });
    assert.throws(() => guarded.activeVersion(), { code: 'MOCK_DISABLED' });
    assert.throws(() => guarded.unwrap({ version: 'v1', box: {}, context: 'c' }), { code: 'MOCK_DISABLED' });
    assert.equal(guarded.status().ok, false);
  }
  assert.throws(() => createEnvLocalKeyProvider({ env: localEnv({ DJL_KEY_VERSION: 'latest' }) }).activeVersion(), { code: 'KEY_CONTEXT_INVALID' });
  assert.equal(createEnvLocalKeyProvider({ env: localEnv({ DJL_KEY_VERSION: 'v2', DJL_MOCK_KEY_V2: keyB }) }).activeVersion(), 'v2');
});

test('env-local adapter reads the environment on every call so rotation can add and retire versions', () => {
  const env = localEnv();
  const provider = createEnvLocalKeyProvider({ env });
  const dataKey = randomBytes(32);
  const box = provider.wrap({ version: 'v1', dataKey, context: 'c' });
  env.DJL_KEY_VERSION = 'v2';
  env.DJL_MOCK_KEY_V2 = keyB;
  assert.equal(provider.activeVersion(), 'v2');
  delete env.DJL_MOCK_KEY;
  assert.throws(() => provider.unwrap({ version: 'v1', box, context: 'c' }), { code: 'KEY_UNAVAILABLE' });
});

test('field encryption through the port opens envelopes written before the port existed', () => {
  const legacy = legacyEncrypt(keyA, { recordId: 'rec-1', field: 'contactEmail', value: 'synthetic@example.invalid' });
  assert.equal(decryptField({ recordId: 'rec-1', field: 'contactEmail', envelope: legacy }), 'synthetic@example.invalid');
  const fresh = encryptField({ recordId: 'rec-1', field: 'contactEmail', value: 'synthetic@example.invalid' });
  assert.equal(fresh.version, 'v1');
  assert.deepEqual(Object.keys(fresh).sort(), ['ciphertext', 'nonce', 'tag', 'version', 'wrappedKey']);
  assert.equal(decryptField({ recordId: 'rec-1', field: 'contactEmail', envelope: fresh }), 'synthetic@example.invalid');
  assert.equal(activeKeyVersion(), 'v1');
});

test('field decryption keeps the record binding and the established error codes', () => {
  const envelope = encryptField({ recordId: 'rec-1', field: 'name', value: 'Synthetic Guest' });
  for (const input of [
    { recordId: 'rec-2', field: 'name', envelope },
    { recordId: 'rec-1', field: 'email', envelope },
    { recordId: 'rec-1', field: 'name', envelope: { ...envelope, tag: Buffer.alloc(16).toString('base64') } },
    { recordId: 'rec-1', field: 'name', envelope: { ...envelope, version: null } },
    { recordId: 'rec-1', field: 'name', envelope: undefined },
  ]) assert.throws(() => decryptField(input), { code: 'KEY_CONTEXT_INVALID' });
  delete process.env.DJL_MOCK_KEY;
  assert.throws(() => decryptField({ recordId: 'rec-1', field: 'name', envelope }), { code: 'KEY_UNAVAILABLE' });
  assert.throws(() => encryptField({ recordId: 'rec-1', field: 'name', value: 'x' }), { code: 'KEY_UNAVAILABLE' });
});

test('outside synthetic mode the default emulator refuses with MOCK_DISABLED', () => {
  process.env.NODE_ENV = 'production';
  assert.throws(() => encryptField({ recordId: 'r', field: 'f', value: 'v' }), { code: 'MOCK_DISABLED' });
});

test('the unconfigured adapter fails closed for every operation', () => {
  const provider = assertKeyProvider(createUnconfiguredKeyProvider());
  for (const call of [() => provider.activeVersion(), () => provider.wrap({}), () => provider.unwrap({})]) {
    assert.throws(call, error => error.code === 'KEY_PROVIDER_UNCONFIGURED' && error.status === 503 && isKeyFailure(error));
  }
  assert.deepEqual(provider.status(), { ok: false, code: 'KEY_PROVIDER_UNCONFIGURED' });
  useKeyProvider(provider);
  assert.throws(() => encryptField({ recordId: 'r', field: 'f', value: 'v' }), { code: 'KEY_PROVIDER_UNCONFIGURED' });
  assert.throws(() => decryptField({ recordId: 'r', field: 'f', envelope: { version: 'v1' } }), { code: 'KEY_PROVIDER_UNCONFIGURED' });
});

test('provider selection: env-local locally, fail closed in production or for adapters not in this build', () => {
  assert.equal(keyProviderFor({ config: undefined, env: localEnv() }).name, 'env-local');
  assert.equal(keyProviderFor({ config: { environment: 'local', providers: { keys: 'env-local' } }, env: localEnv() }).name, 'env-local');
  const production = keyProviderFor({ config: { environment: 'production', providers: { keys: 'env-local' } }, env: localEnv() });
  assert.equal(production.name, 'unconfigured');
  assert.deepEqual(keyProviderProblems(production).map(problem => problem.code), ['KEY_PROVIDER_UNCONFIGURED']);
  assert.equal(keyProviderFor({ config: { providers: { keys: 'aws-kms' } }, env: localEnv() }).name, 'unconfigured');
  assert.equal(keyProviderFor({ env: { ...localEnv(), NODE_ENV: 'production' } }).name, 'unconfigured');
  assert.equal(keyProviderFor({ env: { ...localEnv(), DJL_ENVIRONMENT: 'production' } }).name, 'unconfigured');
  assert.equal(keyProviderFor({ env: { ...localEnv(), DJL_ENVIRONMENT: 'local' } }).name, 'env-local');
  assert.deepEqual(keyProviderProblems(keyProviderFor({ env: localEnv() })), []);
});

test('the port rejects adapters that do not implement the contract', () => {
  assert.throws(() => assertKeyProvider(null), TypeError);
  assert.throws(() => assertKeyProvider({ name: 'Bad Name', activeVersion() {}, wrap() {}, unwrap() {}, status() {} }), TypeError);
  assert.throws(() => assertKeyProvider({ name: 'partial', activeVersion() {}, wrap() {} }), TypeError);
  assert.throws(() => useKeyProvider({ name: 'partial' }), TypeError);
});
