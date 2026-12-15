import assert from 'node:assert/strict';
import { test } from 'node:test';
import { staffRoute } from '../../../services/api/src/security/staff.mjs';

// PM decision 33 (V11-SPINE.2): the staff workspace's own request checks, allowed and denied.
// - Query (security/staff.mjs staffRoute): cursor and q at most 100 characters, limit an integer from 1 to 100
//   (default 40), and no cursor on a single record; anything else is 400 INVALID_QUERY before any record is read.
// - Command body (validateCommand): only action, reason, version, target, role, decision, amountMinor and currency;
//   every field but version and amountMinor is a string of at most 500 characters; anything else is 400
//   INVALID_COMMAND before the record is locked.
// Each denial is audited as a deny with the error code. In-memory database; no PostgreSQL.

const now = new Date('2026-12-07T12:00:00Z');
const caseId = '4b8e2c0a-1111-4222-8333-944445555666';
const support = { alias: 'staff_support', person_id: 'p-support', audience: 'staff', role: 'support', org: 'north', team: 'coast', version: 1, step_at: null };

function staffDatabase(person = support) {
  const state = { statements: [], audit: [], records: [] };
  const query = async (sql, params = []) => {
    const text = sql.replace(/\s+/g, ' ').trim();
    state.statements.push(text);
    if (['BEGIN', 'COMMIT', 'ROLLBACK', 'SAVEPOINT staff_execution', 'ROLLBACK TO SAVEPOINT staff_execution'].includes(text)) return { rows: [], rowCount: 0 };
    if (text.startsWith('UPDATE sec_sessions s SET last_seen=$2 FROM sec_people p')) return { rows: [{ ...person }], rowCount: 1 };
    if (text.startsWith('SELECT 1 FROM sec_people WHERE alias=$1 AND version=$2 AND active FOR SHARE')) return { rows: [{}], rowCount: 1 };
    if (text.startsWith('DELETE FROM sec_lookup_attempts')) return { rows: [], rowCount: 0 };
    if (text.startsWith('INSERT INTO sec_lookup_attempts')) return { rows: [{ attempts: 1 }], rowCount: 1 };
    if (text.startsWith('SELECT c.*,b.status')) {
      // records() for cases: [org, team, role, alias, id, after, limit]
      state.records.push({ id: params[4], after: params[5], limit: params[6], locked: text.endsWith('FOR UPDATE OF c,b') });
      return { rows: [], rowCount: 0 };
    }
    if (text.startsWith('INSERT INTO sec_audit')) {
      state.audit.push({ action: params[2], reason: params[4], outcome: params[5] });
      return { rows: [], rowCount: 1 };
    }
    throw new Error('Unexpected statement in the staff double: ' + text.slice(0, 80));
  };
  return { state, query, connect: async () => ({ query, release() {} }) };
}

const request = { headers: { authorization: 'Bearer ' + 'a'.repeat(64) } };
const outcome = promise => promise.then(result => ({ status: result.status, body: result.body }), error => ({ status: error.status, code: error.code }));
const list = (database, query) => outcome(staffRoute({ request, method: 'GET', path: '/v1/staff/cases', query, body: {}, database, services: {}, now }));
const detail = (database, query) => outcome(staffRoute({ request, method: 'GET', path: '/v1/staff/cases/' + caseId, query, body: {}, database, services: {}, now }));
const command = (database, body) => outcome(staffRoute({ request, method: 'POST', path: '/v1/staff/cases/' + caseId, query: {}, body, database, services: {}, now }));

test('staff list queries within the bounds are read with the requested page, cursor and lookup', async () => {
  const cases = [
    [{}, { id: '', after: '', limit: 41 }],
    [{ limit: '1' }, { id: '', after: '', limit: 2 }],
    [{ limit: '100', cursor: 'c'.repeat(100) }, { id: '', after: 'c'.repeat(100), limit: 101 }],
    [{ q: 'q'.repeat(100) }, { id: 'q'.repeat(100), after: '', limit: 41 }],
    // An empty limit reads as the default page.
    [{ limit: '' }, { id: '', after: '', limit: 41 }],
  ];
  for (const [query, read] of cases) {
    const database = staffDatabase();
    assert.deepEqual(await list(database, query), { status: 200, body: { items: [], nextCursor: null } }, JSON.stringify(query));
    assert.deepEqual(database.state.records, [{ ...read, locked: false }], JSON.stringify(query));
    assert.deepEqual(database.state.audit, [{ action: 'list_lookup', reason: 'scoped_query', outcome: 'allow' }]);
  }
  // URLSearchParams input (as some callers pass it) is read the same way.
  const database = staffDatabase();
  assert.equal((await list(database, new URLSearchParams({ limit: '5' }))).status, 200);
  assert.equal(database.state.records[0].limit, 6);
});

