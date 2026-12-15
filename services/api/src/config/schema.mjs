// Declared environment schema for the API service. Every variable the API reads at boot is listed
// here with its rule per environment, so boot validation, .env.example and the operations docs stay
// in step (tests/unit/integrations/config-schema.test.mjs enforces that).
//
// Rules: 'required' must be set; 'optional' may be set; 'derived' has a computed default;
// 'forbidden' must not be set in that environment (synthetic material never reaches production).
//
// Provider variables (DJL_<PROVIDER>_<SETTING>) are declared here as optional in both environments, with
// `provider: '<id>'` and, for credentials, secret: true and file: true. They become required when their provider is
// selected: the provider's LIVE_PROVIDERS entry (config/providers.mjs) lists them, and the sandbox and production
// loaders report each missing one by name. tests/unit/integrations/provider-modes.test.mjs keeps the catalog, this
// schema and .env.example in step.

/**
 * @typedef {'required'|'optional'|'derived'|'forbidden'} Rule
 * @typedef {{name:string, local:Rule, production:Rule, secret?:boolean, file?:boolean, default?:string, provider?:string, description:string}} Variable
 */

/** @type {ReadonlyArray<Readonly<Variable>>} */
export const API_VARIABLES = Object.freeze([
  { name: 'DJL_ENVIRONMENT', local: 'optional', production: 'optional', default: 'local (production when NODE_ENV=production)',
    description: 'Runtime environment: local or production.' },
  { name: 'NODE_ENV', local: 'optional', production: 'optional', description: 'Node runtime mode. production implies DJL_ENVIRONMENT=production.' },
  { name: 'DJL_LOCAL_MODE', local: 'required', production: 'forbidden', description: 'Must be "synthetic" for the isolated local stack.' },
  { name: 'DATABASE_URL', local: 'required', production: 'required', secret: true, file: true,
    description: 'PostgreSQL URL. Local: loopback djl_mock database. Production: TLS settings come from DJL_DB_SSL_*.' },
  { name: 'PORT', local: 'optional', production: 'optional', default: '4300', description: 'API listen port.' },
  { name: 'DJL_LISTEN_HOST', local: 'optional', production: 'optional', default: '127.0.0.1',
    description: 'Listen address. Local mode accepts loopback only.' },
  { name: 'DJL_ALLOWED_HOSTS', local: 'optional', production: 'required', default: '127.0.0.1,localhost,[::1],10.0.2.2',
    description: 'Comma-separated Host header allowlist (hostname, optional :port).' },
  { name: 'DJL_WEB_ORIGIN', local: 'optional', production: 'required', default: 'http://127.0.0.1:3000',
    description: 'Public traveler web origin. Production requires https.' },
  { name: 'DJL_STAFF_ORIGIN', local: 'optional', production: 'required', default: 'http://localhost:3001',
    description: 'Public staff origin (dedicated, distinct from the traveler origin). Production requires https.' },
  { name: 'DJL_WEBAUTHN_RP_ID', local: 'optional', production: 'required', default: 'localhost',
    description: 'WebAuthn relying party id. Local mode accepts only localhost.' },
  { name: 'DJL_WEBAUTHN_ORIGINS', local: 'derived', production: 'optional', default: 'DJL_STAFF_ORIGIN',
    description: 'Comma-separated passkey origins; each must be the RP id or a subdomain of it.' },
  { name: 'DJL_TRAVEL_MODE', local: 'optional', production: 'required', default: 'mock',
    description: 'Travel supplier adapter id. mock: synthetic (local only). A registered id runs its sandbox locally (test credentials only) and live in production (live credentials only). Production refuses mock.' },
  { name: 'DJL_PAYMENT_MODE', local: 'optional', production: 'required', default: 'mock',
    description: 'Payment provider adapter id. mock: synthetic (local only). A registered id runs its sandbox locally (test credentials only) and live in production (live credentials only). Production refuses mock.' },
  { name: 'DJL_KEY_PROVIDER', local: 'optional', production: 'required', default: 'env-local',
    description: 'Key service adapter id. Production refuses env-local.' },
  { name: 'DJL_IDENTITY_PROVIDER', local: 'optional', production: 'required', default: 'local-passkey',
    description: 'Identity adapter id. Production refuses the synthetic local identity provider.' },
  // Duffel travel adapter (DJL_TRAVEL_MODE=duffel). Required only when it is selected (config/providers.mjs LIVE_PROVIDERS).
  { name: 'DJL_DUFFEL_BASE_URL', local: 'optional', production: 'optional',
    description: 'Duffel API origin, https://api.duffel.com. The same origin serves test and live mode; the token decides the mode.' },
  { name: 'DJL_DUFFEL_ACCESS_TOKEN', local: 'optional', production: 'optional', secret: true, file: true,
    description: 'Duffel access token (read-write). Sandbox accepts only duffel_test_ tokens, live only duffel_live_ tokens.' },
  { name: 'DJL_DUFFEL_WEBHOOK_SECRET', local: 'optional', production: 'optional', secret: true, file: true,
    description: 'Secret Duffel returned when the webhook was created; verifies X-Duffel-Signature. Unset: no webhooks capability.' },
  { name: 'DJL_DUFFEL_STAYS', local: 'optional', production: 'optional',
    description: 'on or off (default off). on offers hotels through Duffel Stays, which needs separate access from Duffel; off declares flights only, so hotels stay hidden.' },
  // Stripe payment adapter (DJL_PAYMENT_MODE=stripe). Required only when it is selected (config/providers.mjs LIVE_PROVIDERS).
  { name: 'DJL_STRIPE_SECRET_KEY', local: 'optional', production: 'optional', secret: true, file: true,
    description: 'Stripe secret (sk_) or restricted (rk_) API key. Sandbox accepts only sk_test_/rk_test_ keys, live only sk_live_/rk_live_ keys.' },
  { name: 'DJL_STRIPE_WEBHOOK_SECRET', local: 'optional', production: 'optional', secret: true, file: true,
    description: 'Signing secret (whsec_) of the Stripe webhook endpoint; verifies Stripe-Signature. Required when stripe is selected.' },
  { name: 'DJL_STRIPE_PUBLISHABLE_KEY', local: 'optional', production: 'optional',
    description: 'Stripe publishable key the web and mobile checkouts load Stripe with, served by GET /v1/payment-config. Not a secret. Sandbox accepts only pk_test_ keys, live only pk_live_ keys. Required when stripe is selected.' },
  { name: 'DJL_LOG_LEVEL', local: 'optional', production: 'optional', default: 'info', description: 'debug, info, warn or error.' },
  { name: 'DJL_TRUST_PROXY', local: 'optional', production: 'optional', default: 'false',
    description: 'true only behind a TLS-terminating proxy you control. Local mode refuses true.' },
  { name: 'DJL_BUILD_ID', local: 'optional', production: 'required', default: 'local', description: 'Build identifier reported in logs and probes.' },
  { name: 'DJL_PASSWORD_AUTH', local: 'optional', production: 'optional', default: 'local: true, production: false',
    description: 'Traveler email and password sign-in (config.identity.passwordAuth). Production enables it only with 1 or true.' },
  { name: 'DJL_RUN_WORKERS', local: 'optional', production: 'optional', default: 'true',
    description: 'Run the inbox, order, audit-delivery and operations loops inside the API process. Set false when node src/worker.mjs runs them.' },
  { name: 'DJL_METRICS_PORT', local: 'optional', production: 'optional', default: 'unset (no metrics listener)',
    description: 'Serve Prometheus text at GET /metrics on 127.0.0.1:<port> (1024-65535, not PORT). Loopback only.' },
  { name: 'DJL_DB_POOL_MAX', local: 'optional', production: 'optional', default: '10', description: 'Maximum pooled connections (1-100).' },
  { name: 'DJL_DB_IDLE_TIMEOUT_MS', local: 'optional', production: 'optional', default: '10000', description: 'Idle connection timeout (1000-600000).' },
  { name: 'DJL_DB_STATEMENT_TIMEOUT_MS', local: 'optional', production: 'optional', default: 'local: none, production: 30000',
    description: 'Server-side statement_timeout in ms (0 disables; max 600000).' },
  { name: 'DJL_DB_SSL_MODE', local: 'optional', production: 'optional', default: 'local: disable, production: verify-full',
    description: 'disable or verify-full. Production accepts only verify-full.' },
  { name: 'DJL_DB_SSL_CA_FILE', local: 'optional', production: 'optional', description: 'Absolute path to the database CA bundle (PEM).' },
  { name: 'DJL_IDEMPOTENCY_KEY', local: 'derived', production: 'required', secret: true, file: true,
    description: '64 hex chars. Local: derived from DJL_MOCK_KEY when unset.' },
  { name: 'DJL_WEBHOOK_KEY', local: 'derived', production: 'required', secret: true, file: true,
    description: '64 hex chars. Local: derived from DJL_MOCK_KEY when unset.' },
  { name: 'DJL_LOOKUP_KEY', local: 'derived', production: 'required', secret: true, file: true,
    description: '64 hex chars. Local: derived from DJL_MOCK_KEY when unset.' },
  { name: 'DJL_MOCK_KEY', local: 'required', production: 'forbidden', secret: true,
    description: 'Synthetic v1 wrapping key (64 hex chars), generated by infra/local/stack.py.' },
  { name: 'DJL_KEY_VERSION', local: 'optional', production: 'forbidden', default: 'v1',
    description: 'Active synthetic wrapping key version; vN reads DJL_MOCK_KEY_VN.' },
  { name: 'DJL_LOCAL_IDENTITY_KEY', local: 'optional', production: 'forbidden', secret: true,
    description: 'Synthetic staff recovery key (64 hex chars).' },
  { name: 'DJL_FIXED_CLOCK', local: 'optional', production: 'forbidden', description: 'ISO instant for a deterministic synthetic clock.' },
  { name: 'DJL_MOCK_CATALOG_DELAY_MS', local: 'optional', production: 'forbidden', default: '0',
    description: 'Synthetic catalog latency (0-5000 ms).' },
  // Read by security/core.mjs riskSettings() on every booking. Production boot refuses them by name; a process
  // that still sees one outside the synthetic environment holds every booking for review (fails closed).
  { name: 'DJL_VELOCITY_LIMIT', local: 'optional', production: 'forbidden', default: '12',
    description: 'Synthetic risk knob: prior bookings by one owner in the previous minute that put the next one on hold.' },
  { name: 'DJL_RISK_UNAVAILABLE', local: 'optional', production: 'forbidden',
    description: 'Synthetic risk knob: 1 simulates a risk decision outage, so every booking is held for review.' },
]);

