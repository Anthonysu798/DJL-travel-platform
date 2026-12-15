import assert from 'node:assert/strict';
import { test } from 'node:test';
import { createRateLimiter } from '../../../services/api/src/security/rate-limit.mjs';
import {
  createIdentityThrottle, identityLimits, identityThrottle, requestSource, serviceBusy, targetKey, tooManyRequests,
} from '../../../services/api/src/security/throttle.mjs';

test('allows max requests per window, then refuses with a Retry-After hint', () => {
  let now = 1_000_000;
  const limiter = createRateLimiter({ windowMs: 60_000, max: 3, clock: () => now });
  for (let index = 0; index < 3; index++) assert.equal(limiter.take('source').allowed, true);
  const refused = limiter.take('source');
  assert.deepEqual(refused, { allowed: false, remaining: 0, retryAfterSeconds: 60 });
  now += 30_000;
  assert.equal(limiter.take('source').retryAfterSeconds, 30);
  now += 30_000;
  assert.equal(limiter.take('source').allowed, true);
});

test('slides the window, so there is no double burst at a boundary', () => {
  const limiter = createRateLimiter({ windowMs: 10_000, max: 2 });
  assert.equal(limiter.take('k', 0).allowed, true);
  assert.equal(limiter.take('k', 9_000).allowed, true);
  assert.equal(limiter.take('k', 9_999).allowed, false);
  // Only the first hit has left the window at 10 s.
  assert.equal(limiter.take('k', 10_000).allowed, true);
  assert.equal(limiter.take('k', 10_001).allowed, false);
  assert.equal(limiter.take('k', 19_000).allowed, true);
});

test('refused requests do not extend the block', () => {
  const limiter = createRateLimiter({ windowMs: 1_000, max: 1 });
  assert.equal(limiter.take('k', 0).allowed, true);
  for (let at = 1; at < 1_000; at += 100) assert.equal(limiter.take('k', at).allowed, false);
  assert.equal(limiter.take('k', 1_000).allowed, true);
});

test('keys are isolated from each other', () => {
  const limiter = createRateLimiter({ windowMs: 60_000, max: 1 });
  assert.equal(limiter.take('a', 0).allowed, true);
  assert.equal(limiter.take('a', 1).allowed, false);
  assert.equal(limiter.take('b', 1).allowed, true);
});

test('memory stays bounded: idle keys are swept, then the least recently used key is evicted', () => {
  const limiter = createRateLimiter({ windowMs: 1_000, max: 1, maxKeys: 3 });
  for (const key of ['a', 'b', 'c']) limiter.take(key, 0);
  assert.equal(limiter.size(), 3);
  limiter.take('d', 5_000);
  assert.equal(limiter.size(), 1, 'expired windows are swept before eviction');
  for (const key of ['e', 'f']) limiter.take(key, 5_000);
  limiter.take('d', 5_001);
  limiter.take('g', 5_001);
  assert.equal(limiter.size(), 3);
  assert.equal(limiter.take('d', 5_002).allowed, false, 'recently used keys survive eviction');
  assert.equal(limiter.take('e', 5_002).allowed, true, 'the least recently used key was evicted');
});

test('a flood of new keys keeps the map at its bound and evicts in least-recently-used order', () => {
  const limiter = createRateLimiter({ windowMs: 60_000, max: 1, maxKeys: 100 });
  limiter.take('victim', 0);
  for (let index = 0; index < 5_000; index++) {
    limiter.take('flood-' + index, 1 + index);
    if (index % 50 === 0) limiter.take('victim', 1 + index);
    assert.ok(limiter.size() <= 100);
  }
  assert.equal(limiter.size(), 100);
  assert.equal(limiter.take('victim', 5_001).allowed, false, 'a key in active use is never evicted by the flood');
  assert.equal(limiter.take('flood-0', 5_001).allowed, true, 'the oldest flood key was evicted');
  // Once the window passes, idle keys at the front are swept before any live key is evicted.
  limiter.take('late', 70_000);
  assert.ok(limiter.size() < 100);
});

test('a clock moving backwards never grants extra budget', () => {
  const limiter = createRateLimiter({ windowMs: 10_000, max: 1 });
  assert.equal(limiter.take('k', 50_000).allowed, true);
  assert.equal(limiter.take('k', 40_000).allowed, false);
});