test('staff queries outside the bounds are 400 INVALID_QUERY before any record is read, and audited', async () => {
  const refused = [
    ['limit 0', { limit: '0' }], ['limit 101', { limit: '101' }], ['negative limit', { limit: '-1' }], ['fractional limit', { limit: '1.5' }],
    ['non-numeric limit', { limit: 'ten' }], ['cursor of 101 characters', { cursor: 'c'.repeat(101) }], ['q of 101 characters', { q: 'q'.repeat(101) }],
  ];
  for (const [label, query] of refused) {
    const database = staffDatabase();
    assert.deepEqual(await list(database, query), { status: 400, code: 'INVALID_QUERY' }, label);
    assert.deepEqual(database.state.records, [], label + ': no record was read');
    assert.deepEqual(database.state.audit, [{ action: 'list_lookup', reason: 'INVALID_QUERY', outcome: 'deny' }], label);
    assert.ok(database.state.statements.includes('ROLLBACK TO SAVEPOINT staff_execution'), label + ': rolled back to the savepoint');
  }
  // A single record takes no cursor; without one it is read (and unavailable here).
  const withCursor = staffDatabase();
  assert.deepEqual(await detail(withCursor, { cursor: 'x' }), { status: 400, code: 'INVALID_QUERY' });
  assert.deepEqual(withCursor.state.records, []);
  const plain = staffDatabase();
  assert.deepEqual(await detail(plain, {}), { status: 404, code: 'UNAVAILABLE' });
  assert.deepEqual(plain.state.records, [{ id: caseId, after: '', limit: 1, locked: false }]);
});

test('a staff command with only whitelisted fields passes the check and reaches the locked record', async () => {
  const full = { action: 'add_note', reason: 'r'.repeat(500), version: 3, target: 'staff_other', role: 'support', decision: 'approve',
    amountMinor: 1200, currency: 'USD' };
  for (const body of [{ action: 'add_note', version: 1 }, full, { action: 'add_note', version: 'not-checked-here', amountMinor: null }, {}]) {
    const database = staffDatabase();
    // The record lookup runs (locked), so the whitelist let the command through; this double has no such case.
    assert.deepEqual(await command(database, body), { status: 404, code: 'UNAVAILABLE' }, JSON.stringify(body).slice(0, 80));
    assert.deepEqual(database.state.records, [{ id: caseId, after: '', limit: 1, locked: true }]);
  }
});

test('a staff command with an unknown field, a non-string text field or a text over 500 characters is 400 INVALID_COMMAND', async () => {
  const refused = [
    ['unknown field', { action: 'add_note', version: 1, note: 'x' }],
    ['prototype-looking field', JSON.parse('{"action":"add_note","version":1,"__proto__":{"admin":true}}')],
    ['number in a text field', { action: 'add_note', version: 1, reason: 5 }],
    ['object in a text field', { action: 'add_note', version: 1, target: { alias: 'x' } }],
    ['array action', { action: ['add_note'], version: 1 }],
    ['reason of 501 characters', { action: 'add_note', version: 1, reason: 'r'.repeat(501) }],
    ['currency of 501 characters', { action: 'request_refund', version: 1, currency: 'U'.repeat(501) }],
  ];
  for (const [label, body] of refused) {
    const database = staffDatabase();
    assert.deepEqual(await command(database, body), { status: 400, code: 'INVALID_COMMAND' }, label);
    assert.deepEqual(database.state.records, [], label + ': the record was not read or locked');
    assert.equal(database.state.audit.length, 1, label);
    assert.deepEqual([database.state.audit[0].reason, database.state.audit[0].outcome], ['INVALID_COMMAND', 'deny'], label);
  }
});
