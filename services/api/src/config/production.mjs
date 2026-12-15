// Production configuration. Fails closed: every missing or invalid variable, every synthetic
// setting and every unconfigured provider is collected and reported together, by name only.
import { checkProductionDatabaseUrl, databaseSettings } from './database.mjs';
import { ConfigError, problemCollector } from './problems.mjs';
import { LIVE_PROVIDERS, PROVIDER_ID, PROVIDER_PORTS } from './providers.mjs';
import { readProviderSettings, withProviderSettings } from './provider-credentials.mjs';
import { runtimeSettings } from './runtime.mjs';
import { API_VARIABLES, LOG_LEVELS, isHostname, parseBoolean, parseEnum, parseHostList, parseInteger, parseOrigin } from './schema.mjs';
import { isHexKey, readSecret } from './secrets.mjs';

const MAX_PASSKEY_ORIGINS = 10;
const IPV4_LITERAL = /^[0-9]+(?:\.[0-9]+){3}$/;
const isSet = value => value !== undefined && value !== '';

function forbidSynthetic(env, collector) {
  // A mounted *_FILE form of a synthetic setting is refused as well, so synthetic key material
  // cannot reach a production process through the secret-file convention either.
  for (const variable of API_VARIABLES) {
    if (variable.production !== 'forbidden') continue;
    for (const name of [variable.name, variable.name + '_FILE']) {
      if (isSet(env[name])) collector.invalid(name, 'synthetic setting is not allowed in production');
    }
  }
  for (const name of Object.keys(env)) {
    if (/^DJL_MOCK_KEY_V[1-9][0-9]*(?:_FILE)?$/.test(name)) collector.invalid(name, 'synthetic setting is not allowed in production');
  }
}

function serviceKey(env, name, collector, readFile) {
  const value = readSecret(env, name, collector, { readFile });
  if (value === undefined) {
    collector.missing(name, 'required (or ' + name + '_FILE)');
    return undefined;
  }
  if (!isHexKey(value)) {
    collector.invalid(name, 'must be 64 hexadecimal characters');
    return undefined;
  }
  return Buffer.from(value, 'hex');
}

function providers(env, collector, catalog, readFile) {
  const selected = {};
  const settings = {};
  for (const [port, { variable, synthetic }] of Object.entries(PROVIDER_PORTS)) {
    const id = env[variable];
    if (id === undefined || id === '') {
      collector.missing(variable, 'required: choose a live ' + port + ' provider');
      continue;
    }
    if (id === synthetic) {
      collector.invalid(variable, 'synthetic ' + port + ' provider "' + synthetic + '" is not allowed in production');
      continue;
    }
    const entry = PROVIDER_ID.test(id) && Object.hasOwn(catalog[port] ?? {}, id) ? catalog[port][id] : undefined;
    if (!entry) {
      collector.invalid(variable, 'no live ' + port + ' adapter is registered under that id');
      continue;
    }
    // Live mode: every listed variable and secret is required, and a test credential is refused.
    settings[port] = readProviderSettings(env, { port, mode: 'live', entry, selector: variable, collector, readFile });
    selected[port] = id;
  }
  return { selected, settings };
}

function webauthn(env, staffOrigin, collector) {
  const rpId = env.DJL_WEBAUTHN_RP_ID?.toLowerCase();
  if (!rpId) collector.missing('DJL_WEBAUTHN_RP_ID');
  // WebAuthn RP ids are registrable domains, never IP literals (the passkey module refuses them too).
  else if (!isHostname(rpId) || rpId === 'localhost' || IPV4_LITERAL.test(rpId)) {
    collector.invalid('DJL_WEBAUTHN_RP_ID', 'must be the public staff domain');
  }
  const listed = env.DJL_WEBAUTHN_ORIGINS
    ? env.DJL_WEBAUTHN_ORIGINS.split(',').map(entry => entry.trim()).filter(Boolean)
    : staffOrigin ? [staffOrigin.origin] : [];
  if (listed.length > MAX_PASSKEY_ORIGINS) {
    collector.invalid('DJL_WEBAUTHN_ORIGINS', 'list at most ' + MAX_PASSKEY_ORIGINS + ' origins');
    return { rpId, origins: [] };
  }
  const origins = [];
  for (const raw of listed) {
    const url = parseOrigin(raw, 'DJL_WEBAUTHN_ORIGINS', { requireHttps: true }, collector);
    if (!url) continue;
    if (rpId && url.hostname !== rpId && !url.hostname.endsWith('.' + rpId)) {
      collector.invalid('DJL_WEBAUTHN_ORIGINS', 'each origin must be the RP id or a subdomain of it');
      continue;
    }
    origins.push(url.origin);
  }
  if (!origins.length && rpId) collector.missing('DJL_WEBAUTHN_ORIGINS', 'no valid passkey origin');
  return { rpId, origins };
}

