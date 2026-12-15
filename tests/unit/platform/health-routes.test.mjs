import assert from 'node:assert/strict';
import { describe, test } from 'node:test';
import { loadConfig } from '../../../services/api/src/config.mjs';
import { installKeyProvider, keyProviderHealth, KeyProviderBootError } from '../../../services/api/src/integrations/keys/boot.mjs';
import { createUnconfiguredKeyProvider } from '../../../services/api/src/integrations/keys/unconfigured.mjs';
import { startMetricsServer } from '../../../services/api/src/observability/metrics-server.mjs';
import { createMetrics } from '../../../services/api/src/observability/metrics.mjs';
import { healthRoutes } from '../../../services/api/src/routes/health.mjs';
import { readinessComponents } from '../../../services/api/src/server.mjs';
import { close, localEnv } from './support.mjs';

const HEAD = '032-traveler-sign-up.sql';
const fakeDb = ({ head = HEAD, fail = false } = {}) => ({
  queries: [],
  async query(sql) {
    this.queries.push(sql);
    if (fail) throw new Error('connect ECONNREFUSED 10.1.2.3:5432 password=canary');
    return { rows: [{ name: head }] };
  },
});
const ok = { health: () => ({ ok: true }) };
const down = { health: () => ({ ok: false }) };
const config = { ...loadConfig(localEnv({ DJL_BUILD_ID: 'build-7' })) };

const route = (deps, path, method = 'GET') => healthRoutes({ config, ...deps })({ method, path });

describe('probe routes', () => {
  test('/livez does no I/O and reports the build', async () => {
    const db = fakeDb();
    const result = await route({ database: db }, '/livez');
    assert.equal(result.status, 200);
    assert.equal(result.body.status, 'live');
    assert.equal(result.body.build, 'build-7');
    assert.deepEqual(result.body.checks, { process: 'ok' });
    assert.deepEqual(db.queries, []);
  });

  test('/readyz is 200 at the expected head with blocking components ok; advisory failures are reported only', async () => {
    const result = await route({ database: fakeDb(), health: { expectedHead: HEAD, providers: { registry: ok, keys: ok }, advisory: { travel: down, payments: ok } } }, '/readyz');
    assert.equal(result.status, 200);
    assert.deepEqual(result.body, { status: 'ready', build: 'build-7', checks: {
      config: 'ok', database: 'ok', migrations: 'ok', provider_registry: 'ok', provider_keys: 'ok', advisory_travel: 'unavailable', advisory_payments: 'ok',
    } });
  });

  test('/readyz is 503 when the key provider, registry, database or migration head is not ready, with codes only', async () => {
    const cases = [
      [{ database: fakeDb(), health: { expectedHead: HEAD, providers: { registry: ok, keys: down } } }, 'provider_keys', 'unavailable'],
      [{ database: fakeDb(), health: { expectedHead: HEAD, providers: { registry: down, keys: ok } } }, 'provider_registry', 'unavailable'],
      [{ database: fakeDb({ fail: true }), health: { expectedHead: HEAD } }, 'database', 'unavailable'],
      [{ database: fakeDb({ head: '031-refund-request-binding.sql' }), health: { expectedHead: HEAD } }, 'migrations', 'pending'],
    ];
    for (const [deps, check, value] of cases) {
      const result = await route(deps, '/readyz');
      assert.equal(result.status, 503, check);
      assert.equal(result.body.status, 'not_ready');
      assert.equal(result.body.checks[check], value, check);
      assert.ok(!JSON.stringify(result.body).includes('canary'));
      assert.ok(!JSON.stringify(result.body).includes('10.1.2.3'));
    }
  });

  test('/readyz stays 200 when the database is ahead of this build (rollout and code-only rollback)', async () => {
    const result = await route({ database: fakeDb({ head: '033-car-rentals.sql' }), health: { expectedHead: HEAD, providers: { registry: ok, keys: ok } } }, '/readyz');
    assert.equal(result.status, 200);
    assert.equal(result.body.status, 'ready');
    assert.equal(result.body.checks.migrations, 'ahead');
    const empty = await route({ database: { async query() { return { rows: [] }; } }, health: { expectedHead: HEAD } }, '/readyz');
    assert.equal(empty.status, 503);
    assert.equal(empty.body.checks.migrations, 'pending');
  });

  test('/health and /healthz keep their response; other methods and paths pass through', async () => {
    assert.deepEqual(await route({ database: fakeDb() }, '/healthz'), { status: 200, body: { status: 'ok', mode: 'synthetic' } });
    assert.equal(await route({ database: fakeDb() }, '/readyz', 'POST'), null);
    assert.equal(await route({ database: fakeDb() }, '/v1/hotels'), null);
  });
});

