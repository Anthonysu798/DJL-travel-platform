// Request throttling for the identity endpoints owned by the security package.
//
// Every limiter is keyed by a request source (the socket peer, or the nearest
// forwarded hop when config.trustProxy is true) and, where it matters, by the
// target account. Limits are fixed server-side; clients only see 429 with a
// Retry-After hint and the standard error envelope.

import { createHash } from 'node:crypto';
import { createRateLimiter } from './rate-limit.mjs';

const MINUTE = 60_000;

// Window sizes and budgets. A source is one client address. Locally every
// browser request arrives through a gateway on loopback, so the source budgets
// are sized for a shared local source while still stopping scripted abuse.
export const identityLimits = Object.freeze({
  signUpPerSource: { windowMs: MINUTE, max: 10 },
  passwordPerSource: { windowMs: MINUTE, max: 30 },
  // POST /v1/session: synthetic traveler and staff passkey sign-in. Matches the
  // challenge budget, since every staff sign-in needs one challenge.
  sessionPerSource: { windowMs: MINUTE, max: 60 },
  challengePerSource: { windowMs: MINUTE, max: 60 },
  // Matches the passkey challenge lifetime. One source can hold fewer open
  // challenges for an alias than the per-alias cap, so it cannot lock others out.
  challengePerSourceAlias: { windowMs: 2 * MINUTE, max: 8 },
  stepUpPerSource: { windowMs: MINUTE, max: 30 },
  stepUpPerSession: { windowMs: MINUTE, max: 10 },
});

function httpError(status, code, message, retryAfterSeconds) {
  const error = new Error(message);
  const seconds = Math.max(1, Math.min(86_400, Math.ceil(retryAfterSeconds)));
  Object.assign(error, {
    status, statusCode: status, code, retryAfterSeconds: seconds,
    headers: { 'Retry-After': String(seconds) },
  });
  return error;
}

export function tooManyRequests(retryAfterSeconds) {
  const seconds = Math.max(1, Math.ceil(retryAfterSeconds));
  return httpError(429, 'RATE_LIMITED',
    `Too many requests. Try again in ${seconds} second${seconds === 1 ? '' : 's'}.`, seconds);
}

export function serviceBusy(retryAfterSeconds = 1) {
  return httpError(503, 'SERVICE_BUSY', 'The service is busy. Try again in a moment.', retryAfterSeconds);
}

const ipLike = /^[0-9A-Fa-f:.]{2,45}$/;

function normalizeAddress(value) {
  if (typeof value !== 'string') return null;
  let address = value.trim();
  if (address.startsWith('[') && address.includes(']')) address = address.slice(1, address.indexOf(']'));
  if (address.startsWith('::ffff:') && address.includes('.')) address = address.slice(7);
  return ipLike.test(address) ? address.toLowerCase() : null;
}

// The source address used for per-client budgets. Forwarded headers are read
// only when config.trustProxy is true, and then only the hop appended by the
// trusted proxy (the right-most entry) counts, so a client cannot pick its key.
export function requestSource(request, config) {
  if (config?.trustProxy === true) {
    const header = request?.headers?.['x-forwarded-for'];
    const raw = Array.isArray(header) ? header.join(',') : header;
    if (typeof raw === 'string' && raw.length <= 2048) {
      const forwarded = normalizeAddress(raw.split(',').at(-1));
      if (forwarded) return forwarded;
    }
  }
  return normalizeAddress(request?.socket?.remoteAddress) ?? 'unknown';
}

// Keys never contain raw personal data: target identifiers are hashed.
export function targetKey(value) {
  return createHash('sha256').update(String(value)).digest('base64url').slice(0, 32);
}

export function createIdentityThrottle(limits = identityLimits) {
  const limiters = Object.fromEntries(Object.entries(limits).map(([name, options]) => [name, createRateLimiter(options)]));
  return {
    // All or nothing: when every named budget has room, one unit is taken from
    // each. When any budget is spent, the request is refused with the longest
    // wait and no budget is charged, so a refused request never uses up another
    // budget (such as a session's step-up allowance) or creates rate-limit state.
    check(entries, now) {
      const charges = entries.map(([name, key]) => {
        const limiter = limiters[name];
        if (!limiter) throw new TypeError('Unknown rate limit ' + name);
        return [limiter, name + ':' + key];
      });
      let retryAfterSeconds = 0;
      for (const [limiter, key] of charges) {
        const result = limiter.peek(key, now);
        if (!result.allowed) retryAfterSeconds = Math.max(retryAfterSeconds, result.retryAfterSeconds);
      }
      if (retryAfterSeconds > 0) throw tooManyRequests(retryAfterSeconds);
      // Peek and take run in one synchronous turn, so no other request interleaves.
      for (const [limiter, key] of charges) {
        const result = limiter.take(key, now);
        // Only reachable when one budget and key is listed twice in the same call.
        if (!result.allowed) throw tooManyRequests(result.retryAfterSeconds);
      }
    },
    reset() {
      for (const limiter of Object.values(limiters)) limiter.reset();
    },
  };
}

const throttles = new WeakMap();
const fallback = createIdentityThrottle();

// One throttle per API instance (config object), so separate in-process
// servers, such as test harnesses, never share budgets.
export function identityThrottle(config) {
  if (!config || typeof config !== 'object') return fallback;
  let throttle = throttles.get(config);
  if (!throttle) {
    throttle = createIdentityThrottle();
    throttles.set(config, throttle);
  }
  return throttle;
}