/**
 * @param {Record<string, string|undefined>} env
 * @param {{readFile?: (path:string) => string|Buffer, providerCatalog?: import('./providers.mjs').ProviderCatalog, clock?: () => Date}} [options]
 */
export function productionConfig(env, { readFile, providerCatalog = LIVE_PROVIDERS, clock = () => new Date() } = {}) {
  const collector = problemCollector();
  forbidSynthetic(env, collector);

  const databaseUrl = readSecret(env, 'DATABASE_URL', collector, { readFile });
  if (databaseUrl === undefined) collector.missing('DATABASE_URL', 'required (or DATABASE_URL_FILE)');
  else checkProductionDatabaseUrl(databaseUrl, collector);
  const database = databaseSettings(env, 'production', collector);

  const port = parseInteger(env, 'PORT', { min: 1, max: 65535, fallback: 4300 }, collector);
  const listenHost = env.DJL_LISTEN_HOST || '127.0.0.1';
  if (!isHostname(listenHost) && listenHost !== '::' && listenHost !== '::1') collector.invalid('DJL_LISTEN_HOST', 'must be an IP address or hostname');

  let allowedHosts = [];
  if (!env.DJL_ALLOWED_HOSTS) collector.missing('DJL_ALLOWED_HOSTS');
  else allowedHosts = parseHostList(env.DJL_ALLOWED_HOSTS, 'DJL_ALLOWED_HOSTS', collector);

  const web = env.DJL_WEB_ORIGIN ? parseOrigin(env.DJL_WEB_ORIGIN, 'DJL_WEB_ORIGIN', { requireHttps: true }, collector) : collector.missing('DJL_WEB_ORIGIN');
  const staff = env.DJL_STAFF_ORIGIN ? parseOrigin(env.DJL_STAFF_ORIGIN, 'DJL_STAFF_ORIGIN', { requireHttps: true }, collector) : collector.missing('DJL_STAFF_ORIGIN');
  if (web && staff && web.origin === staff.origin) collector.invalid('DJL_STAFF_ORIGIN', 'must be a dedicated origin, distinct from DJL_WEB_ORIGIN');

  const passkeys = webauthn(env, staff, collector);
  const { selected, settings } = providers(env, collector, providerCatalog, readFile);

  const keys = {
    idempotencyKey: serviceKey(env, 'DJL_IDEMPOTENCY_KEY', collector, readFile),
    webhookSecret: serviceKey(env, 'DJL_WEBHOOK_KEY', collector, readFile),
    lookupKey: serviceKey(env, 'DJL_LOOKUP_KEY', collector, readFile),
  };
  if (keys.idempotencyKey && keys.webhookSecret && keys.lookupKey &&
      new Set([keys.idempotencyKey, keys.webhookSecret, keys.lookupKey].map(key => key.toString('hex'))).size < 3) {
    collector.invalid('DJL_IDEMPOTENCY_KEY', 'service keys must be independent (DJL_WEBHOOK_KEY and DJL_LOOKUP_KEY differ)');
  }

  const logLevel = parseEnum(env, 'DJL_LOG_LEVEL', LOG_LEVELS, 'info', collector);
  const runtime = runtimeSettings(env, 'production', collector, { port });
  const trustProxy = parseBoolean(env, 'DJL_TRUST_PROXY', false, collector);
  const build = env.DJL_BUILD_ID;
  if (!build) collector.missing('DJL_BUILD_ID');
  else if (!/^[A-Za-z0-9._-]{1,64}$/.test(build)) collector.invalid('DJL_BUILD_ID', 'use letters, digits, dot, dash or underscore (max 64)');

  if (collector.size) {
    throw new ConfigError('Production configuration is incomplete; the API refuses to start until every item below is configured.',
      collector.problems);
  }
  return withProviderSettings({
    environment: 'production', service: 'api', build, port, listenHost, allowedHosts,
    publicOrigins: { web: web.origin, staff: staff.origin },
    webauthn: passkeys, providers: selected, logLevel, trustProxy,
    catalogDelayMs: 0, databaseUrl, database, ...keys, ...runtime, now: () => clock(),
  }, settings);
}
