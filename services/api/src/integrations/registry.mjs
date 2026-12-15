// Provider registry: resolves the configured adapter for each port. Local mode returns the
// synthetic adapters; any other selection must be a registered live adapter, otherwise the call
// throws ProviderUnavailableError (fail closed, never a silent fallback to mocks).
//
// Adding a live adapter: write one module from live-template.mjs, add its factory to LIVE_ADAPTERS
// below and its required variables to config/providers.mjs LIVE_PROVIDERS.
//
// Modes (config/providers.mjs providerMode): the synthetic id is mock mode and never builds a live adapter, so no
// network client exists. A registered id runs in sandbox mode in the local environment and in live mode in
// production. Its factory is called as factory(config, {...dependencies, mode, settings}): `mode` is 'sandbox' or
// 'live' and `settings` holds the provider's variables and secrets by name, exactly as its LIVE_PROVIDERS entry
// lists them, read and mode-checked by the config loader (a sandbox config never carries a live credential).
import * as travel from './travel/mock.mjs';
import { registeredKinds } from './travel/kinds/index.mjs';
import { ProviderRejectedError, ProviderUnavailableError, withProviderErrors } from './errors.mjs';
import { assertSupportedKind } from './capabilities.mjs';
import { assertPort } from './ports.mjs';
import { mockPaymentProvider } from './payments/mock-port.mjs';
import { verifyMockWebhook } from './payments/mock-signature.mjs';
import { LIVE_PROVIDERS, providerMode } from '../config/providers.mjs';
import { credentialProblems } from '../config/provider-credentials.mjs';
import { createStripePaymentProvider } from './payments/stripe.mjs';
import { duffelTravelFactory } from './travel/duffel.mjs';

/**
 * Live adapter factories: (config, {...dependencies, mode, settings}) => adapter. Each has a LIVE_PROVIDERS entry.
 * @type {{travel: Record<string, Function>, payments: Record<string, Function>}}
 */
export const LIVE_ADAPTERS = Object.freeze({
  travel: Object.freeze({ duffel: duffelTravelFactory }),
  payments: Object.freeze({ stripe: createStripePaymentProvider }),
});

export const MOCK_TRAVEL_KINDS = Object.freeze(registeredKinds().map(module => module.kind));
const MOCK_TRAVEL_CAPABILITIES = Object.freeze(['search', 'reprice', 'book', 'receipt', 'cancel', 'cancel_quote', 'refund', 'webhooks']);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const SAFE_ID = /^[a-z][a-z0-9-]{1,39}$/;
const provider = 'mock';

// Synthetic orders carry synthetic supplier references (contract v1.2.6).
const toOrder = row => row ? { bookingId: row.booking_id, providerRef: row.provider_ref, status: row.status, ...travel.syntheticReferences(row) } : null;

function requireBookingId(value, operation) {
  if (typeof value !== 'string' || !UUID.test(value)) throw new ProviderRejectedError('INVALID_INPUT', { provider, operation });
  return value;
}

/**
 * TravelSupplier port over the stable synthetic facade in travel/mock.mjs.
 * @param {{db?: import('pg').Pool, webhookSecret?: Buffer}} dependencies
 * @returns {import('./ports.mjs').TravelSupplier}
 */
