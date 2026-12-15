// The three provider modes (mock, sandbox, live), how a provider id and the environment select them, the
// credential guard each mode applies, and the check command per mode. Non-mock paths run against the stub providers
// in tests/unit/support/stub-providers.mjs, registered only here. Every value below is synthetic.
import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, test } from 'node:test';
import { ConfigError, loadConfig, mockConfig } from '../../../services/api/src/config.mjs';
import { checkConfig, probeProviders } from '../../../services/api/src/config/check.mjs';
import { credentialChecks, credentialProblems, matchesKeyPattern } from '../../../services/api/src/config/provider-credentials.mjs';
import { LIVE_PROVIDERS, providerMode, providerModes } from '../../../services/api/src/config/providers.mjs';
import { API_VARIABLES } from '../../../services/api/src/config/schema.mjs';
import { ProviderUnavailableError } from '../../../services/api/src/integrations/errors.mjs';
import { paymentsProvider, travelProvider } from '../../../services/api/src/integrations/registry.mjs';
import { getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import { bookingProviderCalls, domainProviders } from '../../../services/api/src/modules/providers.mjs';
import { memoryPool } from '../../contract/ports/memory-pool.mjs';
import { sandboxContractAdapter } from '../../contract/ports/live-selection.mjs';
import {
  STUB_CATALOG, STUB_LIVE_PAY_KEY, STUB_LIVE_TOKEN, STUB_TEST_PAY_KEY, STUB_TEST_TOKEN, STUB_WEBHOOK_SECRET, stubProviders, stubSandboxEnv,
} from '../support/stub-providers.mjs';

const hex = () => randomBytes(32).toString('hex');
const MOCK_KEY = hex();
const local = (overrides = {}) => ({
  DJL_LOCAL_MODE: 'synthetic', DATABASE_URL: 'postgresql://djl_local:synthetic@127.0.0.1:55439/djl_mock', DJL_MOCK_KEY: MOCK_KEY, ...overrides,
});
const production = (overrides = {}) => ({
  DJL_ENVIRONMENT: 'production', DATABASE_URL: 'postgresql://app:db-canary@db.internal.example:5432/djl',
  DJL_ALLOWED_HOSTS: 'api.example.test', DJL_WEB_ORIGIN: 'https://www.example.test', DJL_STAFF_ORIGIN: 'https://staff.example.test',
  DJL_WEBAUTHN_RP_ID: 'staff.example.test', DJL_KEY_PROVIDER: 'acme-kms', DJL_IDENTITY_PROVIDER: 'acme-idp',
  DJL_ACME_KMS_KEY_ID: 'kms-key-1', DJL_ACME_IDP_ISSUER: 'https://id.example.test',
  DJL_IDEMPOTENCY_KEY: hex(), DJL_WEBHOOK_KEY: hex(), DJL_LOOKUP_KEY: hex(), DJL_BUILD_ID: 'mode-test-1',
  ...stubSandboxEnv({ DJL_STUB_TRAVEL_TOKEN: STUB_LIVE_TOKEN, DJL_STUB_PAY_KEY: STUB_LIVE_PAY_KEY }),
  ...overrides,
});
const options = { providerCatalog: STUB_CATALOG };
const secretValues = [STUB_TEST_TOKEN, STUB_LIVE_TOKEN, STUB_TEST_PAY_KEY, STUB_LIVE_PAY_KEY, STUB_WEBHOOK_SECRET, MOCK_KEY, 'db-canary'];
const assertNoSecrets = text => {
  for (const value of secretValues) assert.ok(!text.includes(value), 'a credential value leaked');
};
const refusal = (run, ErrorType = ConfigError) => {
  try {
    run();
  } catch (error) {
    assert.ok(error instanceof ErrorType, 'expected ' + ErrorType.name + ', got ' + error?.name);
    assertNoSecrets(error.message);
    return error;
  }
  assert.fail('expected a refusal');
};

describe('mode model: a provider id plus the environment selects the mode', () => {
  test('the synthetic id is mock everywhere; any other id is sandbox locally and live in production', () => {
    assert.equal(providerMode('local', 'travel', 'mock'), 'mock');
    assert.equal(providerMode('local', 'travel', undefined), 'mock');
    assert.equal(providerMode('production', 'payments', 'mock'), 'mock');
    assert.equal(providerMode('local', 'travel', 'duffel'), 'sandbox');
    assert.equal(providerMode('production', 'payments', 'stripe'), 'live');
    assert.equal(providerMode(undefined, 'travel', 'duffel'), undefined);
    assert.equal(providerMode('local', 'keys', 'env-local'), 'mock');
    assert.deepEqual(providerModes(mockConfig(local())), { travel: 'mock', payments: 'mock', keys: 'mock', identity: 'mock' });
  });
});

describe('credential guard', () => {
  test('patterns are a RegExp or a string prefix, and checks come from the entry', () => {
    assert.equal(matchesKeyPattern(/^sk_test_/, 'sk_test_x'), true);
    assert.equal(matchesKeyPattern('sk_live_', 'sk_test_x'), false);
    assert.equal(matchesKeyPattern(/x/g, 'x'), true);
    assert.equal(matchesKeyPattern(/x/g, 'x'), true, 'a global RegExp is reset between calls');
    assert.equal(matchesKeyPattern('', 'anything'), false);
    assert.deepEqual(credentialChecks(STUB_CATALOG.payments['stub-pay']).map(check => check.variable), ['DJL_STUB_PAY_KEY']);
    assert.deepEqual(credentialChecks({ keyPatterns: { A: { test: 'a_t', live: 'a_l' }, B: { test: 'b_t', live: 'b_l' } } }).map(check => check.variable), ['A', 'B']);
    assert.deepEqual(credentialChecks({ secrets: ['X'] }), []);
  });

  test('sandbox accepts a test credential and refuses a live one or one of neither kind (allowed and denied)', () => {
    const entry = STUB_CATALOG.travel['stub-travel'];
    const check = value => credentialProblems({ port: 'travel', mode: 'sandbox', entry, settings: { DJL_STUB_TRAVEL_TOKEN: value }, selector: 'DJL_TRAVEL_MODE' });
    assert.deepEqual(check(STUB_TEST_TOKEN), []);
    assert.match(check(STUB_LIVE_TOKEN)[0].issue, /live credential is refused in sandbox mode/);
    assert.match(check('something_else')[0].issue, /not a test credential/);
    assert.deepEqual(check(STUB_LIVE_TOKEN).map(problem => problem.variable), ['DJL_STUB_TRAVEL_TOKEN']);
  });

  test('live accepts a live credential and refuses a test one; a value matching both is ambiguous', () => {
    const entry = STUB_CATALOG.payments['stub-pay'];
    const check = value => credentialProblems({ port: 'payments', mode: 'live', entry, settings: { DJL_STUB_PAY_KEY: value }, selector: 'DJL_PAYMENT_MODE' });
    assert.deepEqual(check(STUB_LIVE_PAY_KEY), []);
    assert.match(check(STUB_TEST_PAY_KEY)[0].issue, /test credential is refused in live mode/);
    assert.match(check('pk_other')[0].issue, /not a live credential/);
    const both = { testKeyPattern: /^k_/, liveKeyPattern: /^k_/, secrets: ['K'] };
    assert.match(credentialProblems({ port: 'payments', mode: 'live', entry: both, settings: { K: 'k_1' }, selector: 'S' })[0].issue, /both/);
  });

  test('a travel or payment provider without key patterns cannot run in sandbox or live; mock mode is never checked', () => {
    const bare = { secrets: ['DJL_BARE_KEY'] };
    for (const mode of ['sandbox', 'live']) {
      for (const [port, selector] of [['payments', 'DJL_PAYMENT_MODE'], ['travel', 'DJL_TRAVEL_MODE']]) {
        assert.deepEqual(credentialProblems({ port, mode, entry: bare, settings: { DJL_BARE_KEY: 'x' }, selector }).map(problem => problem.variable),
          [selector], port + ' ' + mode);
      }
    }
    // At runtime too: the registry refuses to build a live adapter whose entry declares no patterns.
    const { liveAdapters } = stubProviders();
    const forged = { environment: 'production', providers: { payments: 'stub-pay' } };
    Object.defineProperty(forged, 'providerSettings', { value: { payments: { DJL_BARE_KEY: 'x' } } });
    refusal(() => paymentsProvider(forged, { liveAdapters, providerCatalog: { payments: { 'stub-pay': bare } } }), ProviderUnavailableError);
    assert.deepEqual(credentialProblems({ port: 'payments', mode: 'mock', entry: bare, settings: {}, selector: 'DJL_PAYMENT_MODE' }), []);
    assert.deepEqual(credentialProblems({ port: 'keys', mode: 'live', entry: { variables: ['K'] }, settings: { K: 'x' }, selector: 'DJL_KEY_PROVIDER' }), []);
  });
});

describe('mock mode', () => {
  test('is unchanged: synthetic providers, no provider settings, provider credentials in the environment ignored', () => {
    const config = loadConfig(local({ DJL_STUB_TRAVEL_TOKEN: STUB_LIVE_TOKEN, DJL_STUB_PAY_KEY: STUB_LIVE_PAY_KEY }), options);
    assert.deepEqual(config.providers, { travel: 'mock', payments: 'mock', keys: 'env-local', identity: 'local-passkey' });
    assert.equal(config.providerSettings, undefined);
    assertNoSecrets(JSON.stringify(config));
    assert.deepEqual(Object.keys(loadConfig(local({ DJL_TRAVEL_MODE: 'mock', DJL_PAYMENT_MODE: 'mock' }))).sort(), Object.keys(mockConfig(local())).sort());
  });

  test('never reaches the network: no live factory is built and fetch is never called', async t => {
    const calls = [];
    t.mock.method(globalThis, 'fetch', async () => { calls.push('fetch'); throw new Error('network'); });
    const spy = () => { calls.push('factory'); throw new Error('built'); };
    const liveAdapters = { travel: { mock: spy, 'stub-travel': spy }, payments: { mock: spy, 'stub-pay': spy } };
    const db = memoryPool();
    const config = loadConfig(local(), options);
    const travel = travelProvider(config, { db, liveAdapters });
    const payments = paymentsProvider(config, { db, liveAdapters });
    const now = new Date('2027-02-01T12:00:00Z');
    const offer = await travel.reprice(await travel.getOffer('hotel-refund', {}, { now }));
    await travel.search('hotel', {}, { now });
    const bookingId = '00000000-0000-4000-8000-000000000001';
    await travel.create({ bookingId, offer }, { now });
    await payments.verifyPaymentMethod({ paymentMethodRef: 'tok_mock_success', amountMinor: offer.totalMinor, currency: offer.currency, bookingId }, { now });
    await payments.authorize({ bookingId, amountMinor: offer.totalMinor, currency: offer.currency, paymentMethodRef: 'tok_mock_success' }, { now });
    await payments.capture({ bookingId }, { now });
    assert.deepEqual(calls, []);
    assert.equal(checkConfig(local(), { ...options, liveAdapters }).ok, true);
    assert.deepEqual(calls, [], 'the check builds no adapter for a mock port');
    assert.deepEqual(await probeProviders(checkConfig(local(), options).adapters), { ok: true, health: {} }, 'a mock port is never probed');
  });
});

describe('sandbox mode (local environment, registered provider, test credentials)', () => {
  test('selects the provider per port and keeps every other synthetic setting', () => {
    const config = loadConfig(local(stubSandboxEnv({ DJL_PAYMENT_MODE: undefined })), options);
    assert.equal(config.environment, 'local');
    assert.deepEqual(config.providers, { travel: 'stub-travel', payments: 'mock', keys: 'env-local', identity: 'local-passkey' });
    assert.deepEqual(providerModes(config), { travel: 'sandbox', payments: 'mock', keys: 'mock', identity: 'mock' });
    assert.deepEqual(config.providerSettings.travel, {
      DJL_STUB_TRAVEL_BASE_URL: 'https://stub-travel.invalid', DJL_STUB_TRAVEL_TOKEN: STUB_TEST_TOKEN, DJL_STUB_TRAVEL_WEBHOOK_SECRET: STUB_WEBHOOK_SECRET,
    });
    assert.equal(Object.keys(config).includes('providerSettings'), false, 'settings are not enumerable');
    assertNoSecrets(JSON.stringify(config));
    const synthetic = mockConfig(local());
    for (const key of ['listenHost', 'allowedHosts', 'webauthn', 'databaseUrl', 'database', 'port']) assert.deepEqual(config[key], synthetic[key], key);
    assert.deepEqual(config.webhookSecret, synthetic.webhookSecret);
  });

  test('refuses a live credential, a missing credential and an unregistered id, by variable name only', () => {
    const live = refusal(() => loadConfig(local(stubSandboxEnv({ DJL_STUB_TRAVEL_TOKEN: STUB_LIVE_TOKEN, DJL_STUB_PAY_KEY: STUB_LIVE_PAY_KEY })), options));
    assert.deepEqual(live.variables.sort(), ['DJL_STUB_PAY_KEY', 'DJL_STUB_TRAVEL_TOKEN']);
    assert.match(live.message, /Sandbox provider configuration is incomplete/);
    const missing = refusal(() => loadConfig(local(stubSandboxEnv({ DJL_STUB_TRAVEL_BASE_URL: '', DJL_STUB_PAY_WEBHOOK_SECRET: undefined })), options));
    assert.deepEqual(missing.variables.sort(), ['DJL_STUB_PAY_WEBHOOK_SECRET', 'DJL_STUB_TRAVEL_BASE_URL']);
    assert.deepEqual(refusal(() => loadConfig(local({ DJL_TRAVEL_MODE: 'not-registered' }), options)).variables, ['DJL_TRAVEL_MODE']);
    assert.deepEqual(refusal(() => loadConfig(local({ DJL_TRAVEL_MODE: 'Bad Id!' }), options)).variables, ['DJL_TRAVEL_MODE']);
    assert.deepEqual(refusal(() => loadConfig(local({ DJL_PAYMENT_MODE: 'constructor' }), options)).variables, ['DJL_PAYMENT_MODE']);
  });

  test('keys and identity stay synthetic, and every synthetic refusal still applies', () => {
    assert.ok(refusal(() => loadConfig(local(stubSandboxEnv({ DJL_KEY_PROVIDER: 'acme-kms' })), options)).variables.includes('DJL_KEY_PROVIDER'));
    assert.throws(() => loadConfig(local(stubSandboxEnv({ DATABASE_URL: 'postgresql://u:p@db.example.com/djl_mock' })), options),
      { message: 'The synthetic API requires a loopback djl_mock PostgreSQL database.' });
    assert.throws(() => loadConfig({ ...local(stubSandboxEnv()), DJL_LOCAL_MODE: undefined }, options),
      { message: 'Only the isolated synthetic provider configuration is implemented.' });
  });

  test('secrets may come from NAME_FILE, and the guard applies to the file content', () => {
    const folder = mkdtempSync(join(tmpdir(), 'djl-mode-'));
    after(() => rmSync(folder, { recursive: true, force: true }));
    const test = join(folder, 'token');
    writeFileSync(test, STUB_TEST_TOKEN + '\n');
    const live = join(folder, 'live');
    writeFileSync(live, STUB_LIVE_TOKEN);
    const env = file => local(stubSandboxEnv({ DJL_PAYMENT_MODE: undefined, DJL_STUB_TRAVEL_TOKEN: undefined, DJL_STUB_TRAVEL_TOKEN_FILE: file }));
    assert.equal(loadConfig(env(test), options).providerSettings.travel.DJL_STUB_TRAVEL_TOKEN, STUB_TEST_TOKEN);
    assert.deepEqual(refusal(() => loadConfig(env(live), options)).variables, ['DJL_STUB_TRAVEL_TOKEN']);
  });

  test('the registry hands the factory its mode and settings, and refuses settings that fail the guard', () => {
    const { seen, liveAdapters } = stubProviders();
    const config = loadConfig(local(stubSandboxEnv()), options);
    assert.equal(travelProvider(config, { liveAdapters, providerCatalog: STUB_CATALOG }).id, 'stub-travel');
    assert.equal(paymentsProvider(config, { liveAdapters, providerCatalog: STUB_CATALOG }).id, 'stub-pay');
    assert.deepEqual(seen.factories.map(({ port, mode }) => [port, mode]), [['travel', 'sandbox'], ['payments', 'sandbox']]);
    assert.equal(seen.factories[0].settings.DJL_STUB_TRAVEL_TOKEN, STUB_TEST_TOKEN);
    // A hand-built config that skipped the loader cannot smuggle a live credential into a sandbox adapter.
    const forged = { environment: 'local', providers: { travel: 'stub-travel' } };
    Object.defineProperty(forged, 'providerSettings', { value: { travel: { DJL_STUB_TRAVEL_TOKEN: STUB_LIVE_TOKEN } } });
    refusal(() => travelProvider(forged, { liveAdapters, providerCatalog: STUB_CATALOG }), ProviderUnavailableError);
    // No explicit environment: a registered adapter is refused too.
    refusal(() => travelProvider({ providers: { travel: 'stub-travel' } }, { liveAdapters }), ProviderUnavailableError);
  });

  test('the domain and order worker calls go to the sandbox adapters through the registry', async () => {
    const { seen, liveAdapters } = stubProviders();
    const config = loadConfig(local(stubSandboxEnv()), options);
    const calls = bookingProviderCalls(domainProviders(config, null, { liveAdapters }));
    const offer = getOffer('hotel-refund', {}, { now: new Date('2027-02-01T12:00:00Z') });
    const booking = { id: '00000000-0000-4000-8000-000000000002', offer, total_minor: offer.totalMinor, currency: offer.currency };
    await calls.authorize(booking, 'pm_stub', new Date());
    await calls.createOrder(booking, new Date());
    await calls.capture(booking.id, new Date());
    assert.equal((await calls.lookupOrder(booking.id)).status, 'accepted');
    assert.equal((await calls.lookupIntent(booking.id)).status, 'captured');
    assert.deepEqual(seen.calls.map(call => call.port + '.' + call.operation),
      ['payments.authorize', 'travel.create', 'payments.capture', 'travel.lookup', 'payments.lookup']);
  });
});

describe('live mode (production, registered provider, live credentials)', () => {
  test('accepts live credentials and hands the adapter live mode', () => {
    const config = loadConfig(production(), options);
    assert.deepEqual(providerModes(config), { travel: 'live', payments: 'live', keys: 'live', identity: 'live' });
    assert.equal(config.providerSettings.payments.DJL_STUB_PAY_KEY, STUB_LIVE_PAY_KEY);
    // The config carries the database URL as before; provider credentials stay out of its enumerable fields.
    for (const value of [STUB_LIVE_TOKEN, STUB_LIVE_PAY_KEY, STUB_WEBHOOK_SECRET]) assert.ok(!JSON.stringify(config).includes(value));
    const { seen, liveAdapters } = stubProviders();
    travelProvider(config, { liveAdapters, providerCatalog: STUB_CATALOG });
    assert.equal(seen.factories[0].mode, 'live');
  });

  test('refuses test credentials and still lists every missing setting by name', () => {
    const tested = refusal(() => loadConfig(production({ DJL_STUB_TRAVEL_TOKEN: STUB_TEST_TOKEN, DJL_STUB_PAY_KEY: STUB_TEST_PAY_KEY }), options));
    assert.deepEqual(tested.variables.sort(), ['DJL_STUB_PAY_KEY', 'DJL_STUB_TRAVEL_TOKEN']);
    assert.match(tested.message, /test credential is refused in live mode/);
    const missing = refusal(() => loadConfig(production({ DJL_STUB_TRAVEL_TOKEN: undefined, DJL_BUILD_ID: undefined }), options));
    for (const name of ['DJL_STUB_TRAVEL_TOKEN', 'DJL_BUILD_ID']) assert.ok(missing.variables.includes(name), name);
    assert.ok(refusal(() => loadConfig(production({ DJL_TRAVEL_MODE: 'mock' }), options)).variables.includes('DJL_TRAVEL_MODE'));
  });
});

describe('node src/config/check.mjs per mode', () => {
  test('summaries name the mode of every port; a wrong key or a missing adapter is refused by name', async () => {
    const { liveAdapters } = stubProviders();
    const mock = checkConfig(local(), options);
    assert.deepEqual(mock.summary.modes, { travel: 'mock', payments: 'mock', keys: 'mock', identity: 'mock' });
    const sandbox = checkConfig(local(stubSandboxEnv()), { ...options, liveAdapters });
    assert.equal(sandbox.ok, true);
    assert.deepEqual([sandbox.summary.modes.travel, sandbox.summary.modes.payments], ['sandbox', 'sandbox']);
    const live = checkConfig(production(), { ...options, liveAdapters });
    assert.deepEqual([live.summary.modes.travel, live.summary.modes.payments], ['live', 'live']);
    for (const [env, variables] of [
      [local(stubSandboxEnv({ DJL_STUB_PAY_KEY: STUB_LIVE_PAY_KEY })), ['DJL_STUB_PAY_KEY']],
      [production({ DJL_STUB_TRAVEL_TOKEN: STUB_TEST_TOKEN }), ['DJL_STUB_TRAVEL_TOKEN']],
    ]) {
      const refused = checkConfig(env, { ...options, liveAdapters });
      assert.deepEqual([refused.ok, refused.summary.variables], [false, variables]);
      assertNoSecrets(refused.message + JSON.stringify(refused.summary));
    }
    // A catalog entry whose adapter is not registered: the check refuses it instead of the first booking.
    const unregistered = checkConfig(local(stubSandboxEnv()), options);
    assert.deepEqual([unregistered.ok, unregistered.summary.variables], [false, ['DJL_TRAVEL_MODE', 'DJL_PAYMENT_MODE']]);
    for (const result of [sandbox, live]) assertNoSecrets(JSON.stringify(result.summary));
    // --probe: health() on each sandbox or live adapter; the stub payment provider reports itself unavailable.
    const probe = await probeProviders(sandbox.adapters);
    assert.deepEqual(probe, { ok: false, health: { travel: 'ok', payments: 'unavailable' } });
  });

});

test('the live contract run builds a sandbox adapter and refuses live credentials', () => {
  const { seen, liveAdapters } = stubProviders();
  const env = stubSandboxEnv();
  assert.equal(sandboxContractAdapter('payments:stub-pay', env, { providerCatalog: STUB_CATALOG, liveAdapters }).id, 'stub-pay');
  assert.deepEqual(seen.factories.map(({ mode }) => mode), ['sandbox']);
  assert.deepEqual(refusal(() => sandboxContractAdapter('payments:stub-pay', { ...env, DJL_STUB_PAY_KEY: STUB_LIVE_PAY_KEY },
    { providerCatalog: STUB_CATALOG, liveAdapters })).variables, ['DJL_STUB_PAY_KEY']);
  assert.deepEqual(refusal(() => sandboxContractAdapter('travel:nope', env, { providerCatalog: STUB_CATALOG })).variables, ['DJL_CONTRACT_LIVE']);
});

describe('the provider catalog, the schema and .env.example stay in step', () => {
  const example = readFileSync(new URL('../../../services/api/.env.example', import.meta.url), 'utf8');
  for (const [port, entries] of Object.entries(LIVE_PROVIDERS)) {
    for (const [id, entry] of Object.entries(entries)) {
      test(port + ':' + id + ' declares its variables, secrets and, for travel and payments, both key patterns', () => {
        for (const name of [...(entry.variables ?? []), ...(entry.secrets ?? [])]) {
          const variable = API_VARIABLES.find(item => item.name === name);
          assert.ok(variable, name + ' is declared in config/schema.mjs');
          assert.deepEqual([variable.local, variable.production], ['optional', 'optional'], name + ' is required only when selected');
          assert.match(example, new RegExp('^#? ?' + name + '=$', 'm'), name + ' is in .env.example with an empty value');
        }
        for (const name of entry.secrets ?? []) {
          const variable = API_VARIABLES.find(item => item.name === name);
          assert.deepEqual([variable.secret, variable.file], [true, true], name + ' is a secret with the _FILE form');
        }
        if (['travel', 'payments'].includes(port)) {
          const checks = credentialChecks(entry);
          assert.ok(checks.length, 'declares testKeyPattern and liveKeyPattern');
          for (const check of checks) {
            assert.ok([...(entry.secrets ?? []), ...(entry.variables ?? [])].includes(check.variable), 'the guarded key is one of its settings');
            assert.ok(check.test && check.live, 'both patterns');
          }
        }
      });
    }
  }
  test('the catalog check runs over the registered providers: duffel (travel) and stripe (payments)', () => {
    assert.deepEqual(Object.fromEntries(Object.entries(LIVE_PROVIDERS).map(([port, ids]) => [port, Object.keys(ids)])),
      { travel: ['duffel'], payments: ['stripe'], keys: [], identity: [] });
  });
});