test('rejects invalid options and keys', () => {
  assert.throws(() => createRateLimiter({ windowMs: 0, max: 1 }), TypeError);
  assert.throws(() => createRateLimiter({ windowMs: 1_000, max: 0 }), TypeError);
  assert.throws(() => createRateLimiter({ windowMs: 1_000, max: 1, maxKeys: 0 }), TypeError);
  const limiter = createRateLimiter({ windowMs: 1_000, max: 1 });
  assert.throws(() => limiter.take(''), TypeError);
  assert.throws(() => limiter.take('x'.repeat(513)), TypeError);
  assert.throws(() => limiter.take('k', Number.NaN), TypeError);
  assert.equal(limiter.take('k', new Date(0)).allowed, true);
});

test('429 and 503 errors carry the standard code, a bounded Retry-After and no internals', () => {
  const limited = tooManyRequests(12.2);
  assert.deepEqual([limited.status, limited.code, limited.retryAfterSeconds], [429, 'RATE_LIMITED', 13]);
  assert.deepEqual(limited.headers, { 'Retry-After': '13' });
  assert.equal(limited.message, 'Too many requests. Try again in 13 seconds.');
  assert.equal(tooManyRequests(0).message, 'Too many requests. Try again in 1 second.');
  const busy = serviceBusy(3);
  assert.deepEqual([busy.status, busy.code, busy.headers['Retry-After']], [503, 'SERVICE_BUSY', '3']);
  assert.match(limited.code, /^[A-Z_]{3,64}$/);
});

test('request source uses the socket peer unless the configuration trusts one proxy hop', () => {
  const request = { socket: { remoteAddress: '::ffff:127.0.0.1' }, headers: { 'x-forwarded-for': '198.51.100.1, 203.0.113.9' } };
  assert.equal(requestSource(request, {}), '127.0.0.1');
  assert.equal(requestSource(request, { trustProxy: 'yes' }), '127.0.0.1', 'only boolean true trusts the proxy');
  assert.equal(requestSource(request, { trustProxy: true }), '203.0.113.9', 'the right-most hop is the one the proxy saw');
  assert.equal(requestSource({ ...request, headers: { 'x-forwarded-for': 'not an address' } }, { trustProxy: true }), '127.0.0.1');
  assert.equal(requestSource({ headers: {} }, {}), 'unknown');
  assert.equal(requestSource({ socket: { remoteAddress: '[2001:db8::1]' } }, undefined), '2001:db8::1');
});

test('target keys are hashed so rate-limit state never holds raw identifiers', () => {
  const key = targetKey('support');
  assert.equal(key.length, 32);
  assert.equal(key.includes('support'), false);
  assert.equal(targetKey('support'), key);
  assert.notEqual(targetKey('Support'), key);
});

test('identity throttle charges every budget only when all have room, and reports the longest wait', () => {
  const throttle = createIdentityThrottle({
    perSource: { windowMs: 60_000, max: 2 },
    perTarget: { windowMs: 120_000, max: 1 },
  });
  throttle.check([['perSource', 's1'], ['perTarget', 't1']], 0);
  assert.throws(() => throttle.check([['perSource', 's1'], ['perTarget', 't1']], 0),
    error => error.code === 'RATE_LIMITED' && error.retryAfterSeconds === 120);
  // The refused call charged nothing: source s1 still has one unit left.
  throttle.check([['perSource', 's1']], 1_000);
  assert.throws(() => throttle.check([['perSource', 's1']], 1_000), { code: 'RATE_LIMITED' });
  throttle.check([['perSource', 's2'], ['perTarget', 't2']], 1_000);
  assert.throws(() => throttle.check([['unknown', 'x']], 0), TypeError);
  throttle.reset();
  throttle.check([['perSource', 's1']], 1_000);
});

test('a request refused by one budget never spends or creates another budget', () => {
  const throttle = createIdentityThrottle(identityLimits);
  const source = '198.51.100.40';
  for (let index = 0; index < identityLimits.stepUpPerSource.max; index++) {
    throttle.check([['stepUpPerSource', source], ['stepUpPerSession', 'session-' + index]], 0);
  }
  // The source budget is spent. A victim session's step-up budget must stay untouched.
  for (let index = 0; index < 50; index++) {
    assert.throws(() => throttle.check([['stepUpPerSource', source], ['stepUpPerSession', 'victim']], 1), { code: 'RATE_LIMITED' });
  }
  for (let index = 0; index < identityLimits.stepUpPerSession.max; index++) {
    throttle.check([['stepUpPerSource', '198.51.100.41'], ['stepUpPerSession', 'victim']], 2);
  }
  assert.throws(() => throttle.check([['stepUpPerSource', '198.51.100.42'], ['stepUpPerSession', 'victim']], 3), { code: 'RATE_LIMITED' });
});

