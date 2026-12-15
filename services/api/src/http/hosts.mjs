import { ServiceError } from '../errors.mjs';

// Loopback names plus the Android emulator's alias for the host machine.
export const defaultAllowedHosts = Object.freeze(['127.0.0.1', 'localhost', '[::1]', '10.0.2.2']);

const hostHeader = /^(\[[0-9a-fA-F:.]+\]|[A-Za-z0-9.-]+)(?::([0-9]{1,5}))?$/;

/** Splits a Host header into a host name (compared exactly, as before) and optional port, or null when malformed. */
export function parseHost(value) {
  const match = typeof value === 'string' ? hostHeader.exec(value) : null;
  if (!match) return null;
  return { name: match[1], port: match[2] };
}

/**
 * Builds the Host/Origin guard from config, falling back to today's loopback rule.
 * Browsers reach the API through their audience gateways, which send no Origin; native clients send none either.
 * A browser Origin is accepted only when it names this exact host (http locally, https in production).
 */
export function hostPolicy(config = {}) {
  const configured = Array.isArray(config.allowedHosts) && config.allowedHosts.length &&
    config.allowedHosts.every(host => typeof host === 'string' && host.length > 0)
    ? config.allowedHosts : defaultAllowedHosts;
  const allowed = new Set(configured);
  const scheme = config.environment === 'production' ? 'https://' : 'http://';
  return function assertHostAllowed(headers) {
    const host = headers.host || '';
    const parsed = parseHost(host);
    // An entry is a bare name (any port) or name:port (that port only), as config's DJL_ALLOWED_HOSTS allows.
    const listed = parsed && (allowed.has(parsed.name) || (parsed.port !== undefined && allowed.has(parsed.name + ':' + parsed.port)));
    if (!listed) throw new ServiceError('ORIGIN_UNAVAILABLE', 403);
    if (headers.origin && headers.origin !== scheme + host) throw new ServiceError('ORIGIN_UNAVAILABLE', 403);
  };
}
