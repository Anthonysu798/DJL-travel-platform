import test from 'node:test';
import assert from 'node:assert/strict';
import { QA_ALIAS_PATTERN, STAFF_ROLES, assertRun, coveredRoles, isQaAlias, newRunId, qaAlias, qaAliases, qaOrg } from './qa-aliases.mjs';

test('run ids are 6 lowercase hex characters', () => {
  assert.match(newRunId(), /^[0-9a-f]{6}$/);
  assert.equal(newRunId(() => Buffer.from([0xab, 0x01, 0xff])), 'ab01ff');
  for (const bad of ['ABC123', 'abc12', 'abc1234', 'zzzzzz', '', undefined]) assert.throws(() => assertRun(bad), /6 lowercase hex/);
});

test('every generated alias matches the qa pattern, stays within 40 characters and names its run', () => {
  const aliases = qaAliases('0a1b2c');
  for (const alias of Object.values(aliases)) {
    assert.match(alias, QA_ALIAS_PATTERN);
    assert.ok(alias.length <= 40);
    assert.ok(isQaAlias(alias, '0a1b2c'));
    assert.equal(isQaAlias(alias, 'ffffff'), false);
  }
  assert.equal(aliases.admin_a, 'qa_0a1b2c_admin_a');
  assert.equal(qaOrg('0a1b2c'), 'qa_0a1b2c');
});

test('seeded fixture aliases are never qa aliases', () => {
  for (const alias of ['support', 'support_peer', 'admin_A', 'manager', 'traveler_A', 'qa_support', 'qa_ABCDEF_x', 'qa_abcdef_', 'qa_abcdef_Admin']) {
    assert.equal(isQaAlias(alias), false, alias);
  }
  assert.equal(isQaAlias('qa_abcdef_' + 'x'.repeat(40)), false);
  assert.equal(isQaAlias(42), false);
});

test('slots are validated and cover every staff role', () => {
  assert.throws(() => qaAlias('abcdef', 'Support'), /Invalid QA alias slot/);
  assert.throws(() => qaAlias('abcdef', 'x'.repeat(40)), /exceeds/);
  assert.deepEqual(coveredRoles(), [...STAFF_ROLES].sort());
});
