import assert from 'node:assert/strict';
import { afterEach, test } from 'node:test';
import { hashQueue, lockedOut, travelerRoute } from '../../../services/api/src/security/travelers.mjs';
import { retryAfterHeaders } from '../../../services/api/src/http/respond.mjs';
import { fakeDatabase, lookupKey, production, sourceRequest, synthetic, withEnv } from './fake-database.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const email = 'river.person@example.invalid';
const password = 'amber meadow transit lantern';

// Records every password derivation, with the number of transactions open when it
// starts and ends, and can hold the first derivation until a test releases it.
const originalRun = hashQueue.run;
let derivations = [];
function observeHashing(database, { holdFirst = false } = {}) {
  derivations = [];
  let release;
  let reached;
  const gate = new Promise(resolve => { release = resolve; });
  const firstStarted = new Promise(resolve => { reached = resolve; });
  hashQueue.run = task => originalRun(async () => {
    const entry = { openAtStart: database.state.open };
    derivations.push(entry);
    if (holdFirst && derivations.length === 1) {
      reached();
      await gate;
    }
    const result = await task();
    entry.openAtEnd = database.state.open;
    return result;
  });
  return { release, firstStarted };
}
afterEach(() => { hashQueue.run = originalRun; });

function signIn(database, body, { config = passwordConfig(), address = '127.0.0.1' } = {}) {
  return travelerRoute({ path: '/v1/session/password', method: 'POST', body, database, config, request: sourceRequest(address), now });
}
function passwordConfig(passwordAuth = true) {
  return { lookupKey, identity: { passwordAuth } };
}
const outcome = promise => promise.then(result => ({ status: result.status, body: result.body }),
  error => ({ status: error.status, code: error.code }));

test('a correct password opens a session and no transaction is open while the password is derived', async () => {
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_RIVER2', email, password, failedAttempts: 3 });
  observeHashing(database);
  const result = await signIn(database, { email: 'River.Person@Example.invalid', password });
  assert.equal(result.status, 200);
  assert.deepEqual([result.body.alias, result.body.audience, result.body.role], ['traveler_RIVER2', 'traveler', 'traveler']);
  assert.match(result.body.token, /^[a-f0-9]{64}$/);
  assert.equal(derivations.length, 1);
  assert.deepEqual(derivations[0], { openAtStart: 0, openAtEnd: 0 });
  assert.deepEqual(database.state.sessions, [{ alias: 'traveler_RIVER2', audience: 'traveler', method: 'traveler_password' }]);
  assert.equal(database.credentialFor(email).failed_attempts, 0, 'a success clears earlier failures');
  assert.deepEqual(database.state.audit.at(-1), { actor: 'traveler_RIVER2', action: 'session_open', reason: 'password_verified', outcome: 'allow' });
});

test('an unknown email still pays for one derivation, outside any transaction', async () => {
  const database = fakeDatabase();
  observeHashing(database);
  const result = await outcome(signIn(database, { email: 'nobody@example.invalid', password }));
  assert.deepEqual(result, { status: 401, code: 'SESSION_UNAVAILABLE' });
  assert.ok(derivations.length >= 1, 'the decoy verifier is derived');
  assert.ok(derivations.every(entry => entry.openAtStart === 0 && entry.openAtEnd === 0));
  assert.deepEqual(database.state.audit, [{ actor: null, action: 'session_open', reason: 'identity_rejected', outcome: 'deny' }]);
  assert.equal(database.state.sessions.length, 0);
});

test('ten failures lock the account, failures are counted on the locked row and a locked account is not hashed', async () => {
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_LOCK22', email, password });
  observeHashing(database);
  for (let attempt = 1; attempt <= 9; attempt++) {
    assert.deepEqual(await outcome(signIn(database, { email, password: password + ' wrong' })), { status: 401, code: 'SESSION_UNAVAILABLE' });
    assert.equal(database.credentialFor(email).failed_attempts, attempt);
  }
  assert.deepEqual(await outcome(signIn(database, { email, password: password + ' wrong' })), { status: 401, code: 'SESSION_UNAVAILABLE' });
  const locked = database.credentialFor(email);
  assert.equal(locked.failed_attempts, 0);
  assert.equal(+locked.locked_until, +now + 15 * 60_000);
  assert.equal(database.state.audit.at(-1).reason, 'ACCOUNT_LOCKED');
  assert.ok(derivations.every(entry => entry.openAtStart === 0 && entry.openAtEnd === 0));
  const before = derivations.length;
  assert.deepEqual(await outcome(signIn(database, { email, password })), { status: 429, code: 'TOO_MANY_ATTEMPTS' });
  assert.equal(derivations.length, before, 'a locked account is refused before any derivation');
  // The refusal carries the whole seconds left on the lock as its Retry-After hint.
  const refusal = await signIn(database, { email, password }).catch(error => error);
  assert.deepEqual(refusal.headers, { 'Retry-After': '900' });
  assert.deepEqual(retryAfterHeaders(refusal, 429), { 'Retry-After': '900' });
  assert.equal(database.state.sessions.length, 0);
});

