import assert from 'node:assert/strict';
import { createHmac, randomBytes } from 'node:crypto';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { after, describe, test } from 'node:test';
import { ConfigError, loadConfig, mockConfig, resolveEnvironment } from '../../../services/api/src/config.mjs';
import { checkConfig } from '../../../services/api/src/config/check.mjs';

const hex = () => randomBytes(32).toString('hex');
const MOCK_KEY = hex();
const local = (overrides = {}) => ({
  DJL_LOCAL_MODE: 'synthetic', DATABASE_URL: 'postgresql://djl_local:synthetic@127.0.0.1:55439/djl_mock', DJL_MOCK_KEY: MOCK_KEY, ...overrides,
});

const CANARY = { db: 'dbCanaryPassword9', travel: 'travel-canary-token-7', idem: hex(), webhook: hex(), lookup: hex() };
// Travel and payment entries declare test and live key patterns: live mode refuses a provider that does not
// (config/provider-credentials.mjs). The canary values below are the live credentials of these fixture providers.
const catalog = {
  travel: { 'acme-travel': { variables: ['DJL_ACME_BASE_URL'], secrets: ['DJL_ACME_TOKEN'], testKeyPattern: 'travel-test-', liveKeyPattern: 'travel-canary-' } },
  payments: { 'acme-pay': { secrets: ['DJL_ACME_PAY_KEY'], testKeyPattern: 'pay-test', liveKeyPattern: 'pay-canary' } },
  keys: { 'acme-kms': { variables: ['DJL_ACME_KMS_KEY_ID'] } },
  identity: { 'acme-idp': { variables: ['DJL_ACME_IDP_ISSUER'] } },
};
const production = (overrides = {}) => ({
  DJL_ENVIRONMENT: 'production', DATABASE_URL: 'postgresql://app:' + CANARY.db + '@db.internal.example:5432/djl',
  DJL_ALLOWED_HOSTS: 'api.example.test', DJL_WEB_ORIGIN: 'https://www.example.test', DJL_STAFF_ORIGIN: 'https://staff.example.test',
  DJL_WEBAUTHN_RP_ID: 'staff.example.test', DJL_TRAVEL_MODE: 'acme-travel', DJL_PAYMENT_MODE: 'acme-pay', DJL_KEY_PROVIDER: 'acme-kms',
  DJL_IDENTITY_PROVIDER: 'acme-idp', DJL_ACME_BASE_URL: 'https://sandbox.acme.example', DJL_ACME_TOKEN: CANARY.travel,
  DJL_ACME_PAY_KEY: 'pay-canary', DJL_ACME_KMS_KEY_ID: 'kms-key-1', DJL_ACME_IDP_ISSUER: 'https://id.example.test',
  DJL_IDEMPOTENCY_KEY: CANARY.idem, DJL_WEBHOOK_KEY: CANARY.webhook, DJL_LOOKUP_KEY: CANARY.lookup, DJL_BUILD_ID: '2026.12.07-1',
  ...overrides,
});
const problemsOf = (env, options = { providerCatalog: catalog }) => {
  try {
    loadConfig(env, options);
  } catch (error) {
    assert.ok(error instanceof ConfigError, 'expected ConfigError, got ' + error?.name);
    return error;
  }
  assert.fail('expected configuration to be refused');
};
const assertNoSecrets = text => {
  for (const value of [CANARY.db, CANARY.travel, CANARY.idem, CANARY.webhook, CANARY.lookup, MOCK_KEY, 'pay-canary']) {
    assert.ok(!text.includes(value), 'a secret value leaked into the error text');
  }
};

