// Validate the API configuration without opening the database or listening.
// Usage: node services/api/src/config/check.mjs [--probe]
//   exit 0 with a JSON summary when valid, 1 with variable names when not.
//   The summary names the environment, the provider per port and its mode (mock, sandbox or live). The travel and
//   payment adapters are built through the provider registry, so an id without a registered adapter is refused here
//   rather than at the first booking.
//   --probe additionally calls health() on each sandbox or live travel and payment adapter (one read-only request to
//   each provider); mock ports are never probed and the check never touches the network without --probe.
// Output never contains configuration values.
import { pathToFileURL } from 'node:url';
import { loadConfig } from '../config.mjs';
import { paymentsProvider, travelProvider } from '../integrations/registry.mjs';
import { providerModes } from './providers.mjs';

const RESOLVERS = Object.freeze({ travel: travelProvider, payments: paymentsProvider });
const SELECTORS = Object.freeze({ travel: 'DJL_TRAVEL_MODE', payments: 'DJL_PAYMENT_MODE' });

/**
 * @param {Record<string, string|undefined>} [environment]
 * @param {object} [options] loadConfig options, plus `liveAdapters` (registry factories; tests) and
 *   `resolve` ({travel, payments} resolvers; tests)
 */
export function checkConfig(environment = process.env, options = {}) {
  const { liveAdapters, resolve = RESOLVERS, ...loadOptions } = options ?? {};
  let config;
  try {
    config = loadConfig(environment, loadOptions);
  } catch (error) {
    if (error?.name === 'ConfigError') {
      return { ok: false, summary: { code: 'CONFIG_INVALID', variables: error.variables }, message: error.message };
    }
    // Legacy synthetic checks throw plain errors with fixed, value-free messages.
    return { ok: false, summary: { code: 'CONFIG_INVALID' }, message: String(error?.message ?? 'Configuration is invalid.') };
  }
  const modes = providerModes(config);
  const unresolved = [];
  const adapters = {};
  for (const port of Object.keys(RESOLVERS)) {
    if (modes[port] === 'mock') continue;
    try {
      adapters[port] = resolve[port](config, liveAdapters ? { liveAdapters } : {});
    } catch (error) {
      // PROVIDER_MISCONFIGURED: the adapter refused a setting's format (for example a base URL that is not https).
      const reason = error?.code === 'PROVIDER_MISCONFIGURED'
        ? 'the adapter refused its settings; check the provider\'s variables in docs/integrations/provider-configuration.md'
        : 'no adapter is registered for that id';
      unresolved.push({ variable: SELECTORS[port], reason });
    }
  }
  if (unresolved.length) {
    return {
      ok: false, summary: { code: 'CONFIG_INVALID', variables: unresolved.map(item => item.variable) },
      message: 'The selected provider cannot be built:\n' + unresolved.map(item => '  - ' + item.variable + ': ' + item.reason).join('\n'),
    };
  }
  const result = { ok: true, summary: { code: 'CONFIG_VALID', environment: config.environment, build: config.build,
    providers: config.providers, modes } };
  Object.defineProperty(result, 'adapters', { value: adapters, enumerable: false });
  return result;
}

/**
 * The --probe step: health() on each sandbox or live travel and payment adapter. Never called for mock ports.
 * @returns {Promise<{ok: boolean, health: Record<string, 'ok'|'unavailable'|'not_supported'>}>}
 */
export async function probeProviders(adapters, { timeoutMs = 5_000 } = {}) {
  const health = {};
  for (const [port, adapter] of Object.entries(adapters ?? {})) {
    if (typeof adapter?.health !== 'function') {
      health[port] = 'not_supported';
      continue;
    }
    try {
      const status = await adapter.health({ signal: AbortSignal.timeout(timeoutMs) });
      health[port] = status?.ok === true ? 'ok' : 'unavailable';
    } catch {
      health[port] = 'unavailable';
    }
  }
  return { ok: Object.values(health).every(value => value !== 'unavailable'), health };
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const result = checkConfig();
  if (!result.ok) {
    console.error(result.message);
    console.error(JSON.stringify(result.summary));
    process.exitCode = 1;
  } else if (process.argv.includes('--probe')) {
    const probe = await probeProviders(result.adapters);
    const summary = { ...result.summary, ...(probe.ok ? {} : { code: 'PROVIDER_UNAVAILABLE' }), health: probe.health };
    (probe.ok ? console.log : console.error)(JSON.stringify(summary));
    if (!probe.ok) process.exitCode = 1;
  } else {
    console.log(JSON.stringify(result.summary));
  }
}
