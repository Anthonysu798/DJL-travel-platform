// Fail-closed key provider used when no real key service is configured.
// Every operation is refused, so nothing is ever encrypted under a fallback key.

import { keyFailure } from './port.mjs';

export function createUnconfiguredKeyProvider({ reason = 'No key provider is configured for this environment.' } = {}) {
  const refuse = () => { throw keyFailure('KEY_PROVIDER_UNCONFIGURED', 'The key service is unavailable.'); };
  return {
    name: 'unconfigured',
    reason,
    activeVersion: refuse,
    wrap: refuse,
    unwrap: refuse,
    status: () => ({ ok: false, code: 'KEY_PROVIDER_UNCONFIGURED' }),
  };
}
