// Builds the adapter a live contract run exercises (DJL_CONTRACT_LIVE=travel:<id> or payments:<id>) the way the API
// builds a sandbox adapter: the provider's catalog entry names its settings, they are read from the environment
// (NAME or NAME_FILE) and refused unless they are test credentials, and the registry hands them to the factory with
// mode 'sandbox'. A contract run therefore can never run against live credentials.
//
//   const adapter = sandboxContractAdapter(process.env.DJL_CONTRACT_LIVE);
//   describeTravelSupplier('duffel (sandbox)', () => ({ adapter }), { ... });
import { ConfigError, problemCollector } from '../../../services/api/src/config/problems.mjs';
import { readProviderSettings, withProviderSettings } from '../../../services/api/src/config/provider-credentials.mjs';
import { LIVE_PROVIDERS, PROVIDER_PORTS } from '../../../services/api/src/config/providers.mjs';
import { paymentsProvider, travelProvider } from '../../../services/api/src/integrations/registry.mjs';

const resolvers = { travel: travelProvider, payments: paymentsProvider };

/**
 * @param {string} selection 'travel:<id>' or 'payments:<id>'
 * @param {Record<string, string|undefined>} [env]
 * @param {{providerCatalog?: object, liveAdapters?: object, dependencies?: object}} [options] tests only
 */
export function sandboxContractAdapter(selection, env = process.env, { providerCatalog = LIVE_PROVIDERS, liveAdapters, dependencies = {} } = {}) {
  const [port, id] = String(selection ?? '').split(':');
  if (!Object.hasOwn(resolvers, port) || !id || !Object.hasOwn(providerCatalog[port] ?? {}, id)) {
    throw new ConfigError('DJL_CONTRACT_LIVE must name a registered provider.', [{ variable: 'DJL_CONTRACT_LIVE', issue: 'use travel:<id> or payments:<id> of a LIVE_PROVIDERS entry' }]);
  }
  const collector = problemCollector();
  const settings = readProviderSettings(env, { port, mode: 'sandbox', entry: providerCatalog[port][id], selector: PROVIDER_PORTS[port].variable, collector });
  if (collector.size) throw new ConfigError('The live contract run needs the provider\'s test credentials.', collector.problems);
  const config = withProviderSettings({ environment: 'local', providers: { [port]: id } }, { [port]: settings });
  return resolvers[port](config, { ...dependencies, providerCatalog, ...(liveAdapters ? { liveAdapters } : {}) });
}
