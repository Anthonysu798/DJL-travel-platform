import assert from 'node:assert/strict';
import { randomBytes } from 'node:crypto';
import { afterEach, test } from 'node:test';
import {
  defaultVelocityLimit, evaluateRisk, identityRoute, isSafeName, passwordAuthSetting, readAccountUpdate, requirePasswordAuth, riskSettings,
  syntheticEnvironment, useKeyProvider,
} from '../../../services/api/src/security/core.mjs';
import { parseEmail } from '../../../services/api/src/security/email.mjs';
import { fakeDatabase, production, sourceRequest, synthetic, withEnv } from './fake-database.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const traveler = { alias: 'traveler_ACCT22', audience: 'traveler', role: 'traveler', version: 1, step_at: null };
const bearer = () => ({ authorization: 'Bearer ' + randomBytes(32).toString('hex') });
const outcome = promise => promise.then(result => ({ status: result.status, body: result.body }),
  error => ({ status: error.status, code: error.code, message: error.message }));
function route(database, { path, method = 'POST', body, config = {}, address = '127.0.0.1', headers = {} }) {
  return identityRoute({ request: sourceRequest(address, headers), method, path, body, database, config, now });
}

// A key provider that only reverses the data key, enough to exercise field envelopes.
const testKeys = {
  name: 'test-keys',
  activeVersion: () => 'v1',
  wrap: ({ dataKey }) => ({ nonce: '', tag: '', ciphertext: Buffer.from(dataKey).toString('base64') }),
  unwrap: ({ box }) => Buffer.from(box.ciphertext, 'base64'),
  status: () => ({ ok: true }),
};
afterEach(() => useKeyProvider(undefined));

test('the synthetic environment needs synthetic mode and no production marker', () => {
  assert.equal(syntheticEnvironment({ DJL_LOCAL_MODE: 'synthetic' }), true);
  assert.equal(syntheticEnvironment({ DJL_LOCAL_MODE: 'synthetic', NODE_ENV: 'production' }), false);
  assert.equal(syntheticEnvironment({ DJL_LOCAL_MODE: 'synthetic', DJL_ENVIRONMENT: 'production' }), false);
  assert.equal(syntheticEnvironment({}), false);
});

test('only a boolean passwordAuth setting counts, and absent keeps the synthetic-only rule', async () => {
  assert.equal(passwordAuthSetting({ identity: { passwordAuth: true } }), true);
  assert.equal(passwordAuthSetting({ identity: { passwordAuth: false } }), false);
  for (const config of [undefined, null, {}, { identity: null }, { identity: { passwordAuth: 'true' } }, { identity: { passwordAuth: 1 } }]) {
    assert.equal(passwordAuthSetting(config), undefined, JSON.stringify(config));
  }
  await withEnv(production, () => {
    assert.doesNotThrow(() => requirePasswordAuth({ identity: { passwordAuth: true } }));
    assert.throws(() => requirePasswordAuth({ identity: { passwordAuth: false } }), { status: 403, code: 'PASSWORD_AUTH_DISABLED' });
    assert.throws(() => requirePasswordAuth({}), { status: 503, code: 'MOCK_DISABLED' });
  });
  await withEnv(synthetic, () => {
    assert.doesNotThrow(() => requirePasswordAuth({}));
    assert.throws(() => requirePasswordAuth({ identity: { passwordAuth: false } }), { code: 'PASSWORD_AUTH_DISABLED' });
  });
});

test('POST /v1/session is rate limited per source, and malformed attempts spend the budget', async () => {
  await withEnv(synthetic, async () => {
    const database = fakeDatabase();
    const config = {};
    for (let attempt = 1; attempt <= 30; attempt++) {
      assert.equal((await outcome(route(database, { path: '/v1/session', body: { alias: 'support', audience: 'staff', extra: 1 }, config }))).code, 'INVALID_FIXTURE');
      assert.equal((await outcome(route(database, { path: '/v1/session', body: { alias: 'nobody', audience: 'traveler' }, config }))).code, 'SESSION_UNAVAILABLE');
    }
    const limited = await outcome(route(database, { path: '/v1/session', body: { alias: 'nobody', audience: 'traveler' }, config }));
    assert.deepEqual([limited.status, limited.code], [429, 'RATE_LIMITED']);
    assert.match(limited.message, /Try again in [0-9]+ seconds?\./);
    const statements = database.state.statements.length;
    await outcome(route(database, { path: '/v1/session', body: { alias: 'nobody', audience: 'traveler' }, config }));
    assert.equal(database.state.statements.length, statements, 'a refused sign-in does no database work');
    assert.equal((await outcome(route(database, { path: '/v1/session', body: { alias: 'nobody', audience: 'traveler' }, config, address: '198.51.100.5' }))).code,
      'SESSION_UNAVAILABLE', 'another source keeps its own budget');
    assert.equal((await outcome(route(database, { path: '/v1/session', body: null, config, address: '198.51.100.6' }))).code, 'INVALID_FIXTURE');
  });
});

