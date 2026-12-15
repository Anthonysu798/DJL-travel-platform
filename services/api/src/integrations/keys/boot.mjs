// Installs the configured key provider at process start.
//
// The composition root passes useKeyProvider (security/core.mjs) so this module stays free of the
// security package. Production refuses to start while keyProviderProblems() reports anything,
// because field encryption would otherwise fail on the first write. Locally the env-local emulator
// is installed exactly as the security module would lazily install it; a problem there (for example
// a retired key version) is reported by readiness instead of blocking boot, as before.

import { keyProviderFor, keyProviderProblems } from './index.mjs';

export class KeyProviderBootError extends Error {
  /** @param {Array<{provider: string, code: string}>} problems */
  constructor(problems) {
    super('The key provider is not configured; field encryption cannot run. Problems: ' +
      problems.map(problem => problem.provider + ' ' + problem.code).join(', ') + '.');
    this.name = 'KeyProviderBootError';
    this.code = 'KEY_PROVIDER_UNCONFIGURED';
    this.problems = problems.map(({ provider, code }) => ({ provider, code }));
  }
}

/**
 * @param {{config: object, useKeyProvider: (provider: object) => void, env?: Record<string, string|undefined>,
 *   providerFor?: typeof keyProviderFor}} input
 * @returns {Promise<{provider: object, problems: Array<{provider: string, code: string}>}>}
 */
export async function installKeyProvider({ config, useKeyProvider, env = process.env, providerFor = keyProviderFor }) {
  const provider = providerFor({ config, env });
  if (typeof provider.init === 'function') {
    try {
      await provider.init();
    } catch {
      // Reported through status() below; the provider stays fail-closed.
    }
  }
  const problems = keyProviderProblems(provider).map(({ provider: name, code }) => ({ provider: name, code }));
  if (config?.environment === 'production' && problems.length) throw new KeyProviderBootError(problems);
  useKeyProvider(provider);
  return { provider, problems };
}

/** Readiness adapter: { health() } reporting only whether the provider can serve. */
export function keyProviderHealth(provider) {
  return {
    health() {
      try {
        return { ok: provider.status().ok === true };
      } catch {
        return { ok: false };
      }
    },
  };
}
