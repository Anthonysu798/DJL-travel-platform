// Chooses the key provider for a configuration.
//
// config.providers.keys names the adapter ('env-local' by default). The local
// emulator is refused in production; any adapter that is not implemented yet
// (for example a cloud KMS) resolves to the fail-closed provider so the API
// can report KEY_PROVIDER_UNCONFIGURED at boot and in readiness.

import { createEnvLocalKeyProvider } from './env-local.mjs';
import { assertKeyProvider } from './port.mjs';
import { createUnconfiguredKeyProvider } from './unconfigured.mjs';

export { assertKeyProvider, isKeyFailure, keyFailure } from './port.mjs';

function environmentOf(config, env) {
  if (config?.environment === 'production' || config?.environment === 'local') return config.environment;
  return env.NODE_ENV === 'production' || env.DJL_ENVIRONMENT === 'production' ? 'production' : 'local';
}

export function keyProviderFor({ config, env = process.env } = {}) {
  const kind = config?.providers?.keys ?? 'env-local';
  const environment = environmentOf(config, env);
  if (kind === 'env-local' && environment !== 'production') return assertKeyProvider(createEnvLocalKeyProvider({ env }));
  const reason = kind === 'env-local'
    ? 'The local key emulator cannot run in production.'
    : `The key provider "${String(kind).slice(0, 40)}" is not available in this build.`;
  return createUnconfiguredKeyProvider({ reason });
}

// Boot and readiness helper: lists what is missing without exposing key material.
export function keyProviderProblems(provider) {
  const state = provider.status();
  return state.ok ? [] : [{ provider: provider.name, code: state.code ?? 'KEY_UNAVAILABLE', reason: provider.reason }];
}
