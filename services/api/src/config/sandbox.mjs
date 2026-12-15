// Sandbox mode: the isolated local environment with a real provider's test environment selected for the travel
// and/or payment port. Everything else is the synthetic configuration, unchanged and checked by mockConfig():
// loopback listen address and Host allowlist, the loopback djl_mock database, the local key emulator and the local
// identity provider. Only DJL_TRAVEL_MODE and DJL_PAYMENT_MODE may name a registered provider, and that provider's
// credentials must be test credentials (config/provider-credentials.mjs).
import { ConfigError, problemCollector } from './problems.mjs';
import { LIVE_PROVIDERS, PROVIDER_ID, PROVIDER_PORTS, SANDBOX_PORTS } from './providers.mjs';
import { readProviderSettings, withProviderSettings } from './provider-credentials.mjs';

/** True when the environment selects a non-synthetic travel or payment provider (sandbox mode for that port). */
export function sandboxSelected(env) {
  return SANDBOX_PORTS.some(port => {
    const { variable, synthetic } = PROVIDER_PORTS[port];
    return env[variable] !== undefined && env[variable] !== '' && env[variable] !== synthetic;
  });
}

/**
 * @param {Record<string, string|undefined>} env
 * @param {(env: Record<string, string|undefined>) => object} syntheticConfig mockConfig, applied to the environment
 *   without the sandbox provider selection so every synthetic check still runs
 * @param {{readFile?: (path: string) => string|Buffer, providerCatalog?: import('./providers.mjs').ProviderCatalog}} [options]
 */
export function sandboxConfig(env, syntheticConfig, { readFile, providerCatalog = LIVE_PROVIDERS } = {}) {
  const withoutSelection = { ...env };
  for (const port of SANDBOX_PORTS) delete withoutSelection[PROVIDER_PORTS[port].variable];
  const base = syntheticConfig(withoutSelection);

  const collector = problemCollector();
  const providers = { ...base.providers };
  const settings = {};
  for (const port of SANDBOX_PORTS) {
    const { variable, synthetic } = PROVIDER_PORTS[port];
    const id = env[variable];
    if (id === undefined || id === '' || id === synthetic) continue;
    const entry = PROVIDER_ID.test(id) && Object.hasOwn(providerCatalog[port] ?? {}, id) ? providerCatalog[port][id] : undefined;
    if (!entry) {
      collector.invalid(variable, 'no ' + port + ' provider is registered under that id (use ' + synthetic + ' or a registered provider)');
      continue;
    }
    settings[port] = readProviderSettings(env, { port, mode: 'sandbox', entry, selector: variable, collector, readFile });
    providers[port] = id;
  }
  if (collector.size) {
    throw new ConfigError('Sandbox provider configuration is incomplete; the API refuses to start until every item below is configured.',
      collector.problems);
  }
  return withProviderSettings({ ...base, providers }, settings);
}
