import { createHmac } from 'node:crypto';
import { localExtensions } from './config/local.mjs';
import { ConfigError } from './config/problems.mjs';
import { productionConfig } from './config/production.mjs';
import { sandboxConfig, sandboxSelected } from './config/sandbox.mjs';
import { ENVIRONMENTS } from './config/schema.mjs';

export { ConfigError };

/**
 * Which environment the process asks for. DJL_ENVIRONMENT wins; otherwise NODE_ENV=production
 * selects production so a production container can never silently boot synthetic mode.
 * @param {Record<string, string|undefined>} environment
 * @returns {'local'|'production'}
 */
export function resolveEnvironment(environment = process.env) {
  const requested = environment.DJL_ENVIRONMENT;
  if (requested !== undefined && requested !== '') {
    if (!ENVIRONMENTS.includes(requested)) {
      throw new ConfigError('Unknown runtime environment.', [{ variable: 'DJL_ENVIRONMENT', issue: 'must be local or production' }]);
    }
    return requested;
  }
  return environment.NODE_ENV === 'production' ? 'production' : 'local';
}

/**
 * Load and validate the API configuration for the requested environment.
 * Local returns the synthetic configuration (identical to mockConfig) unless DJL_TRAVEL_MODE or DJL_PAYMENT_MODE
 * names a registered provider: that port then runs the provider's sandbox (config/sandbox.mjs), with every other
 * synthetic check unchanged and test credentials required. Production fails closed with a ConfigError naming every
 * unconfigured provider, secret and setting, and refuses test credentials; values are never printed.
 * @param {Record<string, string|undefined>} [environment]
 * @param {Parameters<typeof productionConfig>[1]} [options]
 */
export function loadConfig(environment = process.env, options = {}) {
  if (resolveEnvironment(environment) === 'production') return productionConfig(environment, options);
  return sandboxSelected(environment) ? sandboxConfig(environment, mockConfig, options) : mockConfig(environment);
}

// The isolated synthetic configuration. Every check below predates the production profile and is
// kept verbatim so local behaviour, messages and derived keys do not change; the additional fields
// (environment, listenHost, allowedHosts, publicOrigins, webauthn, providers, logLevel, trustProxy,
// build, database) come from config/local.mjs and default to today's behaviour.
export function mockConfig(environment = process.env) {
  if (environment.DJL_LOCAL_MODE !== 'synthetic' || environment.NODE_ENV === 'production' ||
      (environment.DJL_ENVIRONMENT && environment.DJL_ENVIRONMENT !== 'local') ||
      ['DJL_TRAVEL_MODE', 'DJL_PAYMENT_MODE'].some(name => environment[name] && environment[name] !== 'mock')) {
    throw new Error('Only the isolated synthetic provider configuration is implemented.');
  }
  const url = environment.DATABASE_URL ? new URL(environment.DATABASE_URL) : null;
  if (!url || !['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname) ||
      !/^\/djl_mock(?:_[a-z0-9_]+)?$/.test(url.pathname) || url.search || url.hash ||
      !['postgres:', 'postgresql:'].includes(url.protocol)) {
    throw new Error('The synthetic API requires a loopback djl_mock PostgreSQL database.');
  }
  const version = environment.DJL_KEY_VERSION ?? 'v1';
  const mockKey = environment.DJL_MOCK_KEY;
  const activeKey = version === 'v1' ? mockKey : environment['DJL_MOCK_KEY_' + version.toUpperCase()];
  const isKey = key => typeof key === 'string' && /^[a-f0-9]{64}$/i.test(key);
  if (!/^v[1-9][0-9]*$/.test(version) || !isKey(activeKey)) throw new Error('The synthetic key service is unavailable.');
  const derive = (name, label) => {
    const value = environment[name];
    if (value !== undefined) {
      if (!isKey(value)) throw new Error('Invalid synthetic service key.');
      return Buffer.from(value, 'hex');
    }
    if (!isKey(mockKey)) throw new Error('Set independent synthetic purpose keys before retiring the v1 wrapping key.');
    return createHmac('sha256', Buffer.from(mockKey, 'hex')).update(label).digest();
  };
  if (!isKey(environment.DJL_LOCAL_IDENTITY_KEY ?? mockKey)) throw new Error('The synthetic identity key is unavailable.');
  const port = Number(environment.PORT ?? 4300);
  if (!Number.isInteger(port) || port < 0 || port > 65535) throw new Error('Invalid API port.');
  const catalogDelayMs=Number(environment.DJL_MOCK_CATALOG_DELAY_MS ?? 0);
  if(!Number.isInteger(catalogDelayMs)||catalogDelayMs<0||catalogDelayMs>5000) throw new Error('Mock catalog delay must be 0 to 5000 milliseconds.');
  const fixedClock = environment.DJL_FIXED_CLOCK ? new Date(environment.DJL_FIXED_CLOCK) : undefined;
  if (fixedClock && !Number.isFinite(fixedClock.getTime())) throw new Error('Invalid synthetic clock.');
  const extensions = localExtensions(environment);
  const startedAt = Date.now();
  return {
    port, catalogDelayMs, databaseUrl: environment.DATABASE_URL,
    idempotencyKey: derive('DJL_IDEMPOTENCY_KEY', 'synthetic-djl-idempotency-v1'),
    webhookSecret: derive('DJL_WEBHOOK_KEY', 'synthetic-djl-webhook-v1'),
    lookupKey: derive('DJL_LOOKUP_KEY', 'synthetic-djl-traveler-lookup-v1'),
    now: fixedClock ? () => new Date(fixedClock.getTime() + Date.now() - startedAt) : () => new Date(),
    ...extensions,
  };
}