describe('readiness components and key provider boot', () => {
  test('the local configuration resolves the registry and installs the env-local key provider', async () => {
    const installed = [];
    const { provider, problems } = await installKeyProvider({ config, env: localEnv(), useKeyProvider: value => installed.push(value) });
    assert.equal(provider.name, 'env-local');
    assert.deepEqual(problems, []);
    assert.deepEqual(installed, [provider]);
    const components = readinessComponents({ config, database: fakeDb(), keyProvider: provider });
    assert.equal(components.registryOk, true);
    assert.deepEqual(Object.keys(components.providers), ['registry', 'keys']);
    assert.deepEqual(Object.keys(components.advisory), ['travel', 'payments']);
    assert.deepEqual(await components.providers.keys.health(), { ok: true });
  });

  test('an unresolvable registry blocks readiness and offers no advisory adapters', () => {
    const throwing = () => { throw new Error('not registered'); };
    const components = readinessComponents({ config: { environment: 'production', providers: { travel: 'nope' } }, database: fakeDb(),
      keyProvider: createUnconfiguredKeyProvider(), resolve: { travelProvider: throwing, paymentsProvider: throwing } });
    assert.equal(components.registryOk, false);
    assert.deepEqual(components.providers.registry.health(), { ok: false });
    assert.deepEqual(components.providers.keys.health(), { ok: false });
    assert.deepEqual(components.advisory, {});
  });

  test('production refuses to boot on key provider problems and installs nothing', async () => {
    const installed = [];
    await assert.rejects(
      installKeyProvider({ config: { environment: 'production', providers: { keys: 'env-local' } }, env: {}, useKeyProvider: value => installed.push(value) }),
      error => error instanceof KeyProviderBootError && error.code === 'KEY_PROVIDER_UNCONFIGURED' &&
        error.problems.length === 1 && error.problems[0].code === 'KEY_PROVIDER_UNCONFIGURED' && !/[a-f0-9]{64}/.test(error.message));
    assert.deepEqual(installed, []);
  });

  test('a local key problem is reported (readiness) rather than blocking boot, as before', async () => {
    const installed = [];
    const { problems } = await installKeyProvider({ config, env: localEnv({ DJL_KEY_VERSION: 'v2' }), useKeyProvider: value => installed.push(value) });
    assert.deepEqual(problems, [{ provider: 'env-local', code: 'KEY_UNAVAILABLE' }]);
    assert.equal(installed.length, 1);
    assert.deepEqual(keyProviderHealth({ status: () => { throw new Error('boom'); } }).health(), { ok: false });
  });
});

describe('metrics listener', () => {
  test('serves GET /metrics on loopback only and nothing else', async () => {
    const metrics = createMetrics();
    metrics.counter('djl_test_total', 'Test counter.').inc();
    const server = await startMetricsServer({ metrics, port: 0 });
    try {
      assert.equal(server.address().address, '127.0.0.1');
      const base = 'http://127.0.0.1:' + server.address().port;
      const scraped = await fetch(base + '/metrics');
      assert.equal(scraped.status, 200);
      assert.equal(scraped.headers.get('content-type'), metrics.contentType);
      assert.match(await scraped.text(), /^djl_test_total 1$/m);
      assert.equal((await fetch(base + '/')).status, 404);
      assert.equal((await fetch(base + '/metrics', { method: 'POST' })).status, 404);
    } finally {
      await close(server);
    }
    assert.throws(() => startMetricsServer({ metrics, port: 0, host: '0.0.0.0' }), /loopback only/);
  });

  test('a port already in use rejects instead of serving silently', async () => {
    const metrics = createMetrics();
    const first = await startMetricsServer({ metrics, port: 0 });
    try {
      await assert.rejects(startMetricsServer({ metrics, port: first.address().port }), { code: 'EADDRINUSE' });
    } finally {
      await close(first);
    }
  });
});