test('peek reports what take would decide without recording or creating state', () => {
  const limiter = createRateLimiter({ windowMs: 10_000, max: 2, maxKeys: 4 });
  assert.deepEqual(limiter.peek('fresh', 0), { allowed: true, remaining: 1, retryAfterSeconds: 0 });
  assert.equal(limiter.size(), 0, 'peeking at an unseen key creates no state');
  limiter.take('k', 0);
  assert.deepEqual(limiter.peek('k', 1), { allowed: true, remaining: 0, retryAfterSeconds: 0 });
  assert.deepEqual(limiter.peek('k', 1), { allowed: true, remaining: 0, retryAfterSeconds: 0 }, 'peek is repeatable');
  limiter.take('k', 2_000);
  assert.deepEqual(limiter.peek('k', 4_000), { allowed: false, remaining: 0, retryAfterSeconds: 6 });
  assert.equal(limiter.peek('k', 10_000).allowed, true, 'the oldest hit left the window');
  assert.throws(() => limiter.peek('', 0), TypeError);
  assert.throws(() => limiter.peek('k', Number.NaN), TypeError);
  // Peeking does not refresh a key, so it is still the first evicted when the map is full.
  for (const key of ['a', 'b', 'c']) limiter.take(key, 3_000);
  limiter.peek('k', 3_001);
  limiter.take('d', 3_002);
  assert.deepEqual(limiter.peek('k', 3_003), { allowed: true, remaining: 1, retryAfterSeconds: 0 }, 'k was evicted');
});

test('peek and take agree on every step, including a clock that moves backwards', () => {
  const observed = createRateLimiter({ windowMs: 5_000, max: 3 });
  const reference = createRateLimiter({ windowMs: 5_000, max: 3 });
  let seed = 7;
  const next = () => (seed = (seed * 48_271) % 2_147_483_647);
  let at = 100_000;
  for (let step = 0; step < 2_000; step++) {
    at += (next() % 2_500) - 400;
    const key = 'k' + (next() % 3);
    const predicted = observed.peek(key, at);
    const actual = reference.take(key, at);
    assert.deepEqual(predicted, actual, 'step ' + step);
    observed.take(key, at);
  }
});

test('POST /v1/session has its own per-source budget sized like the challenge budget', () => {
  assert.deepEqual(identityLimits.sessionPerSource, { windowMs: 60_000, max: 60 });
  const throttle = createIdentityThrottle();
  for (let index = 0; index < 60; index++) throttle.check([['sessionPerSource', 'a']], 0);
  assert.throws(() => throttle.check([['sessionPerSource', 'a']], 0), { code: 'RATE_LIMITED' });
  throttle.check([['sessionPerSource', 'b']], 0);
});

test('default identity budgets: the 11th sign-up per source per minute is refused', () => {
  const throttle = createIdentityThrottle();
  for (let index = 0; index < identityLimits.signUpPerSource.max; index++) throttle.check([['signUpPerSource', 'a']], 0);
  assert.equal(identityLimits.signUpPerSource.max, 10);
  assert.throws(() => throttle.check([['signUpPerSource', 'a']], 59_999), { code: 'RATE_LIMITED' });
  throttle.check([['signUpPerSource', 'b']], 59_999);
  throttle.check([['signUpPerSource', 'a']], 60_000);
});

test('one source holds fewer open sign-in challenges for an alias than the per-alias cap of ten', () => {
  const { windowMs, max } = identityLimits.challengePerSourceAlias;
  assert.ok(windowMs >= 120_000, 'the window covers the two-minute challenge lifetime');
  assert.ok(max < 10);
});

test('each API configuration gets its own throttle', () => {
  const first = {}, second = {};
  assert.equal(identityThrottle(first), identityThrottle(first));
  assert.notEqual(identityThrottle(first), identityThrottle(second));
  assert.equal(identityThrottle(undefined), identityThrottle(null));
});
