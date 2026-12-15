// Unit tests for the wave 2g helpers (lib/terms.mjs): allowed and denied cases.
import test from 'node:test';
import assert from 'node:assert/strict';
import { errorProblem, feeCardProblems, feeCardTerms, nonrefundablePolicyProblems, refusedPassengerNames, refusedPurchaseFields, replayProblem,
  sameBookingProblem, twelveHourProblem } from './terms.mjs';

const openCard = 'Grand Resort & Residences\nBelize City, Belize\nRefundable\nCancel before the deadline for a refund less a USD 25.00 fee.\nUSD 158.00\nView room';
const endedCard = 'Grand Resort & Residences\nBelize City, Belize\nThe cancellation deadline has passed.\nUSD 158.00\nView room';

test('feeCardTerms reads the chip, the generic fee terms and the brief ended lines (no-break spaces too)', () => {
  assert.deepEqual(feeCardTerms(openCard), { chip: true, generic: true, feeEnded: false, freeEnded: false, datedEnded: false });
  assert.deepEqual(feeCardTerms(endedCard), { chip: false, generic: false, feeEnded: true, freeEnded: false, datedEnded: false });
  assert.equal(feeCardTerms('The cancellation deadline has passed.').feeEnded, true);
  assert.equal(feeCardTerms('Nonrefundable rate').chip, false, '"Nonrefundable" is not the Refundable chip');
  assert.equal(feeCardTerms('Bay View King · Dec 9, 2026 to Dec 10, 2026 The cancellation deadline has passed.').datedEnded, false, 'the stay dates are not an ended sentence');
  assert.equal(feeCardTerms('The cancellation deadline has passed at Tue, Dec 8').feeEnded, false, 'the dated detail sentence is not the brief card line');
});

test('feeCardProblems: open before the deadline, ended after it', () => {
  assert.deepEqual(feeCardProblems(openCard, { expect: 'open' }), []);
  assert.deepEqual(feeCardProblems(endedCard, { expect: 'ended' }), []);
  // Denied: the defect this wave fixed (the server-rendered card kept its generic terms after the deadline).
  assert.deepEqual(feeCardProblems(openCard, { expect: 'ended' }), [
    'no "The cancellation deadline has passed."', 'Refundable chip', 'generic "Cancel before the deadline for a refund …" terms']);
  assert.deepEqual(feeCardProblems('Refundable\nThe cancellation deadline has passed.', { expect: 'ended' }), ['Refundable chip']);
  assert.deepEqual(feeCardProblems('Free cancellation has ended.', { expect: 'ended' }), [
    'no "The cancellation deadline has passed."', 'the free-tier "Free cancellation has ended." on a fee tier']);
  assert.deepEqual(feeCardProblems('The cancellation deadline has passed. Cancel before the deadline for a refund less a USD 25.00 fee.', { expect: 'ended' }),
    ['generic "Cancel before the deadline for a refund …" terms']);
  assert.deepEqual(feeCardProblems(endedCard, { expect: 'open' }), ['no Refundable chip', 'no generic "Cancel before the deadline for a refund …" terms', 'an ended line before the deadline']);
  assert.throws(() => feeCardProblems(endedCard), /open or ended/);
  assert.throws(() => feeCardProblems(endedCard, { expect: 'stale' }), /open or ended/);
});

test('feeCardProblems refuses the dated detail sentence on a card (no date, PM decision 19)', () => {
  const dated = 'The cancellation deadline passed at Tue, Dec 8, 2026 · 15:00 (Belize time). Get a fresh quote to see the current terms.';
  assert.equal(feeCardTerms(dated).datedEnded, true);
  assert.deepEqual(feeCardProblems(dated, { expect: 'ended' }), ['no "The cancellation deadline has passed."', 'a dated ended sentence instead of the brief card line']);
  assert.deepEqual(feeCardProblems('The cancellation deadline has passed. Free cancellation ended at Tue, Dec 8.', { expect: 'ended' }),
    ['a dated ended sentence instead of the brief card line']);
  assert.equal(feeCardTerms('The cancellation deadline has passed.').datedEnded, false);
});

test('nonrefundablePolicyProblems: "No refund after booking." and no refund promise', () => {
  assert.deepEqual(nonrefundablePolicyProblems('Cancellation terms No refund after booking.'), []);
  assert.deepEqual(nonrefundablePolicyProblems('Cancellation terms No refund after booking.'), []);
  assert.deepEqual(nonrefundablePolicyProblems(null), ['no section[aria-labelledby=policy-heading]']);
  assert.deepEqual(nonrefundablePolicyProblems('Cancellation terms'), ['no "No refund after booking."']);
  assert.deepEqual(nonrefundablePolicyProblems(''), ['no "No refund after booking."', 'an empty policy']);
  assert.match(nonrefundablePolicyProblems('Cancellation terms No refund after booking. Free cancellation until Tue, Dec 8.')[0], /refund promise/);
  assert.match(nonrefundablePolicyProblems('Cancellation terms Cancel before the deadline for a refund less a USD 25.00 fee.').join(), /No refund after booking.*refund promise/);
});