test('POST /v1/session opens a seeded passwordless traveler and refuses an alias that has a password, like an unknown alias', async () => {
  await withEnv(synthetic, async () => {
    const database = fakeDatabase();
    database.addFixtureTraveler('traveler_A');
    database.addTraveler({ alias: 'traveler_6825XL', email: 'self.made@example.invalid', password: 'violet harbor lantern quietly 42' });
    // Allowed: the seeded fixture alias (no password credential) opens a synthetic traveler session.
    const opened = await route(database, { path: '/v1/session', body: { alias: 'traveler_A', audience: 'traveler' } });
    assert.equal(opened.status, 200);
    assert.deepEqual({ ...opened.body, token: undefined }, { alias: 'traveler_A', audience: 'traveler', role: 'traveler', token: undefined });
    assert.match(opened.body.token, /^[a-f0-9]{64}$/);
    assert.deepEqual(database.state.sessions.at(-1), { alias: 'traveler_A', audience: 'traveler', method: 'synthetic_traveler' });
    assert.deepEqual(database.state.audit.at(-1), { actor: 'traveler_A', action: 'session_open', reason: 'synthetic_identity', outcome: 'allow' });
    // Denied: a self-created account with a password cannot be opened with its alias alone.
    const sessions = database.state.sessions.length;
    const refused = await outcome(route(database, { path: '/v1/session', body: { alias: 'traveler_6825XL', audience: 'traveler' } }));
    const unknown = await outcome(route(database, { path: '/v1/session', body: { alias: 'traveler_NOBODY', audience: 'traveler' } }));
    assert.deepEqual(refused, { status: 401, code: 'SESSION_UNAVAILABLE', message: 'Check the account and passkey, then try again.' });
    assert.deepEqual(refused, unknown, 'a password account is refused exactly like an unknown alias');
    assert.equal(database.state.sessions.length, sessions, 'no session was opened');
    const rejected = database.state.audit.slice(-2);
    assert.deepEqual(rejected.map(row => [row.action, row.reason, row.outcome]), [['session_open', 'identity_rejected', 'deny'], ['session_open', 'identity_rejected', 'deny']]);
    assert.equal(rejected[0].actor, null, 'the refused alias is not written as the actor');
    // The lookup itself carries the password exclusion, so a database without the double's emulation would refuse too.
    const lookup = database.state.statements.find(row => row.text.startsWith('SELECT * FROM sec_people WHERE alias=$1 AND audience=$2'));
    assert.match(lookup.text, /AND \(\$2<>'traveler' OR NOT EXISTS \(SELECT 1 FROM sec_traveler_credentials k WHERE k\.alias=sec_people\.alias\)\) FOR UPDATE$/);
    assert.equal(lookup.inTransaction, true);
  });
});

test('in production with password auth on, only password traveler sessions can be read, closed or used for the account', async () => {
  await withEnv(production, async () => {
    const database = fakeDatabase({ authenticated: () => [traveler] });
    const config = { identity: { passwordAuth: true } };
    const current = await route(database, { path: '/v1/session', method: 'GET', config, headers: bearer() });
    assert.deepEqual(current, { status: 200, body: { alias: traveler.alias, audience: 'traveler', role: 'traveler' } });
    assert.equal((await route(database, { path: '/v1/session', method: 'DELETE', config, headers: bearer() })).status, 200);
    assert.deepEqual(await route(database, { path: '/v1/account', method: 'GET', config, headers: bearer() }), { status: 200, body: { saved: false } });
    assert.deepEqual(database.state.authCalls, Array(3).fill({ audience: 'traveler', method: 'traveler_password' }));
    // Session creation through the synthetic or passkey emulator stays local only.
    for (const path of ['/v1/session', '/v1/session/challenge', '/v1/session/enroll', '/v1/session/step-up']) {
      assert.deepEqual(await outcome(route(database, { path, body: { alias: 'support', audience: 'staff' }, config })),
        { status: 503, code: 'MOCK_DISABLED', message: 'The synthetic identity provider requires the isolated local environment.' }, path);
    }
    // Without the setting nothing in the identity routes is served in production.
    for (const config of [{}, { identity: { passwordAuth: false } }]) {
      assert.equal((await outcome(route(database, { path: '/v1/session', method: 'GET', config, headers: bearer() }))).code, 'MOCK_DISABLED');
      assert.equal((await outcome(route(database, { path: '/v1/account', method: 'GET', config, headers: bearer() }))).code, 'MOCK_DISABLED');
    }
  });
});

