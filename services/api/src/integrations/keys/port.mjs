// Key provider port: wraps and unwraps per-record data keys. This file is the one KeyService contract
// (PM decision 35): integrations/ports.mjs documents it with a JSDoc typedef and re-exports it, and
// docs/integrations/live-adapter-guide.md (KeyService) lists the same methods; a unit test keeps all three equal.
//
// Field encryption (security/core.mjs) generates a fresh 256-bit data key per
// field, encrypts the value locally with AES-256-GCM and asks the key provider
// to wrap the data key under a versioned key-encryption key. Only the provider
// ever sees key-encryption key material.
//
// Contract (all methods are synchronous; an adapter that talks to a remote KMS
// loads or caches what it needs in an optional async init() before serving):
//   name: string
//   activeVersion(): string                       version used for new envelopes ("v1", "v2", ...)
//   wrap({ version, dataKey, context }): Box      context is an opaque binding string
//   unwrap({ version, box, context }): Buffer     the caller zeroes the returned buffer
//   status(): { ok: boolean, code?: string }      readiness without exposing key material
//   init?(): Promise<void>
// A Box is { nonce, tag, ciphertext } as base64 strings.
//
// Failures are thrown as errors with { status, code }:
//   KEY_CONTEXT_INVALID        bad version label or a box that does not authenticate
//   KEY_UNAVAILABLE            the requested key version is not available
//   KEY_PROVIDER_UNCONFIGURED  no usable provider is configured (fails closed)
//   MOCK_DISABLED              the local emulator was used outside synthetic mode

export const versionPattern = /^v[1-9][0-9]*$/;
export const keyErrorCodes = Object.freeze(['KEY_CONTEXT_INVALID', 'KEY_UNAVAILABLE', 'KEY_PROVIDER_UNCONFIGURED', 'MOCK_DISABLED']);

export function keyFailure(code, message = 'This action is unavailable.', status = 503) {
  const error = new Error(message);
  Object.assign(error, { status, statusCode: status, code });
  return error;
}

export function isKeyFailure(error) {
  return Boolean(error) && keyErrorCodes.includes(error.code);
}

// The methods assertKeyProvider checks, besides the `name` property.
export const KEY_PROVIDER_PORT = Object.freeze({
  required: Object.freeze(['activeVersion', 'wrap', 'unwrap', 'status']),
  optional: Object.freeze(['init']),
});

export function assertKeyProvider(adapter) {
  if (!adapter || typeof adapter !== 'object') throw new TypeError('A key provider must be an object.');
  if (typeof adapter.name !== 'string' || !/^[a-z][a-z0-9-]{1,40}$/.test(adapter.name)) {
    throw new TypeError('A key provider needs a short lowercase name.');
  }
  for (const method of KEY_PROVIDER_PORT.required) {
    if (typeof adapter[method] !== 'function') throw new TypeError(`The key provider ${adapter.name} lacks ${method}().`);
  }
  for (const method of KEY_PROVIDER_PORT.optional) {
    if (adapter[method] !== undefined && typeof adapter[method] !== 'function') throw new TypeError(`${method} must be a function.`);
  }
  return adapter;
}
