import test from 'node:test';
import assert from 'node:assert/strict';
import { chromeCandidates, chromeExecutable } from './browser.mjs';

test('DJL_CHROME wins, otherwise the first installed candidate is used', () => {
  assert.equal(chromeExecutable({ DJL_CHROME: '/opt/chrome' }, () => false), '/opt/chrome');
  assert.equal(chromeExecutable({}, path => path === chromeCandidates[2]), chromeCandidates[2]);
  assert.throws(() => chromeExecutable({}, () => false), /DJL_CHROME/);
});
