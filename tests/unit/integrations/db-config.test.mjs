import assert from 'node:assert/strict';
import { test } from 'node:test';
import { poolOptions, settingsFromEnvironment } from '../../../services/api/src/db.mjs';
import { ConfigError } from '../../../services/api/src/config.mjs';

const url = 'postgresql://djl_local:synthetic@127.0.0.1:55439/djl_mock';

test('local defaults equal the node-postgres defaults the synthetic stack always used', () => {
  const options = poolOptions(url, settingsFromEnvironment({}));
  assert.deepEqual(options, { connectionString: url, connectionTimeoutMillis: 5_000, max: 10, idleTimeoutMillis: 10_000 });
});

test('pool size, idle and statement timeouts come from validated variables', () => {
  const options = poolOptions(url, settingsFromEnvironment({ DJL_DB_POOL_MAX: '25', DJL_DB_IDLE_TIMEOUT_MS: '30000', DJL_DB_STATEMENT_TIMEOUT_MS: '15000' }));
  assert.equal(options.max, 25);
  assert.equal(options.idleTimeoutMillis, 30_000);
  assert.equal(options.statement_timeout, 15_000);
  for (const [name, value] of [['DJL_DB_POOL_MAX', '101'], ['DJL_DB_POOL_MAX', 'x'], ['DJL_DB_IDLE_TIMEOUT_MS', '10'], ['DJL_DB_STATEMENT_TIMEOUT_MS', '-1']]) {
    assert.throws(() => settingsFromEnvironment({ [name]: value }), error => error instanceof ConfigError && error.variables.includes(name), name);
  }
});

test('production defaults verify TLS and bound statements; unverified TLS is not offered', () => {
  const settings = settingsFromEnvironment({ DJL_ENVIRONMENT: 'production' });
  assert.equal(settings.ssl.mode, 'verify-full');
  const options = poolOptions('postgresql://app:pw@db.example/djl', settings);
  assert.deepEqual(options.ssl, { rejectUnauthorized: true });
  assert.equal(options.statement_timeout, 30_000);
  assert.equal(options.idle_in_transaction_session_timeout, 60_000);
  assert.equal(options.application_name, 'djl-api');
  assert.throws(() => settingsFromEnvironment({ DJL_ENVIRONMENT: 'production', DJL_DB_SSL_MODE: 'disable' }), ConfigError);
  assert.throws(() => settingsFromEnvironment({ DJL_DB_SSL_MODE: 'require' }), ConfigError);
});

test('a private CA is read from an absolute path and an unreadable one is refused by name', () => {
  const settings = settingsFromEnvironment({ DJL_ENVIRONMENT: 'production', DJL_DB_SSL_CA_FILE: '/run/secrets/db-ca.pem' });
  const options = poolOptions('postgresql://app:pw@db.example/djl', settings, { readFile: () => Buffer.from('-----BEGIN CERTIFICATE-----') });
  assert.deepEqual(options.ssl, { rejectUnauthorized: true, ca: '-----BEGIN CERTIFICATE-----' });
  assert.throws(() => poolOptions('postgresql://app:pw@db.example/djl', settings, { readFile: () => { throw new Error('ENOENT /run/secrets'); } }),
    error => error instanceof ConfigError && error.variables.includes('DJL_DB_SSL_CA_FILE') && !error.message.includes('/run/secrets'));
  assert.throws(() => settingsFromEnvironment({ DJL_DB_SSL_CA_FILE: '/ca.pem' }), ConfigError);
});