test('in the synthetic environment session routes keep serving every audience and method', async () => {
  await withEnv(synthetic, async () => {
    const database = fakeDatabase({ authenticated: () => [traveler] });
    assert.equal((await route(database, { path: '/v1/session', method: 'GET', headers: bearer() })).status, 200);
    assert.equal((await route(database, { path: '/v1/account', method: 'GET', headers: bearer() })).status, 200);
    assert.deepEqual(database.state.authCalls, [{ audience: null, method: null }, { audience: 'traveler', method: null }]);
  });
});

test('PUT /v1/account accepts only saved, name and email, and validates the email', () => {
  assert.deepEqual(readAccountUpdate({ saved: true, name: '  Synthetic Guest ', email: ' Guest.Mailbox@Example.invalid ' }),
    { saved: true, name: 'Synthetic Guest', email: 'Guest.Mailbox@Example.invalid' });
  assert.deepEqual(readAccountUpdate({ saved: false }), { saved: false });
  assert.deepEqual(readAccountUpdate({ saved: false, name: 'ignored', email: 'not-an-email' }), { saved: false }, 'details are not read on erase');
  const unsupported = { status: 400, code: 'INVALID_DETAILS', message: 'This request has an unsupported field.' };
  for (const body of [{ saved: true, name: 'A', email: 'a@example.invalid', role: 'admin' }, { saved: false, alias: 'traveler_A' }, { saved: true, __proto__x: 1 }]) {
    assert.throws(() => readAccountUpdate(body), unsupported, JSON.stringify(body));
  }
  for (const body of [undefined, null, [], 'saved', { name: 'A' }, { saved: 'true' }]) {
    assert.throws(() => readAccountUpdate(body), { status: 400, code: 'CONSENT_REQUIRED' }, JSON.stringify(body));
  }
  for (const email of [undefined, 42, '', 'not-an-email', 'two words@example.invalid', 'a@b', 'a@@example.invalid',
    'tab\t@example.invalid', 'line\n@example.invalid', 'a'.repeat(250) + '@e.co', 'a'.repeat(321) + '@example.invalid']) {
    assert.throws(() => readAccountUpdate({ saved: true, name: 'Synthetic Guest', email }),
      { status: 400, code: 'INVALID_DETAILS', message: 'Enter a valid email address.', details: { field: 'email' } }, String(email));
  }
  for (const name of [undefined, 7, '', '   ', 'x'.repeat(255), 'Line\nBreak', 'Null\u0000Byte']) {
    assert.throws(() => readAccountUpdate({ saved: true, name, email: 'a@example.invalid' }),
      { status: 400, code: 'INVALID_DETAILS', details: { field: 'name' } }, String(name));
  }
  // A name failure is reported before the email, and an unsupported field names no input.
  assert.throws(() => readAccountUpdate({ saved: true, name: '', email: 'not-an-email' }), { details: { field: 'name' } });
  assert.throws(() => readAccountUpdate({ saved: true, name: 'A', email: 'a@example.invalid', role: 'admin' }),
    error => error.code === 'INVALID_DETAILS' && error.details === undefined);
});

test('PUT /v1/account sends error.field name or email on INVALID_DETAILS through the HTTP error envelope', async () => {
  const { errorResponse } = await import('../../../services/api/src/http/respond.mjs');
  await withEnv(synthetic, async () => {
    useKeyProvider(testKeys);
    const database = fakeDatabase({ authenticated: () => [traveler] });
    const capture = async body => {
      try {
        await route(database, { path: '/v1/account', method: 'PUT', headers: bearer(), body });
        return null;
      } catch (error) {
        return errorResponse(error, { includeField: true });
      }
    };
    assert.deepEqual(await capture({ saved: true, name: 'Line\nBreak', email: 'a@example.invalid' }),
      { status: 400, body: { error: { code: 'INVALID_DETAILS', message: 'Enter a name of up to 254 characters.', field: 'name' } }, logCode: null });
    assert.deepEqual(await capture({ saved: true, name: 'Synthetic Guest', email: 'guest\u202E@example.invalid' }),
      { status: 400, body: { error: { code: 'INVALID_DETAILS', message: 'Enter a valid email address.', field: 'email' } }, logCode: null });
    assert.deepEqual(await capture({ saved: true, name: 'Synthetic Guest', email: 'a@example.invalid', alias: 'traveler_OTHER2' }),
      { status: 400, body: { error: { code: 'INVALID_DETAILS', message: 'This request has an unsupported field.' } }, logCode: null });
    assert.equal(database.state.accounts.size, 0, 'nothing is stored for a refused body');
  });
});