export function mockTravelSupplier({ db, webhookSecret } = {}) {
  const store = operation => {
    if (!db) throw new ProviderUnavailableError({ provider, operation });
    return travel.mockTravel(db);
  };
  const call = (operation, signal, run) => withProviderErrors({ provider, operation }, () => {
    signal?.throwIfAborted();
    return run();
  });
  return assertPort('TravelSupplier', {
    id: provider,
    kinds: MOCK_TRAVEL_KINDS,
    capabilities(kind) {
      assertSupportedKind(kind, MOCK_TRAVEL_KINDS);
      return [...MOCK_TRAVEL_CAPABILITIES];
    },
    async search(kind, criteria = {}, { signal, now } = {}) {
      assertSupportedKind(kind, MOCK_TRAVEL_KINDS);
      return call('search', signal, () => travel.searchOffers(kind, criteria, { now }));
    },
    async getOffer(offerRef, criteria = {}, { signal, now } = {}) {
      return call('getOffer', signal, () => travel.getOffer(offerRef, criteria, { now }));
    },
    async reprice(offer, { signal } = {}) {
      return call('reprice', signal, () => travel.reprice(offer));
    },
    async quoteCancellation(offer, { now, signal } = {}) {
      return call('quoteCancellation', signal, () => {
        const terms = travel.cancellationTerms(offer, now ?? new Date());
        return { feeMinor: terms.feeMinor, currency: offer.currency, deadline: terms.deadline };
      });
    },
    // Traveler details (travelers, contact) are accepted and ignored: the synthetic supplier needs none.
    async create({ bookingId, offer } = {}, { now = new Date(), signal } = {}) {
      requireBookingId(bookingId, 'create');
      if (!offer || typeof offer.id !== 'string') throw new ProviderRejectedError('INVALID_INPUT', { provider, operation: 'create' });
      return call('create', signal, async () => toOrder(await store('create').create(
        { id: bookingId, offer, scenario: offer.scenario ?? 'standard' }, now)));
    },
    async lookup({ bookingId } = {}, { signal } = {}) {
      requireBookingId(bookingId, 'lookup');
      return call('lookup', signal, async () => toOrder(await store('lookup').lookup(bookingId)));
    },
    async cancel({ bookingId } = {}, { signal } = {}) {
      requireBookingId(bookingId, 'cancel');
      return call('cancel', signal, async () => toOrder(await store('cancel').cancel(bookingId)));
    },
    verifyWebhook(raw, headers) {
      return verifyMockWebhook(webhookSecret, 'travel', raw, headers);
    },
    async health() {
      if (!db) return { ok: false };
      const { rows } = await db.query('SELECT available FROM mock_provider_health WHERE provider=$1', ['travel']);
      return { ok: rows[0]?.available === true };
    },
  });
}

function resolve(port, portName, config, dependencies, mockFactory) {
  const id = config?.providers?.[port] ?? 'mock';
  if (id === 'mock') {
    // Mocks run only in the isolated local environment; a config without an explicit local
    // environment (or any production config) is refused.
    if (config?.environment !== 'local') throw new ProviderUnavailableError({ provider: 'mock', operation: 'configure' });
    return mockFactory({ db: dependencies.db, webhookSecret: config.webhookSecret });
  }
  const factories = dependencies.liveAdapters?.[port] ?? LIVE_ADAPTERS[port];
  const factory = typeof id === 'string' && SAFE_ID.test(id) && Object.hasOwn(factories, id) ? factories[id] : undefined;
  const refused = () => new ProviderUnavailableError({ provider: SAFE_ID.test(String(id)) ? id : undefined, operation: 'configure' });
  if (typeof factory !== 'function') throw refused();
  // A live adapter runs only in an explicit environment: sandbox locally, live in production.
  const mode = providerMode(config?.environment, port, id);
  if (mode !== 'sandbox' && mode !== 'live') throw refused();
  // Defence in depth: the settings the config loader read must still satisfy the provider's key patterns for this mode.
  // A travel or payment entry that declares no key patterns, or a required variable or secret that is missing, is
  // refused in both sandbox and live mode, so no adapter is built without a mode-checked credential. (An id without a
  // catalog entry never reaches here from a loaded config: config/sandbox.mjs and config/production.mjs refuse it.)
  const settings = config?.providerSettings?.[port] ?? {};
  const entry = (dependencies.providerCatalog ?? LIVE_PROVIDERS)[port]?.[id];
  if (entry && [...(entry.variables ?? []), ...(entry.secrets ?? [])].some(name => typeof settings[name] !== 'string' || !settings[name])) throw refused();
  if (entry && credentialProblems({ port, mode, entry, settings, selector: port }).length) throw refused();
  return assertPort(portName, factory(config, { ...dependencies, mode, settings }));
}

/**
 * @param {object} config result of loadConfig()/mockConfig()
 * @param {{db?: import('pg').Pool, liveAdapters?: object, providerCatalog?: object, fetch?: typeof fetch}} [dependencies]
 * @returns {import('./ports.mjs').TravelSupplier}
 */
export function travelProvider(config, dependencies = {}) {
  return resolve('travel', 'TravelSupplier', config, dependencies, mockTravelSupplier);
}

/**
 * @param {object} config result of loadConfig()/mockConfig()
 * @param {{db?: import('pg').Pool, liveAdapters?: object, providerCatalog?: object, fetch?: typeof fetch}} [dependencies]
 * @returns {import('./ports.mjs').PaymentProvider}
 */
export function paymentsProvider(config, dependencies = {}) {
  return resolve('payments', 'PaymentProvider', config, dependencies, mockPaymentProvider);
}
