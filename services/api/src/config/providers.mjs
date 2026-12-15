// Provider ids per port. Synthetic ids run only in local mode. A live adapter becomes selectable by
// adding one entry to LIVE_PROVIDERS (see docs/integrations/live-adapter-guide.md) that names the
// variables it needs; production boot then reports any missing one by name.
//
// Modes: each port runs in one of three modes, chosen by its provider id and the environment together
// (providerMode below). mock: the synthetic id (local only, no network). sandbox: a registered provider id in
// the local environment, with the provider's test credentials. live: a registered provider id in production,
// with live credentials. config/provider-credentials.mjs refuses a live credential in sandbox and a test
// credential in live mode, using the key patterns the provider's entry declares.

export const PROVIDER_PORTS = Object.freeze({
  travel: Object.freeze({ variable: 'DJL_TRAVEL_MODE', synthetic: 'mock' }),
  payments: Object.freeze({ variable: 'DJL_PAYMENT_MODE', synthetic: 'mock' }),
  keys: Object.freeze({ variable: 'DJL_KEY_PROVIDER', synthetic: 'env-local' }),
  identity: Object.freeze({ variable: 'DJL_IDENTITY_PROVIDER', synthetic: 'local-passkey' }),
});

/**
 * @typedef {{variables?: string[], secrets?: string[], optionalSecrets?: string[], optionalVariables?: string[], description?: string, keyVariable?: string,
 *   testKeyPattern?: RegExp|string, liveKeyPattern?: RegExp|string,
 *   keyPatterns?: Record<string, {test: RegExp|string, live: RegExp|string}>}} LiveProviderEntry
 *   keyVariable defaults to the first secret; patterns are a RegExp or a string prefix (see provider-credentials.mjs).
 *   optionalSecrets are read (NAME or NAME_FILE) when set and never reported missing.
 * @typedef {Record<'travel'|'payments'|'keys'|'identity', Record<string, LiveProviderEntry>>} ProviderCatalog
 */

/**
 * Registered live adapters: Duffel (travel) and Stripe (payments). Keys and identity have none yet, so production
 * still fails closed for those two ports.
 * Every travel and payment entry declares its test and live key patterns: sandbox and live mode refuse a provider
 * that does not (config/provider-credentials.mjs).
 * @type {ProviderCatalog}
 */
export const LIVE_PROVIDERS = Object.freeze({
  travel: Object.freeze({
    // Duffel flights and Duffel Stays (integrations/travel/duffel.mjs). One access token serves both; its prefix fixes
    // the mode: test tokens start duffel_test_ (https://duffel.com/docs/api/overview/test-mode), live tokens
    // duffel_live_ (not stated on that page; confirm with Duffel). The webhook secret is optional: without it the
    // adapter declares no webhooks capability.
    duffel: Object.freeze({
      variables: Object.freeze(['DJL_DUFFEL_BASE_URL']),
      secrets: Object.freeze(['DJL_DUFFEL_ACCESS_TOKEN']),
      optionalSecrets: Object.freeze(['DJL_DUFFEL_WEBHOOK_SECRET']),
      // Duffel Stays needs separate access from Duffel; hotels are offered only once it is switched on.
      optionalVariables: Object.freeze(['DJL_DUFFEL_STAYS']),
      keyVariable: 'DJL_DUFFEL_ACCESS_TOKEN',
      testKeyPattern: /^duffel_test_\S+$/,
      liveKeyPattern: /^duffel_live_\S+$/,
      description: 'Duffel flights and stays',
    }),
  }),
  payments: Object.freeze({
    // Stripe (integrations/payments/stripe.mjs): secret or restricted key and the webhook endpoint signing secret, plus
    // the publishable key the web and mobile checkouts load Stripe with (GET /v1/payment-config; not a secret).
    // Key prefixes per mode from https://docs.stripe.com/keys and https://docs.stripe.com/keys/restricted-api-keys
    // (sk_ or rk_, then _test_ in a sandbox and _live_ in live mode; publishable keys pk_test_ and pk_live_). Both keys
    // are guarded, so a sandbox refuses a live publishable key as it refuses a live secret key. The signing secret
    // (whsec_) has no mode.
    stripe: Object.freeze({
      variables: Object.freeze(['DJL_STRIPE_PUBLISHABLE_KEY']),
      secrets: Object.freeze(['DJL_STRIPE_SECRET_KEY', 'DJL_STRIPE_WEBHOOK_SECRET']),
      keyVariable: 'DJL_STRIPE_SECRET_KEY',
      keyPatterns: Object.freeze({
        DJL_STRIPE_SECRET_KEY: Object.freeze({ test: /^(?:sk|rk)_test_\S+$/, live: /^(?:sk|rk)_live_\S+$/ }),
        DJL_STRIPE_PUBLISHABLE_KEY: Object.freeze({ test: /^pk_test_\S+$/, live: /^pk_live_\S+$/ }),
      }),
      description: 'Stripe PaymentIntents with manual capture, refunds and signed webhooks; client card entry with the publishable key',
    }),
  }),
  keys: Object.freeze({}),
  identity: Object.freeze({}),
});

export const PROVIDER_ID = /^[a-z][a-z0-9-]{1,39}$/;

export const PROVIDER_MODES = Object.freeze(['mock', 'sandbox', 'live']);

/** Ports that may run a provider's sandbox in the local environment. Keys and identity stay synthetic locally. */
export const SANDBOX_PORTS = Object.freeze(['travel', 'payments']);

/**
 * The mode a port runs in: mock for its synthetic id, sandbox for any other id in the local environment, live for
 * any other id in production. Undefined when the environment is neither (the registry then refuses the adapter).
 * @param {string|undefined} environment
 * @param {keyof typeof PROVIDER_PORTS} port
 * @param {string|undefined} id
 * @returns {'mock'|'sandbox'|'live'|undefined}
 */
export function providerMode(environment, port, id) {
  if ((id ?? PROVIDER_PORTS[port]?.synthetic) === PROVIDER_PORTS[port]?.synthetic) return 'mock';
  if (environment === 'local') return 'sandbox';
  if (environment === 'production') return 'live';
  return undefined;
}

/** The mode of every port for a loaded configuration, for example {travel: 'sandbox', payments: 'mock', ...}. */
export function providerModes(config) {
  return Object.fromEntries(Object.keys(PROVIDER_PORTS).map(port => [port, providerMode(config?.environment, port, config?.providers?.[port])]));
}

/** Local mode: the synthetic provider for every port. */
export function syntheticProviders() {
  return Object.fromEntries(Object.entries(PROVIDER_PORTS).map(([port, { synthetic }]) => [port, synthetic]));
}