test('parallel guesses gain nothing: a correct password checked while others lock the account is refused', async () => {
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_RACE22', email, password });
  const { release, firstStarted } = observeHashing(database, { holdFirst: true });
  // The correct guess reads the account while it is unlocked, then waits in the hash queue.
  const correct = outcome(signIn(database, { email, password }));
  await firstStarted;
  const wrong = await Promise.all(Array.from({ length: 10 }, (_, index) =>
    outcome(signIn(database, { email, password: password + ' wrong ' + index }))));
  assert.deepEqual(wrong.map(result => result.status), Array(10).fill(401));
  assert.ok(database.credentialFor(email).locked_until > now, 'ten parallel failures lock the account');
  assert.equal(database.state.audit.filter(entry => entry.reason === 'ACCOUNT_LOCKED').length, 1, 'no failure was lost or double counted');
  release();
  assert.deepEqual(await correct, { status: 429, code: 'TOO_MANY_ATTEMPTS' });
  assert.equal(database.state.sessions.length, 0, 'the lock set during the check wins over the correct password');
});

test('lockout Retry-After is the remaining lock, bounded to 1-900 seconds', () => {
  const at = new Date('2026-12-07T12:00:00Z');
  const seconds = until => lockedOut(until, at).headers['Retry-After'];
  assert.equal(seconds(new Date(+at + 15 * 60_000)), '900');
  assert.equal(seconds(new Date(+at + 61_500)), '62');
  assert.equal(seconds(new Date(+at + 10)), '1');
  assert.equal(seconds(new Date(+at - 5_000)), '1', 'a lock that just ended still asks for a short wait');
  assert.equal(seconds(new Date(+at + 3_600_000)), '900', 'never longer than the lock policy');
  assert.equal(seconds('not a date'), '900');
  const error = lockedOut(new Date(+at + 1_000), at);
  assert.deepEqual([error.status, error.code, error.retryAfterSeconds], [429, 'TOO_MANY_ATTEMPTS', 1]);
});

test('a verifier that changes while the password is checked is refused without counting a failure', async () => {
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_SWAP22', email, password });
  const { release, firstStarted } = observeHashing(database, { holdFirst: true });
  const attempt = outcome(signIn(database, { email, password }));
  await firstStarted;
  database.credentialFor(email).password_verifier = 'scrypt$14$8$1$AAAA$AAAA';
  release();
  assert.deepEqual(await attempt, { status: 401, code: 'SESSION_UNAVAILABLE' });
  assert.equal(database.credentialFor(email).failed_attempts, 0);
  assert.equal(database.state.sessions.length, 0);
  assert.equal(database.state.audit.at(-1).reason, 'identity_rejected');
});

test('password auth explicitly on works in production and stays rate limited per source', async () => {
  await withEnv(production, async () => {
    const database = fakeDatabase();
    database.addTraveler({ alias: 'traveler_PROD22', email, password });
    const config = passwordConfig(true);
    assert.equal((await signIn(database, { email, password }, { config })).status, 200);
    for (let attempt = 2; attempt <= 30; attempt++) {
      assert.equal((await outcome(signIn(database, { email: 'not-an-email', password }, { config }))).code, 'INVALID_DETAILS');
    }
    assert.deepEqual(await outcome(signIn(database, { email, password }, { config })), { status: 429, code: 'RATE_LIMITED' });
    assert.equal((await signIn(database, { email, password }, { config, address: '198.51.100.3' })).status, 200);
    const signUp = await outcome(travelerRoute({ path: '/v1/travelers', method: 'POST', body: { email: 'x' }, database, config,
      request: sourceRequest('198.51.100.4'), now }));
    assert.deepEqual(signUp, { status: 400, code: 'INVALID_DETAILS' }, 'sign-up reaches input validation in production');
  });
});

test('password auth explicitly off is refused everywhere, before any budget or database work', async () => {
  for (const env of [synthetic, production]) {
    await withEnv(env, async () => {
      const database = fakeDatabase();
      for (const path of ['/v1/travelers', '/v1/session/password']) {
        const refused = await outcome(travelerRoute({ path, method: 'POST', body: { email, password }, database,
          config: passwordConfig(false), request: sourceRequest(), now }));
        assert.deepEqual(refused, { status: 403, code: 'PASSWORD_AUTH_DISABLED' });
      }
      assert.equal(database.state.statements.length, 0);
    });
  }
});

test('without the setting, password auth keeps the synthetic-only rule', async () => {
  const database = fakeDatabase();
  database.addTraveler({ alias: 'traveler_LOCAL2', email, password });
  for (const config of [{ lookupKey }, { lookupKey, identity: {} }, { lookupKey, identity: { passwordAuth: 'true' } }]) {
    await withEnv(production, async () => {
      assert.deepEqual(await outcome(signIn(database, { email, password }, { config })), { status: 503, code: 'MOCK_DISABLED' });
    });
    await withEnv({ ...synthetic, DJL_ENVIRONMENT: 'production' }, async () => {
      assert.deepEqual(await outcome(signIn(database, { email, password }, { config })), { status: 503, code: 'MOCK_DISABLED' });
    });
    await withEnv(synthetic, async () => {
      assert.equal((await signIn(database, { email, password }, { config })).status, 200);
    });
  }
});