export const variableNamed = name => API_VARIABLES.find(variable => variable.name === name);

export const LOOPBACK_HOSTS = Object.freeze(['127.0.0.1', 'localhost', '[::1]', '10.0.2.2']);
export const LOOPBACK_LISTEN = Object.freeze(['127.0.0.1', '::1', 'localhost']);
export const LOG_LEVELS = Object.freeze(['debug', 'info', 'warn', 'error']);
export const ENVIRONMENTS = Object.freeze(['local', 'production']);

const HOSTNAME = /^(?=.{1,253}$)(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)*$/;
const IPV4 = /^(?:25[0-5]|2[0-4]\d|1?\d?\d)(?:\.(?:25[0-5]|2[0-4]\d|1?\d?\d)){3}$/;

export const isHostname = value => typeof value === 'string' && (HOSTNAME.test(value) || IPV4.test(value));

/** Parse an integer within bounds; returns undefined (and reports) when invalid. */
export function parseInteger(env, name, { min, max, fallback }, collector) {
  const raw = env[name];
  if (raw === undefined || raw === '') return fallback;
  if (!/^-?\d+$/.test(raw)) {
    collector.invalid(name, 'must be an integer');
    return fallback;
  }
  const value = Number(raw);
  if (value < min || value > max) {
    collector.invalid(name, 'must be between ' + min + ' and ' + max);
    return fallback;
  }
  return value;
}