test('errorProblem checks status, code and field without quoting the body', () => {
  const refused = { status: 400, data: { error: { code: 'INVALID_TRAVELER', message: 'Enter a valid passenger name.', field: 'passengerName' } } };
  assert.equal(errorProblem(refused, 400, 'INVALID_TRAVELER', 'passengerName'), null);
  assert.equal(errorProblem(refused, 400, 'INVALID_TRAVELER'), null);
  assert.equal(errorProblem(refused, 409, 'IDEMPOTENCY_CONFLICT'), 'expected 409 IDEMPOTENCY_CONFLICT, got 400 INVALID_TRAVELER');
  assert.equal(errorProblem(refused, 400, 'INVALID_TRAVELER', 'contactEmail'), 'expected field contactEmail, got passengerName');
  assert.equal(errorProblem({ status: 400, data: { error: { code: 'INVALID_TRAVELER', message: 'x' } } }, 400, 'INVALID_TRAVELER', 'passengerName'),
    'expected field passengerName, got (none)');
  assert.equal(errorProblem({ status: 400, data: { error: { code: 'INVALID_TRAVELER', details: { field: 'passengerName' } } } }, 400, 'INVALID_TRAVELER', 'passengerName'),
    'expected field passengerName, got (none)', 'the field is read from the error envelope, not from details');
  assert.equal(errorProblem({ status: 202, data: { id: 'x' } }, 409, 'IDEMPOTENCY_CONFLICT'), 'expected 409 IDEMPOTENCY_CONFLICT, got 202 (no error code)');
  assert.equal(errorProblem(undefined, 400, 'X'), 'expected 400 X, got undefined (no error code)');
  assert.doesNotMatch(errorProblem(refused, 409, 'IDEMPOTENCY_CONFLICT'), /Enter a valid/);
});

test('replayProblem requires 202 and the same booking id, never printing ids', () => {
  const id = '0f0e0d0c-0000-4000-8000-000000000001';
  assert.equal(replayProblem({ status: 202, data: { id } }, id), null);
  assert.equal(replayProblem({ status: 202, data: { id: id.replace('1', '2') } }, id), 'replay returned a different booking id');
  assert.equal(replayProblem({ status: 409, data: { error: { code: 'IDEMPOTENCY_CONFLICT' } } }, id), 'expected 202, got 409 IDEMPOTENCY_CONFLICT');
  assert.equal(replayProblem({ status: 202, data: { id } }, undefined), 'replay returned a different booking id');
  assert.doesNotMatch(replayProblem({ status: 202, data: { id: 'other' } }, id), new RegExp(id));
});

test('refused passenger names cover the server cleaning rules', () => {
  const values = refusedPassengerNames.map(([, value]) => value);
  assert.ok(values.some(value => typeof value === 'string' && value.includes('\u0000')));
  assert.ok(values.some(value => typeof value === 'string' && value.length > 90));
  assert.ok(values.some(value => typeof value !== 'string'));
  assert.ok(values.some(value => typeof value === 'string' && value.includes(' ')));
  assert.ok(Object.isFrozen(refusedPassengerNames));
});

test('refused purchase fields cover acceptedTotalMinor and paymentToken (PM decision 23, reviewer)', () => {
  const fields = refusedPurchaseFields.map(([, value]) => value);
  assert.ok(fields.some(value => value.acceptedTotalMinor === 0), 'a non-positive total');
  assert.ok(fields.some(value => typeof value.acceptedTotalMinor === 'string'), 'a total that is not a number');
  assert.ok(fields.some(value => typeof value.paymentToken === 'string' && !/^(tok|pm)_/.test(value.paymentToken)), 'a malformed token');
  assert.ok(fields.some(value => 'paymentToken' in value && value.paymentToken === null), 'a missing token (null survives JSON)');
  assert.ok(Object.isFrozen(refusedPurchaseFields));
});

test('sameBookingProblem: concurrent same-key purchases are all 202 with one booking id', () => {
  const id = '0f0e0d0c-0000-4000-8000-000000000001';
  const ok = { status: 202, data: { id } };
  assert.equal(sameBookingProblem([ok, ok, ok]), null);
  // Denied: a second booking, a conflict or a server error between racing retries, or a missing id.
  assert.equal(sameBookingProblem([ok, { status: 202, data: { id: id.replace('1', '2') } }]), 'expected one booking id, got 2');
  assert.equal(sameBookingProblem([ok, { status: 409, data: { error: { code: 'IDEMPOTENCY_CONFLICT' } } }]),
    'expected 202 from every request, got 202, 409 IDEMPOTENCY_CONFLICT');
  assert.equal(sameBookingProblem([ok, { status: 500, data: null }]), 'expected 202 from every request, got 202, 500');
  assert.equal(sameBookingProblem([ok, { status: 202, data: {} }]), 'expected one booking id, got 2');
  assert.equal(sameBookingProblem([ok]), 'expected at least two concurrent results');
  assert.equal(sameBookingProblem(undefined), 'expected at least two concurrent results');
  assert.doesNotMatch(sameBookingProblem([ok, { status: 202, data: { id: 'x' } }]), new RegExp(id));
});

test('twelveHourProblem finds 12-hour times and accepts 24-hour ones', () => {
  assert.equal(twelveHourProblem('Tue, Dec 8, 2026 · 15:00 (Belize time)'), null);
  assert.equal(twelveHourProblem('Tue, Dec 8 · 09:30 · 2 days · Apply · Mapleshade'), null, 'words that merely start with am/pm');
  assert.equal(twelveHourProblem('USD 158.00 · 2 PMs'), null);
  assert.match(twelveHourProblem('Check-in Tue, Dec 8 · 3:00 PM'), /^12-hour time: ".*3:00 PM"$/);
  assert.match(twelveHourProblem('Departs 9 a.m. from YYZ'), /9 a\.m\./);
  assert.match(twelveHourProblem('Departs 11:45am'), /11:45am/);
  assert.match(twelveHourProblem('Pick-up 7:05\u202fPM'), /7:05 PM/, 'a narrow no-break space before PM is still 12-hour');
});
