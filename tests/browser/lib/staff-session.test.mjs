import test from 'node:test';
import assert from 'node:assert/strict';
import { ROUTE_ANNOUNCER_ID, feedbackAlert } from './staff-session.mjs';

// A recording stand-in for a Playwright page or locator.
function scope() {
  const calls = [];
  const locator = label => ({ label, and: other => ({ label: `${label} AND ${other.label}` }) });
  return {
    calls,
    getByRole: (role, options) => { calls.push(['getByRole', role, options]); return locator(`role=${role}`); },
    locator: selector => { calls.push(['locator', selector]); return locator(selector); },
  };
}

test('feedback alerts exclude the Next.js route announcer and stay strict', () => {
  const page = scope();
  const alert = feedbackAlert(page);
  assert.equal(ROUTE_ANNOUNCER_ID, '__next-route-announcer__');
  assert.equal(alert.label, 'role=alert AND :not(#__next-route-announcer__)');
  // No .first()/.nth(): a second product alert at the same time must still fail strict mode.
  assert.deepEqual(page.calls.map(call => call[0]), ['getByRole', 'locator']);
});