describe('local synthetic configuration', () => {
  test('keeps every existing field and derives the same purpose keys', () => {
    const config = mockConfig(local());
    assert.equal(config.port, 4300);
    assert.equal(config.catalogDelayMs, 0);
    assert.equal(config.databaseUrl, local().DATABASE_URL);
    const derive = label => createHmac('sha256', Buffer.from(MOCK_KEY, 'hex')).update(label).digest();
    assert.deepEqual(config.idempotencyKey, derive('synthetic-djl-idempotency-v1'));
    assert.deepEqual(config.webhookSecret, derive('synthetic-djl-webhook-v1'));
    assert.deepEqual(config.lookupKey, derive('synthetic-djl-traveler-lookup-v1'));
    assert.ok(config.now() instanceof Date);
  });

  test('adds the agreed fields with defaults equal to today', () => {
    const config = mockConfig(local());
    assert.equal(config.environment, 'local');
    assert.equal(config.listenHost, '127.0.0.1');
    assert.deepEqual(config.allowedHosts, ['127.0.0.1', 'localhost', '[::1]', '10.0.2.2']);
    assert.deepEqual(config.publicOrigins, { web: 'http://127.0.0.1:3000', staff: 'http://localhost:3001' });
    assert.deepEqual(config.webauthn, { rpId: 'localhost', origins: ['http://localhost:3001'] });
    assert.deepEqual(config.providers, { travel: 'mock', payments: 'mock', keys: 'env-local', identity: 'local-passkey' });
    assert.equal(config.logLevel, 'info');
    assert.equal(config.trustProxy, false);
    assert.equal(config.build, 'local');
    assert.deepEqual(config.database, { poolMax: 10, idleTimeoutMs: 10_000, connectionTimeoutMs: 5_000, statementTimeoutMs: 0,
      idleInTransactionTimeoutMs: 0, ssl: { mode: 'disable' } });
    assert.deepEqual(loadConfig(local()).allowedHosts, config.allowedHosts);
  });

  test('the stack.py staff origin drives passkey origins; an invalid one disables passkeys instead of failing boot', () => {
    assert.deepEqual(mockConfig(local({ DJL_STAFF_ORIGIN: 'http://localhost:3101' })).webauthn.origins, ['http://localhost:3101']);
    const invalid = mockConfig(local({ DJL_STAFF_ORIGIN: 'https://staff.example.test' }));
    assert.deepEqual(invalid.webauthn.origins, []);
    assert.equal(invalid.publicOrigins.staff, null);
  });

  test('pre-existing refusals keep their messages', () => {
    const cases = [
      [{ DJL_LOCAL_MODE: undefined }, 'Only the isolated synthetic provider configuration is implemented.'],
      [{ NODE_ENV: 'production' }, 'Only the isolated synthetic provider configuration is implemented.'],
      [{ DJL_TRAVEL_MODE: 'duffel' }, 'Only the isolated synthetic provider configuration is implemented.'],
      [{ DJL_ENVIRONMENT: 'production' }, 'Only the isolated synthetic provider configuration is implemented.'],
      [{ DATABASE_URL: 'postgresql://u:p@db.example.com/djl_mock' }, 'The synthetic API requires a loopback djl_mock PostgreSQL database.'],
      [{ DATABASE_URL: 'postgresql://u:p@127.0.0.1/prod' }, 'The synthetic API requires a loopback djl_mock PostgreSQL database.'],
      [{ DJL_MOCK_KEY: 'short' }, 'The synthetic key service is unavailable.'],
      [{ DJL_IDEMPOTENCY_KEY: 'zz' }, 'Invalid synthetic service key.'],
      [{ PORT: 'abc' }, 'Invalid API port.'],
      [{ DJL_MOCK_CATALOG_DELAY_MS: '9000' }, 'Mock catalog delay must be 0 to 5000 milliseconds.'],
      [{ DJL_FIXED_CLOCK: 'not a date' }, 'Invalid synthetic clock.'],
    ];
    for (const [overrides, message] of cases) assert.throws(() => mockConfig(local(overrides)), { message }, JSON.stringify(Object.keys(overrides)));
  });

  test('new local variables can only narrow the synthetic guards', () => {
    const refusals = {
      DJL_LISTEN_HOST: '0.0.0.0', DJL_ALLOWED_HOSTS: 'api.example.com', DJL_WEBAUTHN_RP_ID: 'example.com',
      DJL_WEBAUTHN_ORIGINS: 'http://localhost:3001', DJL_KEY_PROVIDER: 'aws-kms', DJL_IDENTITY_PROVIDER: 'okta', DJL_TRUST_PROXY: 'true',
      DJL_LOG_LEVEL: 'verbose', DJL_BUILD_ID: 'bad id!', DJL_DB_POOL_MAX: '0', DJL_DB_SSL_MODE: 'require',
    };
    for (const [name, value] of Object.entries(refusals)) {
      assert.throws(() => mockConfig(local({ [name]: value })), error => error instanceof ConfigError && error.variables.includes(name), name);
    }
    const narrowed = mockConfig(local({ DJL_ALLOWED_HOSTS: '127.0.0.1:4300', DJL_LISTEN_HOST: '::1', DJL_LOG_LEVEL: 'debug', DJL_BUILD_ID: 'b-1' }));
    assert.deepEqual(narrowed.allowedHosts, ['127.0.0.1:4300']);
    assert.equal(narrowed.listenHost, '::1');
  });
});

