// Local key emulator. Synthetic environments only.
//
// Key-encryption keys are 64-character hex values read from the environment on
// every call, so rotation drills can add and retire versions at run time:
//   v1 -> DJL_MOCK_KEY, vN -> DJL_MOCK_KEY_VN, active version -> DJL_KEY_VERSION (default v1).
// Wrapping uses AES-256-GCM with the additional data "wrap" + context, which is
// byte-for-byte the format earlier builds wrote, so existing envelopes still open.

import { createCipheriv, createDecipheriv, randomBytes } from 'node:crypto';
import { keyFailure, versionPattern } from './port.mjs';

const hexKey = /^[a-f0-9]{64}$/i;

function seal(key, plain, aad) {
  const iv = randomBytes(12), cipher = createCipheriv('aes-256-gcm', key, iv, { authTagLength: 16 });
  cipher.setAAD(Buffer.from(aad));
  const payload = Buffer.concat([cipher.update(plain), cipher.final()]);
  return { nonce: iv.toString('base64'), tag: cipher.getAuthTag().toString('base64'), ciphertext: payload.toString('base64') };
}

function open(key, box, aad) {
  const nonce = Buffer.from(box.nonce, 'base64');
  if (nonce.length !== 12) throw new Error('nonce');
  const cipher = createDecipheriv('aes-256-gcm', key, nonce, { authTagLength: 16 });
  cipher.setAAD(Buffer.from(aad));
  cipher.setAuthTag(Buffer.from(box.tag, 'base64'));
  return Buffer.concat([cipher.update(Buffer.from(box.ciphertext, 'base64')), cipher.final()]);
}

// Matches security/core.mjs syntheticEnvironment(): either production marker disables the emulator.
export function synthetic(env) {
  return env.NODE_ENV !== 'production' && env.DJL_ENVIRONMENT !== 'production' && env.DJL_LOCAL_MODE === 'synthetic';
}

export function createEnvLocalKeyProvider({ env = process.env } = {}) {
  function guard() {
    if (!synthetic(env)) {
      throw keyFailure('MOCK_DISABLED', 'The synthetic identity provider requires the isolated local environment.');
    }
  }
  function keyFor(version) {
    guard();
    if (typeof version !== 'string' || !versionPattern.test(version)) throw keyFailure('KEY_CONTEXT_INVALID');
    const hex = version === 'v1' ? env.DJL_MOCK_KEY : env['DJL_MOCK_KEY_' + version.toUpperCase()];
    if (!hex || !hexKey.test(hex)) throw keyFailure('KEY_UNAVAILABLE');
    return Buffer.from(hex, 'hex');
  }
  function activeVersion() {
    guard();
    const version = env.DJL_KEY_VERSION || 'v1';
    if (!versionPattern.test(version)) throw keyFailure('KEY_CONTEXT_INVALID');
    return version;
  }
  return {
    name: 'env-local',
    activeVersion,
    wrap({ version, dataKey, context }) {
      if (!Buffer.isBuffer(dataKey) || dataKey.length !== 32 || typeof context !== 'string') throw keyFailure('KEY_CONTEXT_INVALID');
      const key = keyFor(version);
      try { return seal(key, dataKey, 'wrap' + context); } finally { key.fill(0); }
    },
    unwrap({ version, box, context }) {
      const key = keyFor(version);
      try {
        if (!box || typeof box !== 'object' || typeof context !== 'string') throw new Error('box');
        return open(key, box, 'wrap' + context);
      } catch {
        throw keyFailure('KEY_CONTEXT_INVALID');
      } finally {
        key.fill(0);
      }
    },
    status() {
      try {
        keyFor(activeVersion()).fill(0);
        return { ok: true };
      } catch (error) {
        return { ok: false, code: error.code ?? 'KEY_UNAVAILABLE' };
      }
    },
  };
}
