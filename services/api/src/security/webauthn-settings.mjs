// WebAuthn relying-party settings for staff passkeys.
//
// config.webauthn = { rpId, origins } when the configuration provides it.
// Without it the local defaults apply exactly as before: rpId "localhost" and
// the single origin DJL_STAFF_ORIGIN (default http://localhost:3001).
// Invalid settings fail closed with 503 IDENTITY_UNAVAILABLE.

const hostLabel = '[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?';
const hostname = new RegExp(`^(?=.{1,253}$)${hostLabel}(?:\\.${hostLabel})*$`);
const ipv4 = /^[0-9]+(?:\.[0-9]+){3}$/;
const maxOrigins = 10;

function unavailable() {
  const error = new Error('This action is unavailable.');
  Object.assign(error, { status: 503, statusCode: 503, code: 'IDENTITY_UNAVAILABLE' });
  return error;
}

export function validRpId(value) {
  return typeof value === 'string' && hostname.test(value) && !ipv4.test(value);
}

// An origin is accepted when it is exactly scheme://host[:port], the host is the
// RP ID or one of its subdomains, and the scheme is https. Plain http is only
// accepted for localhost outside production, matching the WebAuthn secure-context rule.
export function validOrigin(value, rpId, { production = false } = {}) {
  if (typeof value !== 'string' || value.length > 300) return false;
  let url;
  try { url = new URL(value); } catch { return false; }
  if (url.origin !== value) return false;
  const host = url.hostname;
  if (host !== rpId && !host.endsWith('.' + rpId)) return false;
  if (url.protocol === 'https:') return true;
  return url.protocol === 'http:' && host === 'localhost' && !production;
}

export function webauthnSettings(config, env = process.env) {
  const production = config?.environment === 'production';
  const supplied = config?.webauthn;
  const rpId = supplied?.rpId ?? 'localhost';
  const origins = supplied?.origins ?? [env.DJL_STAFF_ORIGIN ?? 'http://localhost:3001'];
  if (!validRpId(rpId)) throw unavailable();
  if (!Array.isArray(origins) || origins.length === 0 || origins.length > maxOrigins) throw unavailable();
  if (!origins.every(origin => validOrigin(origin, rpId, { production }))) throw unavailable();
  return { rpId, origins: [...new Set(origins)] };
}