test('saved names and emails refuse invisible format characters, separators and lone surrogates', () => {
  const unsafe = {
    'right-to-left override': 'Guest \u202Eelbat',
    'left-to-right embedding': '\u202ASynthetic Guest',
    'right-to-left isolate': 'Synthetic \u2067Guest\u2069',
    'zero-width space': 'Synthetic\u200BGuest',
    'zero-width joiner': 'Synthetic\u200DGuest',
    'zero-width non-joiner': 'Synthetic\u200CGuest',
    'byte order mark inside the name': 'Synthetic\uFEFFGuest',
    'soft hyphen': 'Syn\u00ADthetic Guest',
    'word joiner': 'Synthetic\u2060Guest',
    'line separator': 'Synthetic\u2028Guest',
    'paragraph separator': 'Synthetic\u2029Guest',
    'lone high surrogate': 'Synthetic \uD800Guest',
    'lone low surrogate': 'Synthetic \uDC00',
    'delete control': 'Synthetic\u007FGuest',
    'C1 control': 'Synthetic\u0085Guest',
  };
  for (const [label, name] of Object.entries(unsafe)) {
    assert.equal(isSafeName(name), false, label);
    assert.throws(() => readAccountUpdate({ saved: true, name, email: 'a@example.invalid' }),
      { status: 400, code: 'INVALID_DETAILS', message: 'Enter a name of up to 254 characters.' }, label);
    const email = 'guest' + name.replace(/[A-Za-z ]/g, '') + '@example.invalid';
    assert.equal(parseEmail(email), null, 'email: ' + label);
  }
  // Ordinary names in any script, with accents, apostrophes, hyphens and astral characters, are kept.
  for (const name of ['Zoë O\u2019Neill-Ávila', '山田 太郎', 'Ngozi Ọkọnkwọ', 'محمد علي', 'Guest \u{1F600}', 'Ana María']) {
    assert.equal(isSafeName(name), true, name);
    assert.equal(readAccountUpdate({ saved: true, name, email: 'a@example.invalid' }).name, name);
  }
  assert.equal(parseEmail('synthetic.guest@example.invalid'), 'synthetic.guest@example.invalid');
});

test('PUT /v1/account stores and returns the validated values, and stores nothing for a refused body', async () => {
  await withEnv(synthetic, async () => {
    useKeyProvider(testKeys);
    const database = fakeDatabase({ authenticated: () => [traveler] });
    const refused = await outcome(route(database, { path: '/v1/account', method: 'PUT', headers: bearer(),
      body: { saved: true, name: 'Synthetic Guest', email: 'guest@example.invalid', alias: 'traveler_OTHER2' } }));
    assert.deepEqual([refused.status, refused.code], [400, 'INVALID_DETAILS']);
    assert.equal(database.state.accounts.size, 0);
    const saved = await route(database, { path: '/v1/account', method: 'PUT', headers: bearer(),
      body: { saved: true, name: ' Synthetic Guest ', email: ' guest@example.invalid' } });
    assert.deepEqual(saved, { status: 200, body: { saved: true, name: 'Synthetic Guest', email: 'guest@example.invalid' } });
    const stored = database.state.accounts.get(traveler.alias);
    assert.deepEqual(Object.keys(stored).sort(), ['email', 'name']);
    assert.equal(JSON.stringify(stored).includes('guest@example.invalid'), false, 'details are stored encrypted');
    assert.deepEqual((await route(database, { path: '/v1/account', method: 'GET', headers: bearer() })).body,
      { saved: true, name: 'Synthetic Guest', email: 'guest@example.invalid' });
    assert.deepEqual(database.state.audit.at(-2), { actor: traveler.alias, action: 'profile_consent', reason: 'opt_in', outcome: 'allow' });
  });
});