describe('environment selection', () => {
  test('DJL_ENVIRONMENT wins and NODE_ENV=production implies production', () => {
    assert.equal(resolveEnvironment({}), 'local');
    assert.equal(resolveEnvironment({ NODE_ENV: 'production' }), 'production');
    assert.equal(resolveEnvironment({ DJL_ENVIRONMENT: 'local' }), 'local');
    assert.throws(() => resolveEnvironment({ DJL_ENVIRONMENT: 'staging' }), ConfigError);
  });
});

describe('production configuration fails closed', () => {
  test('an empty production environment lists every unconfigured provider, secret and setting', () => {
    const error = problemsOf({ NODE_ENV: 'production' }, {});
    for (const name of ['DATABASE_URL', 'DJL_ALLOWED_HOSTS', 'DJL_WEB_ORIGIN', 'DJL_STAFF_ORIGIN', 'DJL_WEBAUTHN_RP_ID', 'DJL_TRAVEL_MODE',
      'DJL_PAYMENT_MODE', 'DJL_KEY_PROVIDER', 'DJL_IDENTITY_PROVIDER', 'DJL_IDEMPOTENCY_KEY', 'DJL_WEBHOOK_KEY', 'DJL_LOOKUP_KEY', 'DJL_BUILD_ID']) {
      assert.ok(error.variables.includes(name), name);
      assert.ok(error.message.includes(name), name + ' in message');
    }
    assert.match(error.message, /refuses to start/);
  });

  test('synthetic providers and settings are refused in production', () => {
    const error = problemsOf(production({ DJL_TRAVEL_MODE: 'mock', DJL_PAYMENT_MODE: 'mock', DJL_KEY_PROVIDER: 'env-local',
      DJL_IDENTITY_PROVIDER: 'local-passkey', DJL_LOCAL_MODE: 'synthetic', DJL_MOCK_KEY: MOCK_KEY, DJL_MOCK_KEY_V2: hex(),
      DJL_FIXED_CLOCK: '2027-01-01T00:00:00Z', DJL_LOCAL_IDENTITY_KEY: hex() }));
    for (const name of ['DJL_TRAVEL_MODE', 'DJL_PAYMENT_MODE', 'DJL_KEY_PROVIDER', 'DJL_IDENTITY_PROVIDER', 'DJL_LOCAL_MODE', 'DJL_MOCK_KEY',
      'DJL_MOCK_KEY_V2', 'DJL_FIXED_CLOCK', 'DJL_LOCAL_IDENTITY_KEY']) assert.ok(error.variables.includes(name), name);
    assertNoSecrets(error.message + JSON.stringify(error.problems));
  });

  test('the synthetic risk knobs are refused by name in production, and allowed locally', () => {
    const error = problemsOf(production({ DJL_VELOCITY_LIMIT: '100000', DJL_RISK_UNAVAILABLE: '0' }));
    for (const name of ['DJL_VELOCITY_LIMIT', 'DJL_RISK_UNAVAILABLE']) {
      assert.ok(error.problems.some(problem => problem.variable === name && /synthetic setting/.test(problem.issue)), name);
    }
    assert.ok(!error.message.includes('100000'), 'values are not echoed');
    assert.ok(problemsOf(production({ DJL_RISK_UNAVAILABLE_FILE: '/run/secrets/risk' })).variables.includes('DJL_RISK_UNAVAILABLE_FILE'));
    // Empty counts as unset, as for every other variable.
    assert.equal(loadConfig(production({ DJL_VELOCITY_LIMIT: '', DJL_RISK_UNAVAILABLE: '' }), { providerCatalog: catalog }).environment, 'production');
    assert.equal(loadConfig(local({ DJL_VELOCITY_LIMIT: '1', DJL_RISK_UNAVAILABLE: '1' })).environment, 'local');
  });

  test('synthetic secrets supplied through the *_FILE convention are refused in production', () => {
    const error = problemsOf(production({ DJL_MOCK_KEY_FILE: '/run/secrets/mock_key', DJL_LOCAL_IDENTITY_KEY_FILE: '/run/secrets/identity',
      DJL_MOCK_KEY_V3_FILE: '/run/secrets/mock_key_v3' }));
    for (const name of ['DJL_MOCK_KEY_FILE', 'DJL_LOCAL_IDENTITY_KEY_FILE', 'DJL_MOCK_KEY_V3_FILE']) {
      assert.ok(error.problems.some(problem => problem.variable === name && /synthetic setting/.test(problem.issue)), name);
    }
    assert.ok(!error.message.includes('/run/secrets'), 'paths are not echoed');
  });

  test('passkey RP ids must be domains and passkey origins are bounded', () => {
    for (const rpId of ['10.0.0.5', '192.168.1.20']) {
      assert.ok(problemsOf(production({ DJL_WEBAUTHN_RP_ID: rpId })).variables.includes('DJL_WEBAUTHN_RP_ID'), rpId);
    }
    const many = Array.from({ length: 11 }, (_, index) => 'https://s' + index + '.staff.example.test').join(',');
    assert.ok(problemsOf(production({ DJL_WEBAUTHN_ORIGINS: many })).variables.includes('DJL_WEBAUTHN_ORIGINS'));
    const ten = Array.from({ length: 10 }, (_, index) => 'https://s' + index + '.staff.example.test').join(',');
    assert.equal(loadConfig(production({ DJL_WEBAUTHN_ORIGINS: ten }), { providerCatalog: catalog }).webauthn.origins.length, 10);
  });

  test('with the shipped (empty) live catalog every provider is reported as unregistered', () => {
    const error = problemsOf(production(), {});
    for (const name of ['DJL_TRAVEL_MODE', 'DJL_PAYMENT_MODE', 'DJL_KEY_PROVIDER', 'DJL_IDENTITY_PROVIDER']) {
      assert.ok(error.problems.some(problem => problem.variable === name && /no live .* adapter is registered/.test(problem.issue)), name);
    }
  });

  test('provider variables are reported by name only, never by value', () => {
    const error = problemsOf(production({ DJL_ACME_TOKEN: undefined, DJL_ACME_BASE_URL: undefined, DJL_TRAVEL_MODE: 'Bad Id' }));
    assert.ok(error.variables.includes('DJL_TRAVEL_MODE'));
    const missing = problemsOf(production({ DJL_ACME_TOKEN: undefined, DJL_ACME_BASE_URL: undefined }));
    assert.ok(missing.variables.includes('DJL_ACME_TOKEN') && missing.variables.includes('DJL_ACME_BASE_URL'));
    assertNoSecrets(missing.message);
  });

  test('origins, hosts and passkeys are validated', () => {
    const cases = {
      DJL_WEB_ORIGIN: { DJL_WEB_ORIGIN: 'http://www.example.test' },
      DJL_STAFF_ORIGIN: { DJL_STAFF_ORIGIN: 'https://www.example.test' },
      DJL_ALLOWED_HOSTS: { DJL_ALLOWED_HOSTS: 'bad host,' },
      DJL_WEBAUTHN_ORIGINS: { DJL_WEBAUTHN_ORIGINS: 'https://evil.example.org' },
      DJL_WEBAUTHN_RP_ID: { DJL_WEBAUTHN_RP_ID: 'localhost' },
      DJL_LISTEN_HOST: { DJL_LISTEN_HOST: 'not a host' },
      PORT: { PORT: '70000' },
      DJL_TRUST_PROXY: { DJL_TRUST_PROXY: 'maybe' },
    };
    for (const [name, overrides] of Object.entries(cases)) assert.ok(problemsOf(production(overrides)).variables.includes(name), name);
    assert.ok(problemsOf(production({ DJL_WEB_ORIGIN: 'https://www.example.test/path' })).variables.includes('DJL_WEB_ORIGIN'));
  });

  test('database must use verified TLS and must not be the synthetic database', () => {
    assert.ok(problemsOf(production({ DJL_DB_SSL_MODE: 'disable' })).variables.includes('DJL_DB_SSL_MODE'));
    assert.ok(problemsOf(production({ DATABASE_URL: 'postgresql://u:p@db.example/djl?sslmode=require' })).variables.includes('DATABASE_URL'));
    assert.ok(problemsOf(production({ DATABASE_URL: 'postgresql://u:p@db.example/djl_mock' })).variables.includes('DATABASE_URL'));
    assert.ok(problemsOf(production({ DATABASE_URL: 'mysql://u:p@db.example/djl' })).variables.includes('DATABASE_URL'));
    assert.ok(problemsOf(production({ DJL_DB_SSL_CA_FILE: 'relative/ca.pem' })).variables.includes('DJL_DB_SSL_CA_FILE'));
  });

  test('service keys must be 64 hex characters and independent', () => {
    assert.ok(problemsOf(production({ DJL_WEBHOOK_KEY: 'short' })).variables.includes('DJL_WEBHOOK_KEY'));
    assert.ok(problemsOf(production({ DJL_WEBHOOK_KEY: CANARY.idem })).variables.includes('DJL_IDEMPOTENCY_KEY'));
  });

  test('a complete production environment yields the agreed shape', () => {
    const config = loadConfig(production({ DJL_TRUST_PROXY: 'true', DJL_LISTEN_HOST: '0.0.0.0', DJL_LOG_LEVEL: 'warn' }), { providerCatalog: catalog });
    assert.equal(config.environment, 'production');
    assert.equal(config.listenHost, '0.0.0.0');
    assert.deepEqual(config.allowedHosts, ['api.example.test']);
    assert.deepEqual(config.publicOrigins, { web: 'https://www.example.test', staff: 'https://staff.example.test' });
    assert.deepEqual(config.webauthn, { rpId: 'staff.example.test', origins: ['https://staff.example.test'] });
    assert.deepEqual(config.providers, { travel: 'acme-travel', payments: 'acme-pay', keys: 'acme-kms', identity: 'acme-idp' });
    assert.equal(config.trustProxy, true);
    assert.equal(config.logLevel, 'warn');
    assert.equal(config.catalogDelayMs, 0);
    assert.equal(config.database.ssl.mode, 'verify-full');
    assert.equal(config.database.statementTimeoutMs, 30_000);
    assert.deepEqual(config.idempotencyKey, Buffer.from(CANARY.idem, 'hex'));
    assert.ok(config.now() instanceof Date);
  });
});

