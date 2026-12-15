import test from 'node:test';
import assert from 'node:assert/strict';
import { missingMessages } from './inline-validation.mjs';

test('expected messages match rendered alerts despite icons, spacing and curly quotes', () => {
  const found = ['\n Enter the alias of the person you’re inviting.', 'Give a reason   for the refund.'];
  assert.deepEqual(missingMessages(found, ["Enter the alias of the person you're inviting.", 'Give a reason for the refund.']), []);
  assert.deepEqual(missingMessages(found, ['Enter the refund amount.']), ['Enter the refund amount.']);
  assert.deepEqual(missingMessages([], ['Anything']), ['Anything']);
});