test('parseEmail bounds raw input, normalizes and keeps case', () => {
  assert.equal(parseEmail('  Mixed.Case@Example.invalid '), 'Mixed.Case@Example.invalid');
  assert.equal(parseEmail('ｆｕｌｌ@example.invalid'), 'full@example.invalid', 'NFKC folds full-width forms');
  for (const value of [null, 1, 'a'.repeat(321), 'no-at-sign', 'a@b', 'a b@example.invalid', 'a@example.invalid.']) {
    assert.equal(parseEmail(value), null, String(value));
  }
});

test('risk test knobs are honoured only in the synthetic environment', () => {
  const local = { DJL_LOCAL_MODE: 'synthetic' };
  assert.deepEqual(riskSettings(local), { limit: defaultVelocityLimit, failClosed: false, refused: [] });
  assert.deepEqual(riskSettings({ ...local, DJL_VELOCITY_LIMIT: '1' }), { limit: 1, failClosed: false, refused: [] });
  assert.equal(riskSettings({ ...local, DJL_RISK_UNAVAILABLE: '1' }).failClosed, true);
  assert.equal(riskSettings({ ...local, DJL_VELOCITY_LIMIT: '0' }).failClosed, true);
  for (const env of [{ NODE_ENV: 'production', DJL_LOCAL_MODE: 'synthetic' }, { DJL_ENVIRONMENT: 'production' }, {}]) {
    assert.deepEqual(riskSettings(env), { limit: defaultVelocityLimit, failClosed: false, refused: [] }, 'defaults apply without knobs');
    // A knob outside the synthetic environment is refused and fails closed, whatever its value.
    assert.deepEqual(riskSettings({ ...env, DJL_VELOCITY_LIMIT: '100000' }),
      { limit: defaultVelocityLimit, failClosed: true, refused: ['DJL_VELOCITY_LIMIT'] });
    assert.deepEqual(riskSettings({ ...env, DJL_RISK_UNAVAILABLE: '0', DJL_VELOCITY_LIMIT: '50' }),
      { limit: defaultVelocityLimit, failClosed: true, refused: ['DJL_VELOCITY_LIMIT', 'DJL_RISK_UNAVAILABLE'] });
    assert.equal(riskSettings({ ...env, DJL_VELOCITY_LIMIT: '' }).failClosed, false, 'an empty variable counts as unset');
  }
  assert.equal(riskSettings({ ...local, DJL_VELOCITY_LIMIT: '100' }, { environment: 'production' }).failClosed, true,
    'a production configuration refuses the knobs even if the process looks synthetic');
});

test('evaluateRisk holds every booking when a test knob reaches production, and uses the default limit otherwise', async () => {
  const counted = [];
  const connection = { query: async (sql, params) => { counted.push(params); return { rows: [{ n: 1 }] }; } };
  const input = { connection, ownerId: 'traveler_A', kind: 'hotel', totalMinor: 15800, scenario: null, now };
  await withEnv({ ...production, DJL_VELOCITY_LIMIT: '100000', DJL_RISK_UNAVAILABLE: undefined }, async () => {
    assert.deepEqual(await evaluateRisk(input), { decision: 'hold', reason: 'decision_unavailable' });
    assert.equal(counted.length, 0);
  });
  await withEnv({ ...production, DJL_VELOCITY_LIMIT: undefined, DJL_RISK_UNAVAILABLE: undefined }, async () => {
    assert.deepEqual(await evaluateRisk(input), { decision: 'allow', reason: 'eligible' });
  });
  await withEnv({ ...synthetic, DJL_VELOCITY_LIMIT: '1', DJL_RISK_UNAVAILABLE: undefined }, async () => {
    assert.deepEqual(await evaluateRisk(input), { decision: 'hold', reason: 'high_velocity' });
    assert.deepEqual(await evaluateRisk({ ...input, config: { environment: 'production' } }), { decision: 'hold', reason: 'decision_unavailable' });
  });
});


test('traveler and staff sessions require a matching assigned role', async () => {
  await withEnv(synthetic, async () => {
    for (const [audience, role] of [['traveler','finance'],['staff','traveler'],['staff','unassigned']]) {
      const database = fakeDatabase({authenticated: () => [{...traveler, audience, role}]});
      const denied = await outcome(route(database, {method:'GET', path:'/v1/session', headers:bearer()}));
      assert.equal(denied.status, 401);
      assert.equal(denied.code, 'SESSION_UNAVAILABLE');
    }
  });
});