describe('*_FILE secrets', () => {
  const folder = mkdtempSync(join(tmpdir(), 'djl-config-test-'));
  after(() => rmSync(folder, { recursive: true, force: true }));

  test('a mounted secret file replaces the variable and its value never leaks', () => {
    const path = join(folder, 'webhook-key');
    writeFileSync(path, CANARY.webhook + '\n', { mode: 0o600 });
    const config = loadConfig(production({ DJL_WEBHOOK_KEY: undefined, DJL_WEBHOOK_KEY_FILE: path }), { providerCatalog: catalog });
    assert.deepEqual(config.webhookSecret, Buffer.from(CANARY.webhook, 'hex'));
  });

  test('both forms, relative paths, unreadable and empty files are refused by name', () => {
    const empty = join(folder, 'empty');
    writeFileSync(empty, '');
    const cases = [
      [{ DJL_LOOKUP_KEY_FILE: join(folder, 'x') }, 'DJL_LOOKUP_KEY'],
      [{ DJL_LOOKUP_KEY: undefined, DJL_LOOKUP_KEY_FILE: 'relative' }, 'DJL_LOOKUP_KEY_FILE'],
      [{ DJL_LOOKUP_KEY: undefined, DJL_LOOKUP_KEY_FILE: join(folder, 'missing') }, 'DJL_LOOKUP_KEY_FILE'],
      [{ DJL_LOOKUP_KEY: undefined, DJL_LOOKUP_KEY_FILE: empty }, 'DJL_LOOKUP_KEY_FILE'],
    ];
    for (const [overrides, name] of cases) assert.ok(problemsOf(production(overrides)).variables.includes(name), name);
  });
});

describe('config check entry point', () => {
  test('reports success with providers and failure with variable names only', () => {
    const ok = checkConfig(local());
    assert.equal(ok.ok, true);
    assert.equal(ok.summary.environment, 'local');
    const failed = checkConfig({ DJL_ENVIRONMENT: 'production', DJL_WEBHOOK_KEY: CANARY.webhook });
    assert.equal(failed.ok, false);
    assert.equal(failed.summary.code, 'CONFIG_INVALID');
    assert.ok(failed.summary.variables.includes('DJL_TRAVEL_MODE'));
    assertNoSecrets(failed.message + JSON.stringify(failed.summary));
    const legacy = checkConfig({});
    assert.equal(legacy.ok, false);
    assert.match(legacy.message, /synthetic/);
  });
});
