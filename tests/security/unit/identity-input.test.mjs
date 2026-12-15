import assert from 'node:assert/strict';
import { test } from 'node:test';
import { checkNewPassword, readInput } from '../../../services/api/src/security/travelers.mjs';

const invalid = { code: 'INVALID_DETAILS', status: 400 };

test('sign-up and sign-in input accepts only an email and a password', () => {
  assert.deepEqual(readInput({ email: '  Person+Tag@Example.INVALID ', password: 'quiet harbour lantern' }),
    { email: 'person+tag@example.invalid', password: 'quiet harbour lantern', length: 21 });
  for (const body of [null, [], 'text', { email: 'a@b.co', password: 'x', role: 'admin' }, { email: 'a@b.co' }, { email: 1, password: 'x' }]) {
    assert.throws(() => readInput(body), invalid, JSON.stringify(body));
  }
});

test('email must be a single plausible address within RFC length limits', () => {
  for (const email of ['not-an-email', 'two words@example.invalid', 'a@b', 'tab\t@example.invalid', 'x'.repeat(250) + '@e.co']) {
    assert.throws(() => readInput({ email, password: 'quiet harbour lantern' }), invalid, email);
  }
});

test('oversized raw values are refused before any normalization or hashing', () => {
  assert.throws(() => readInput({ email: 'a'.repeat(321) + '@example.invalid', password: 'x' }), invalid);
  assert.throws(() => readInput({ email: 'a@example.invalid', password: 'x'.repeat(513) }),
    { ...invalid, message: 'Use 128 characters or fewer for your password.' });
  assert.equal(readInput({ email: 'a@example.invalid', password: 'x'.repeat(512) }).length, 512);
});

test('new passwords: 15 to 128 characters, not common, not built from the email', () => {
  const ok = readInput({ email: 'river.person@example.invalid', password: 'amber meadow transit' });
  assert.doesNotThrow(() => checkNewPassword(ok));
  for (const password of ['short phrase', 'a'.repeat(129), 'aaaaaaaaaaaaaaaaaaaa', 'password password', 'my river.person phrase']) {
    assert.throws(() => checkNewPassword(readInput({ email: 'river.person@example.invalid', password })), invalid, password);
  }
  // Length counts code points after NFKC normalization, so combining forms are not double counted.
  const composed = readInput({ email: 'a@example.invalid', password: 'café harbour lantern' });
  assert.equal(composed.length, 'café harbour lantern'.length);
});
