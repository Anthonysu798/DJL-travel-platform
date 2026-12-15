import test from 'node:test';
import assert from 'node:assert/strict';
import { compareSnapshots, describeChanges, protectedQueries, snapshotProtected } from './tripwire.mjs';

test('every protected query excludes qa rows', () => {
  for (const [kind, sql] of Object.entries(protectedQueries)) {
    if (kind === 'fixture_booking') continue;
    assert.match(sql, /!~ '\^qa_\[0-9a-f\]\{6\}/, kind);
  }
});

test('changed and missing rows are reported, new rows are ignored', () => {
  const before = new Map([['person:support', 'a'], ['passkey:support', 'b'], ['case:1', 'c']]);
  const after = new Map([['person:support', 'a'], ['passkey:support', 'B'], ['person:traveler_NEW', 'x']]);
  assert.deepEqual(compareSnapshots(before, after), [
    { key: 'passkey:support', change: 'modified' },
    { key: 'case:1', change: 'missing' },
  ]);
  assert.deepEqual(compareSnapshots(before, new Map(before)), []);
});

test('descriptions never carry full opaque ids', () => {
  const lines = describeChanges([{ key: 'case:0f8c1d2e-1111-2222-3333-444455556666', change: 'modified' }, { key: 'person:support', change: 'missing' }]);
  assert.deepEqual(lines, ['case:0f8c… modified', 'person:support missing']);
});

test('snapshots fingerprint values and tolerate a database without seeded fixtures', async () => {
  const db = { async query(sql) {
    if (sql.includes('local_demo_fixtures')) throw Object.assign(new Error('missing'), { code: '42P01' });
    if (sql.includes('FROM sec_people')) return { rows: [{ key: 'support', value: [1, true] }] };
    return { rows: [] };
  } };
  const snapshot = await snapshotProtected(db);
  assert.deepEqual([...snapshot.keys()], ['person:support']);
  assert.match(snapshot.get('person:support'), /^[0-9a-f]{64}$/);
  const failing = { async query() { throw Object.assign(new Error('down'), { code: '08006' }); } };
  await assert.rejects(snapshotProtected(failing), /down/);
});