export function parseBoolean(env, name, fallback, collector) {
  const raw = env[name];
  if (raw === undefined || raw === '') return fallback;
  if (raw === 'true' || raw === '1') return true;
  if (raw === 'false' || raw === '0') return false;
  collector.invalid(name, 'must be true or false');
  return fallback;
}

export function parseEnum(env, name, allowed, fallback, collector) {
  const raw = env[name];
  if (raw === undefined || raw === '') return fallback;
  if (!allowed.includes(raw)) {
    collector.invalid(name, 'must be one of ' + allowed.join(', '));
    return fallback;
  }
  return raw;
}

/** "host" or "host:port" entries; hostnames are lower-cased. IPv6 must be bracketed. */
export function parseHostList(raw, name, collector) {
  const entries = String(raw).split(',').map(entry => entry.trim().toLowerCase()).filter(Boolean);
  if (!entries.length) {
    collector.invalid(name, 'must list at least one host');
    return [];
  }
  const valid = [];
  for (const entry of entries) {
    const match = /^(\[[0-9a-f:.]+\]|[^:]+)(?::(\d{1,5}))?$/.exec(entry);
    const port = match?.[2] === undefined ? undefined : Number(match[2]);
    const host = match?.[1];
    if (!match || (port !== undefined && (port < 1 || port > 65535)) || !(host.startsWith('[') || isHostname(host))) {
      collector.invalid(name, 'contains an invalid host entry');
      continue;
    }
    valid.push(entry);
  }
  return [...new Set(valid)];
}

/**
 * Parse an origin (scheme://host[:port], no path, query or credentials).
 * @returns {URL|undefined}
 */
export function parseOrigin(raw, name, { requireHttps }, collector) {
  let url;
  try {
    url = new URL(raw);
  } catch {
    collector.invalid(name, 'must be an origin such as https://example.com');
    return undefined;
  }
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password || url.search || url.hash ||
      (url.pathname !== '/' && url.pathname !== '') || raw.replace(/\/$/, '') !== url.origin) {
    collector.invalid(name, 'must be a bare origin without path, query or credentials');
    return undefined;
  }
  if (requireHttps && url.protocol !== 'https:') {
    collector.invalid(name, 'must use https');
    return undefined;
  }
  return url;
}
