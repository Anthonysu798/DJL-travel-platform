// In-memory sliding-window rate limiter with bounded memory.
//
// A key may make at most `max` accepted requests in any `windowMs` interval
// (an exact sliding log, so there is no double burst at a window boundary).
// Refused requests are not recorded, so a client that keeps retrying while
// blocked recovers as soon as its oldest accepted request leaves the window.
// peek() answers the same question without recording anything.
//
// Memory is bounded by maxKeys * max timestamps. When the map is full, idle
// keys are swept first and then the least recently used key is evicted.
// Eviction can only make the flooded keys less limited; it never blocks a key
// that has not been seen.
//
// The store is per process. A multi-instance deployment needs a shared store
// behind the same take() contract.

const MAX_WINDOW_MS = 24 * 60 * 60_000;
const MAX_BUDGET = 10_000;

function toMillis(value) {
  return value instanceof Date ? value.getTime() : value;
}

export function createRateLimiter({ windowMs, max, maxKeys = 10_000, clock = Date.now } = {}) {
  if (!Number.isSafeInteger(windowMs) || windowMs < 1 || windowMs > MAX_WINDOW_MS) {
    throw new TypeError('windowMs must be an integer between 1 and 86400000.');
  }
  if (!Number.isSafeInteger(max) || max < 1 || max > MAX_BUDGET) throw new TypeError('max must be an integer between 1 and 10000.');
  if (!Number.isSafeInteger(maxKeys) || maxKeys < 1) throw new TypeError('maxKeys must be a positive integer.');
  if (typeof clock !== 'function') throw new TypeError('clock must be a function.');

  const logs = new Map();

  function prune(hits, at) {
    let expired = 0;
    while (expired < hits.length && hits[expired] + windowMs <= at) expired++;
    if (expired) hits.splice(0, expired);
    return hits;
  }

  // The map is kept in least-recently-used order, so idle keys sit at the front.
  // Sweep from the front and stop at the first live key: each insert costs
  // amortised O(1) instead of a scan of every key, which a flood of new keys
  // would otherwise turn into a CPU cost per request.
  function makeRoom(at) {
    for (const [key, hits] of logs) {
      if (prune(hits, at).length !== 0) break;
      logs.delete(key);
    }
    if (logs.size >= maxKeys) logs.delete(logs.keys().next().value);
  }

  function instant(key, now) {
    if (typeof key !== 'string' || key.length === 0 || key.length > 512) {
      throw new TypeError('A rate-limit key must be a non-empty string of at most 512 characters.');
    }
    const at = toMillis(now ?? clock());
    if (!Number.isFinite(at)) throw new TypeError('The rate-limit clock returned an invalid time.');
    return at;
  }

  // Reports what take() would decide for this key now, without recording a hit,
  // creating state for an unseen key or changing the eviction order. Callers that
  // check several budgets peek at all of them first and take only when all allow.
  function peek(key, now) {
    const at = instant(key, now);
    const hits = logs.get(key);
    let live = 0;
    let oldest = Infinity;
    for (const hit of hits ?? []) {
      if (hit + windowMs <= at) continue;
      live++;
      // Matches take(): a hit stamped after `at` (a clock that moved back) counts as `at`.
      oldest = Math.min(oldest, hit, at);
    }
    if (live >= max) {
      return { allowed: false, remaining: 0, retryAfterSeconds: Math.max(1, Math.ceil((oldest + windowMs - at) / 1000)) };
    }
    // The same remaining count take() would report after recording this request.
    return { allowed: true, remaining: max - live - 1, retryAfterSeconds: 0 };
  }

  function take(key, now) {
    const at = instant(key, now);
    let hits = logs.get(key);
    if (hits) {
      logs.delete(key);
      prune(hits, at);
    } else {
      if (logs.size >= maxKeys) makeRoom(at);
      hits = [];
    }
    logs.set(key, hits);
    // A clock that moves backwards must not grant extra budget.
    if (hits.length && hits.at(-1) > at) hits.fill(at, hits.findIndex(hit => hit > at));
    if (hits.length >= max) {
      return { allowed: false, remaining: 0, retryAfterSeconds: Math.max(1, Math.ceil((hits[0] + windowMs - at) / 1000)) };
    }
    hits.push(at);
    return { allowed: true, remaining: max - hits.length, retryAfterSeconds: 0 };
  }

  return {
    take,
    peek,
    size: () => logs.size,
    reset: () => logs.clear(),
  };
}
