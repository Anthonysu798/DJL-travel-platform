// In-memory stand-in for the PostgreSQL pool used by the identity routes, for unit
// tests that need no database. It answers only the statements the identity code
// issues and throws on anything else, so an unexpected query fails the test.
//
// Transactions are serialized (connect() waits for the previous client to be
// released), which is at least as strict as the row locks the real code takes.
// `state.open` counts transactions in progress, so a test can check what runs
// while one is open.

import { createHmac, randomBytes, scryptSync } from 'node:crypto';

export const lookupKey = Buffer.alloc(32, 9);

export function lookupFor(email) {
  return createHmac('sha256', lookupKey).update('traveler-email:' + email).digest().toString('hex');
}

// A verifier at the lowest accepted cost, so tests stay fast.
export function cheapVerifier(password) {
  const salt = randomBytes(16);
  const key = scryptSync(password, salt, 32, { N: 2 ** 14, r: 8, p: 1 });
  return ['scrypt', 14, 8, 1, salt.toString('base64'), key.toString('base64')].join('$');
}

export function fakeDatabase({ authenticated = () => [] } = {}) {
  const state = {
    open: 0,
    people: new Map(),
    credentials: new Map(),
    sessions: [],
    audit: [],
    accounts: new Map(),
    authCalls: [],
    statements: [],
  };
  let tail = Promise.resolve();

  function addTraveler({ alias, email, password, failedAttempts = 0, lockedUntil = null }) {
    state.people.set(alias, { alias, person_id: alias, audience: 'traveler', role: 'traveler', org: 'north', team: 'coast', active: true, version: 1 });
    state.credentials.set(lookupFor(email), { alias, password_verifier: cheapVerifier(password), failed_attempts: failedAttempts, locked_until: lockedUntil });
  }

  // A seeded fixture traveler: a person with no password credential (the alias-only synthetic sign-in serves these).
  function addFixtureTraveler(alias) {
    state.people.set(alias, { alias, person_id: alias, audience: 'traveler', role: 'traveler', org: 'north', team: 'coast', active: true, version: 1 });
  }

  // An active staff member (for step-up). Returns the person row authenticate() would read.
  function addStaff(alias, role = 'support') {
    const person = { alias, person_id: alias, audience: 'staff', role, org: 'north', team: 'coast', active: true, version: 1, step_at: null };
    state.people.set(alias, person);
    return person;
  }

  function credentialRow(lookup) {
    const credential = state.credentials.get(Buffer.from(lookup).toString('hex'));
    const person = credential && state.people.get(credential.alias);
    if (!credential || !person?.active || person.audience !== 'traveler') return undefined;
    return { credential, person };
  }

  async function handle(sql, params = [], inTransaction) {
    const text = sql.replace(/\s+/g, ' ').trim();
    state.statements.push({ text, inTransaction });
    if (['BEGIN', 'COMMIT', 'ROLLBACK'].includes(text)) return { rows: [], rowCount: 0 };
    if (text.startsWith('SELECT k.alias, k.password_verifier, k.locked_until FROM sec_traveler_credentials')) {
      const found = credentialRow(params[0]);
      const rows = found ? [{ alias: found.credential.alias, password_verifier: found.credential.password_verifier, locked_until: found.credential.locked_until }] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('SELECT p.*, k.factor_nonce, k.factor_step, k.password_verifier, k.failed_attempts, k.locked_until FROM sec_traveler_credentials')) {
      assertLocked(text, inTransaction);
      const found = credentialRow(params[0]);
      const rows = found ? [{ ...found.person, factor_nonce: null, factor_step: null, password_verifier: found.credential.password_verifier,
        failed_attempts: found.credential.failed_attempts, locked_until: found.credential.locked_until }] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('UPDATE sec_traveler_credentials SET failed_attempts=$2,locked_until=$3 WHERE alias=$1')) {
      const credential = [...state.credentials.values()].find(entry => entry.alias === params[0]);
      Object.assign(credential, { failed_attempts: params[1], locked_until: params[2] });
      return { rows: [], rowCount: 1 };
    }
    if (text.startsWith('UPDATE sec_traveler_credentials SET failed_attempts=0,locked_until=NULL WHERE alias=$1')) {
      const credential = [...state.credentials.values()].find(entry => entry.alias === params[0]);
      Object.assign(credential, { failed_attempts: 0, locked_until: null });
      return { rows: [], rowCount: 1 };
    }
    if (text.startsWith('INSERT INTO sec_sessions')) {
      state.sessions.push({ alias: params[1], audience: params[2], method: params[5] });
      return { rows: [], rowCount: 1 };
    }
    if (text.startsWith('INSERT INTO sec_audit')) {
      state.audit.push({ actor: params[0], action: params[2], reason: params[4], outcome: params[5] });
      return { rows: [], rowCount: 1 };
    }
    if (text.startsWith('UPDATE sec_sessions s SET last_seen=$2 FROM sec_people p')) {
      state.authCalls.push({ audience: params[2], method: params[3] });
      const rows = authenticated({ audience: params[2], method: params[3] });
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('DELETE FROM sec_sessions WHERE digest=$1')) return { rows: [], rowCount: 1 };
    if (text.startsWith('DELETE FROM sec_passkey_challenges WHERE id=$1 AND purpose=$2')) {
      // consumeChallenge(): the double stores no passkey challenges, so every proof is refused.
      return { rows: [], rowCount: 0 };
    }
    if (text.startsWith('SELECT 1 FROM sec_people WHERE alias=$1 AND version=$2 AND active FOR UPDATE')) {
      // POST /v1/session/step-up re-reads the staff member's grant under a row lock.
      const person = state.people.get(params[0]);
      const rows = inTransaction && person?.active && person.version === params[1] ? [{}] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('SELECT * FROM sec_people WHERE alias=$1 AND audience=$2')) {
      // POST /v1/session: an active person of that audience. The real query also excludes, for travelers, any alias
      // that has a password credential; the double honours that clause only when the statement carries it.
      const person = state.people.get(params[0]);
      const hasPassword = [...state.credentials.values()].some(entry => entry.alias === params[0]);
      const excludesPassword = /\$2<>'traveler' OR NOT EXISTS \(SELECT 1 FROM sec_traveler_credentials k WHERE k\.alias=sec_people\.alias\)/.test(text);
      const rows = person?.active && person.audience === params[1] && !(params[1] === 'traveler' && hasPassword && excludesPassword) ? [person] : [];
      return { rows, rowCount: rows.length };
    }
    if (text.startsWith('SELECT fields FROM sec_accounts WHERE alias=$1')) {
      const fields = state.accounts.get(params[0]);
      return fields ? { rows: [{ fields }], rowCount: 1 } : { rows: [], rowCount: 0 };
    }
    if (text.startsWith('INSERT INTO sec_accounts')) {
      state.accounts.set(params[0], params[1]);
      return { rows: [], rowCount: 1 };
    }
    if (text.startsWith('DELETE FROM sec_accounts WHERE alias=$1')) {
      state.accounts.delete(params[0]);
      return { rows: [], rowCount: 1 };
    }
    throw new Error('Unexpected statement in the fake database: ' + text.slice(0, 100));
  }

  function assertLocked(text, inTransaction) {
    if (!inTransaction || !text.includes('FOR UPDATE')) throw new Error('The credential re-check must lock the row inside a transaction.');
  }

  return {
    state,
    addTraveler,
    addFixtureTraveler,
    addStaff,
    credentialFor: email => state.credentials.get(lookupFor(email)),
    query: (sql, params) => handle(sql, params, false),
    async connect() {
      let release;
      const turn = new Promise(resolve => { release = resolve; });
      const previous = tail;
      tail = tail.then(() => turn);
      await previous;
      state.open += 1;
      let released = false;
      return {
        query: (sql, params) => handle(sql, params, true),
        release() {
          if (released) return;
          released = true;
          state.open -= 1;
          release();
        },
      };
    },
  };
}

// Temporarily replaces process.env entries (undefined deletes one) while fn runs.
export async function withEnv(overrides, fn) {
  const saved = Object.fromEntries(Object.keys(overrides).map(name => [name, process.env[name]]));
  const apply = values => {
    for (const [name, value] of Object.entries(values)) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
  };
  apply(overrides);
  try {
    return await fn();
  } finally {
    apply(saved);
  }
}

export const synthetic = { NODE_ENV: 'test', DJL_ENVIRONMENT: undefined, DJL_LOCAL_MODE: 'synthetic' };
export const production = { NODE_ENV: 'production', DJL_ENVIRONMENT: 'production', DJL_LOCAL_MODE: undefined };

export function sourceRequest(address = '127.0.0.1', headers = {}) {
  return { headers, socket: { remoteAddress: address } };
}
