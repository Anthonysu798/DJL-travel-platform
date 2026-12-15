import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { randomBytes } from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { describe, test } from 'node:test';
import { loadConfig } from '../../../services/api/src/config.mjs';
import { bootFailure, loadConfigOrExit } from '../../../services/api/src/config/boot.mjs';
import { MOCK_KEY, localEnv } from './support.mjs';

const apiRoot = fileURLToPath(new URL('../../../services/api/', import.meta.url));
const SECRET = randomBytes(32).toString('hex');

function boot(env) {
  const errors = [];
  const exits = [];
  const config = loadConfigOrExit({ env, writeError: text => errors.push(text), exit: code => { exits.push(code); return undefined; } });
  return { config, errors, exits };
}

describe('boot configuration', () => {
  test('the local stack environment boots unchanged and gains the agreed runtime fields', () => {
    const { config, errors, exits } = boot(localEnv());
    assert.deepEqual(exits, []);
    assert.deepEqual(errors, []);
    assert.equal(config.environment, 'local');
    assert.equal(config.port, 4300);
    assert.equal(config.listenHost, '127.0.0.1');
    assert.deepEqual(config.allowedHosts, ['127.0.0.1', 'localhost', '[::1]', '10.0.2.2']);
    assert.deepEqual(config.identity, { passwordAuth: true });
    assert.equal(config.runWorkers, true);
    assert.equal(config.metricsPort, null);
  });

  test('identity.passwordAuth: on locally unless disabled, off in production unless DJL_PASSWORD_AUTH=1', () => {
    assert.equal(loadConfig(localEnv({ DJL_PASSWORD_AUTH: '0' })).identity.passwordAuth, false);
    assert.equal(loadConfig(localEnv({ DJL_PASSWORD_AUTH: 'true' })).identity.passwordAuth, true);
    const production = { DJL_ENVIRONMENT: 'production' };
    // Production fails closed overall, but the identity rule is evaluated by the shared runtime parser.
    const problems = env => { try { loadConfig(env); } catch (error) { return error.variables; } return []; };
    assert.ok(!problems(production).includes('DJL_PASSWORD_AUTH'));
    assert.ok(problems({ ...production, DJL_PASSWORD_AUTH: 'maybe' }).includes('DJL_PASSWORD_AUTH'));
  });

  test('runtime settings are validated by name: worker switch, metrics port range and clash with PORT', () => {
    assert.equal(loadConfig(localEnv({ DJL_RUN_WORKERS: 'false' })).runWorkers, false);
    assert.equal(loadConfig(localEnv({ DJL_METRICS_PORT: '9464' })).metricsPort, 9464);
    for (const [env, variable] of [
      [{ DJL_RUN_WORKERS: 'sometimes' }, 'DJL_RUN_WORKERS'],
      [{ DJL_METRICS_PORT: '80' }, 'DJL_METRICS_PORT'],
      [{ DJL_METRICS_PORT: 'x' }, 'DJL_METRICS_PORT'],
      [{ PORT: '4391', DJL_METRICS_PORT: '4391' }, 'DJL_METRICS_PORT'],
      [{ DJL_LISTEN_HOST: '0.0.0.0' }, 'DJL_LISTEN_HOST'],
      [{ DJL_ALLOWED_HOSTS: 'api.example.test' }, 'DJL_ALLOWED_HOSTS'],
    ]) {
      const { errors, exits } = boot(localEnv(env));
      assert.deepEqual(exits, [1], variable);
      assert.match(errors[0], new RegExp('^The api cannot start: .*\\n  - ' + variable + ': ', 's'), variable);
      assert.deepEqual(JSON.parse(errors[0].split('\n').at(-1)).variables.includes(variable), true);
    }
  });

  test('production refusal names every missing variable and never prints a value', () => {
    const { errors, exits } = boot({ DJL_ENVIRONMENT: 'production', DJL_IDEMPOTENCY_KEY: SECRET, DJL_WEBHOOK_KEY: 'short' });
    assert.deepEqual(exits, [1]);
    const [text] = errors;
    for (const name of ['DATABASE_URL', 'DJL_ALLOWED_HOSTS', 'DJL_TRAVEL_MODE', 'DJL_KEY_PROVIDER', 'DJL_BUILD_ID', 'DJL_WEBHOOK_KEY']) {
      assert.ok(text.includes(name), name);
    }
    assert.ok(!text.includes(SECRET));
    assert.ok(!text.includes('short'));
    const summary = JSON.parse(text.split('\n').at(-1));
    assert.equal(summary.code, 'CONFIG_INVALID');
    assert.equal(summary.level, 'error');
  });

  test('synthetic refusals keep their fixed, value-free messages', () => {
    const { errors, exits } = boot({ DJL_LOCAL_MODE: 'synthetic', DATABASE_URL: 'postgresql://u:pw-canary@db.example.test/djl_mock', DJL_MOCK_KEY: MOCK_KEY });
    assert.deepEqual(exits, [1]);
    assert.match(errors[0], /The synthetic API requires a loopback djl_mock PostgreSQL database\./);
    assert.ok(!errors[0].includes('pw-canary'));
    assert.ok(!errors[0].includes(MOCK_KEY));
    assert.equal(bootFailure(undefined).split('\n')[0], 'The api cannot start: Configuration is invalid.');
  });
});

describe('entry points exit 1 before opening anything when configuration is refused', () => {
  const run = (script, env) => spawnSync(process.execPath, [script], {
    cwd: apiRoot, env: { PATH: process.env.PATH, ...env }, encoding: 'utf8', timeout: 15_000,
  });

  for (const script of ['src/server.mjs', 'src/worker.mjs']) {
    test(script + ' with an empty environment', () => {
      const result = run(script, {});
      assert.equal(result.status, 1, result.stderr);
      assert.match(result.stderr, /cannot start: Only the isolated synthetic provider configuration is implemented\./);
      assert.equal(result.stdout, '');
    });

    test(script + ' in production lists the unconfigured variables', () => {
      const result = run(script, { DJL_ENVIRONMENT: 'production', DJL_LOOKUP_KEY: SECRET });
      assert.equal(result.status, 1, result.stderr);
      assert.match(result.stderr, /Production configuration is incomplete/);
      assert.match(result.stderr, /DJL_TRAVEL_MODE/);
      assert.ok(!result.stderr.includes(SECRET));
    });
  }
});
