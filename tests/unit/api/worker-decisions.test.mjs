import assert from 'node:assert/strict';
import { test } from 'node:test';
import {
  authorizationBound, releaseAuthorizationKey, classifyAuthorizationFailure, classifySupplierFailure, compensationAmount, compensationPlan, decideAuthorization, decideCancel,
  decideQuoteExpiry, decideRefund, fulfillable, fulfilledTransition, maxAttempts, paymentStateAfterRefund, reconcileTarget,
  refundAfterCancelMs, refundBindingMatches, retryDecision, retryDelays, supplierOrderOutcome,
} from '../../../services/api/src/workers/decisions.mjs';

const now = new Date('2027-01-10T12:00:00Z');
const booking = (overrides = {}) => ({ id: 'b1', kind: 'hotel', status: 'pending', risk_state: 'allow', supplier_state: 'pending', total_minor: 15800, ...overrides });

test('only pending, risk-allowed bookings are fulfilled', () => {
  assert.equal(fulfillable(booking()), true);
  for (const overrides of [{ status: 'held' }, { status: 'confirmed' }, { status: 'declined' }, { risk_state: 'hold' }, { risk_state: 'decline' }]) {
    assert.equal(fulfillable(booking(overrides)), false, JSON.stringify(overrides));
  }
});

test('an expired quote with no supplier order compensates; an existing order is still reconciled', () => {
  assert.deepEqual(decideQuoteExpiry({ existingOrder: undefined, quoteExpired: true }),
    { action: 'compensate', code: 'QUOTE_EXPIRED_BEFORE_ISSUE', safeCode: 'QUOTE_EXPIRED' });
  assert.deepEqual(decideQuoteExpiry({ existingOrder: { status: 'accepted' }, quoteExpired: true }), { action: 'proceed' });
  assert.deepEqual(decideQuoteExpiry({ existingOrder: undefined, quoteExpired: false }), { action: 'proceed' });
});

// Payment intents arrive in the PaymentProvider port shape (camelCase, expiresAt a Date).
test('a voided or lapsed authorization compensates and cancels an accepted supplier order first', () => {
  const lapsed = { status: 'authorized', expiresAt: new Date(now.getTime() - 1) };
  assert.deepEqual(decideAuthorization({ intent: lapsed, existingOrder: { status: 'accepted' }, now }),
    { action: 'compensate', code: 'AUTHORIZATION_EXPIRED', safeCode: 'AUTHORIZATION_EXPIRED', cancelSupplier: true });
  assert.equal(decideAuthorization({ intent: { status: 'voided' }, existingOrder: undefined, now }).cancelSupplier, false);
  assert.equal(decideAuthorization({ intent: { status: 'voided' }, existingOrder: { status: 'cancelled' }, now }).cancelSupplier, false);
  assert.equal(decideAuthorization({ intent: { status: 'authorized', expiresAt: now }, now }).action, 'compensate');
  const bound = { amountMinor: 15800, currency: 'USD' };
  const paid = booking({ currency: 'USD' });
  assert.deepEqual(decideAuthorization({ intent: { status: 'authorized', expiresAt: new Date(now.getTime() + 1), ...bound }, now, booking: paid }),
    { action: 'proceed' });
  assert.deepEqual(decideAuthorization({ intent: { status: 'captured', expiresAt: new Date(0), ...bound }, now, booking: paid }), { action: 'proceed' });
  // expiresAt is optional on the port: an authorization without one is not treated as lapsed.
  assert.deepEqual(decideAuthorization({ intent: { status: 'authorized', ...bound }, now, booking: paid }), { action: 'proceed' });
});

// Moved from the order worker: an authorization the worker did not bind (a lookup of a checkout authorization whose
// outcome was unknown) is never issued or captured. The worker fails the job with the code: retried, then review.
test('an authorization not bound to the booking amount and currency is retried, then reviewed, never captured', () => {
  const paid = booking({ currency: 'USD' });
  const retry = { action: 'retry', code: 'PAYMENT_BINDING_CHANGED', status: 409 };
  for (const intent of [
    { status: 'authorized', amountMinor: 15801, currency: 'USD' }, { status: 'authorized', amountMinor: 15800, currency: 'CAD' },
    { status: 'captured', amountMinor: 1, currency: 'USD' }, { status: 'authorized', amountMinor: '15800', currency: 'USD' },
    { status: 'authorized' },
  ]) {
    assert.deepEqual(decideAuthorization({ intent, existingOrder: { status: 'accepted' }, now, booking: paid }), retry, JSON.stringify(intent));
  }
  // Fails closed without the booking to bind against.
  assert.deepEqual(decideAuthorization({ intent: { status: 'authorized', amountMinor: 15800, currency: 'USD' }, now }), retry);
  assert.equal(authorizationBound({ amountMinor: 15800, currency: 'USD' }, paid), true);
  assert.equal(authorizationBound({ amountMinor: 15800, currency: 'USD' }, undefined), false);
  assert.equal(authorizationBound(undefined, paid), false);
  // A lapsed or step-up authorization is still compensated first (the binding is not consulted for those).
  assert.equal(decideAuthorization({ intent: { status: 'voided', amountMinor: 1, currency: 'USD' }, now, booking: paid }).action, 'compensate');
  assert.equal(decideAuthorization({ intent: { status: 'action_required', amountMinor: 1, currency: 'USD' }, now, booking: paid }).code,
    'PAYMENT_STEP_UP_REQUIRED');
});

test('an authorization that still needs the traveler\'s verification cannot be completed by the worker', () => {
  assert.deepEqual(decideAuthorization({ intent: { status: 'action_required', providerRef: null }, existingOrder: undefined, now }),
    { action: 'compensate', code: 'PAYMENT_STEP_UP_REQUIRED', safeCode: 'PAYMENT_STEP_UP_REQUIRED', cancelSupplier: false });
  assert.equal(decideAuthorization({ intent: { status: 'action_required' }, existingOrder: { status: 'accepted' }, now }).cancelSupplier, true);
});

test('a definitive decline while authorizing a released hold compensates; other provider failures are retried', () => {
  assert.equal(classifyAuthorizationFailure({ code: 'PAYMENT_DECLINED', status: 402 }), 'compensate');
  for (const error of [{ code: 'PROVIDER_UNAVAILABLE' }, { code: 'OUTCOME_UNKNOWN' }, { code: 'MOCK_PROVIDER_OUTAGE' }, new TypeError('x'), undefined]) {
    assert.equal(classifyAuthorizationFailure(error), 'rethrow');
  }
  assert.deepEqual(compensationPlan({ booking: booking(), intent: null, code: 'PAYMENT_DECLINED' }), {
    refund: false, voidAuthorization: false, states: { status: 'recovery_required', payment: 'declined', supplier: 'pending' },
  });
});

test('supplier orders: accepted issues, pending reconciles, anything else cannot be issued', () => {
  assert.equal(supplierOrderOutcome({ bookingId: 'b1', providerRef: 'p1', status: 'accepted' }), 'accepted');
  assert.equal(supplierOrderOutcome({ status: 'pending' }), 'pending');
  for (const order of [{ status: 'cancelled' }, { status: 'rejected' }, null, undefined]) assert.equal(supplierOrderOutcome(order), 'refused');
});

test('supplier failures: unknown outcome is marked and retried, unavailable compensates, others rethrow', () => {
  assert.equal(classifySupplierFailure({ code: 'SUPPLIER_OUTCOME_UNKNOWN' }), 'mark_unknown');
  assert.equal(classifySupplierFailure({ code: 'SUPPLIER_UNAVAILABLE' }), 'compensate');
  for (const code of ['PRICE_CHANGED','SOLD_OUT']) {
    assert.equal(classifySupplierFailure({code,disposition:'definitive'}),'compensate');
    assert.equal(classifySupplierFailure({code,disposition:'reconcile'}),'rethrow');
    assert.equal(classifySupplierFailure({code}),'rethrow');
  }
  assert.equal(classifySupplierFailure({ code: 'MOCK_PROVIDER_OUTAGE' }), 'rethrow');
  assert.equal(classifySupplierFailure(new TypeError('x')), 'rethrow');
  assert.equal(classifySupplierFailure(undefined), 'rethrow');
});

test('compensation refunds a captured payment and voids an open authorization', () => {
  const unavailableCaptured = compensationPlan({ booking: booking(), intent: { status: 'captured' }, code: 'SUPPLIER_UNAVAILABLE' });
  assert.deepEqual(unavailableCaptured, {
    refund: true, voidAuthorization: false, states: { status: 'recovery_required', payment: 'captured', supplier: 'unavailable' },
  });
  const unavailableAuthorized = compensationPlan({ booking: booking(), intent: { status: 'authorized' }, code: 'SUPPLIER_UNAVAILABLE' });
  assert.deepEqual(unavailableAuthorized, {
    refund: false, voidAuthorization: true, states: { status: 'recovery_required', payment: 'voided', supplier: 'unavailable' },
  });
  const expiredNoIntent = compensationPlan({ booking: booking({ supplier_state: 'cancelled' }), intent: undefined, code: 'QUOTE_EXPIRED_BEFORE_ISSUE' });
  assert.deepEqual(expiredNoIntent, {
    refund: false, voidAuthorization: false, states: { status: 'recovery_required', payment: 'not_started', supplier: 'cancelled' },
  });
  assert.equal(compensationAmount(15800, 5000), 10800);
  assert.equal(compensationAmount(15800, 15800), 0);
  assert.equal(compensationAmount(15800, 20000), 0);
});

test('success sets the kind-specific status and fails closed for unknown kinds', () => {
  assert.deepEqual(fulfilledTransition(booking({ kind: 'hotel' }), false),
    { states: { status: 'confirmed', supplier: 'accepted', payment: 'captured' }, event: 'BOOKING_FULFILLED' });
  assert.deepEqual(fulfilledTransition(booking({ kind: 'flight' }), true),
    { states: { status: 'ticketed', supplier: 'accepted', payment: 'captured' }, event: 'SUPPLIER_RECONCILED' });
  assert.deepEqual(fulfilledTransition(booking({ kind: 'car' }), false).states.status, 'confirmed');
  assert.throws(() => fulfilledTransition(booking({ kind: 'boat' }), false), { code: 'UNSUPPORTED_KIND' });
});

test('cancellation cancels the supplier once and queues any refund after the cancellation', () => {
  assert.deepEqual(decideCancel({ booking: booking({ status: 'cancellation_pending' }), existingOrder: { status: 'accepted' }, refundId: 'r1' }),
    { transition: true, cancelSupplier: true, enqueueRefund: true });
  assert.deepEqual(decideCancel({ booking: booking({ status: 'cancellation_pending' }), existingOrder: { status: 'cancelled' }, refundId: null }),
    { transition: true, cancelSupplier: false, enqueueRefund: false });
  assert.deepEqual(decideCancel({ booking: booking({ status: 'cancelled' }), existingOrder: { status: 'accepted' }, refundId: 'r1' }),
    { transition: false, cancelSupplier: false, enqueueRefund: false });
  assert.equal(refundAfterCancelMs, 1400);
});

test('refunds: settled or missing completes, unposted staff refunds re-verify approval, others post', () => {
  assert.deepEqual(decideRefund({ refund: undefined }), { action: 'complete' });
  assert.deepEqual(decideRefund({ refund: { status: 'settled', source: 'staff' } }), { action: 'complete' });
  assert.deepEqual(decideRefund({ refund: { status: 'pending', source: 'staff' }, posted: undefined }), { action: 'verify_approval' });
  assert.deepEqual(decideRefund({ refund: { status: 'pending', source: 'staff' }, posted: { refundId: 'r1' } }), { action: 'post' });
  assert.deepEqual(decideRefund({ refund: { status: 'pending', source: 'traveler' }, posted: undefined }), { action: 'post' });
  assert.deepEqual(decideRefund({ refund: { status: 'review', source: 'compensation' } }), { action: 'post' });
  // Provider refunds arrive in the PaymentRefund port shape.
  const refund = { id: 'r1', amount_minor: 500, currency: 'USD' };
  const posted = { refundId: 'r1', bookingId: 'b1', amountMinor: 500, currency: 'USD' };
  assert.equal(refundBindingMatches({ posted, booking: booking(), refund }), true);
  for (const changed of [{ bookingId: 'b2' }, { amountMinor: 501 }, { currency: 'CAD' }, { refundId: 'r2' }]) {
    assert.equal(refundBindingMatches({ posted: { ...posted, ...changed }, booking: booking(), refund }), false, JSON.stringify(changed));
  }
  assert.equal(paymentStateAfterRefund(15800, 15800), 'refunded');
  assert.equal(paymentStateAfterRefund(13300, 15800), 'captured');
});

test('retries back off 1500/3000/6000/12000 ms and the fifth failure goes to review', () => {
  assert.equal(maxAttempts, 5);
  assert.deepEqual(retryDelays, [1500, 3000, 6000, 12000]);
  assert.deepEqual([0, 1, 2, 3].map(previous => retryDecision(previous)), [
    { attempts: 1, review: false, status: 'pending', delayMs: 1500 },
    { attempts: 2, review: false, status: 'pending', delayMs: 3000 },
    { attempts: 3, review: false, status: 'pending', delayMs: 6000 },
    { attempts: 4, review: false, status: 'pending', delayMs: 12000 },
  ]);
  assert.deepEqual(retryDecision(4), { attempts: 5, review: true, status: 'review', delayMs: 0 });
  assert.equal(retryDecision(9).review, true);
});

test('provider callbacks target the refund job for refund events and fulfilment otherwise', () => {
  assert.deepEqual(reconcileTarget({ booking_id: 'b1', kind: 'refund_updated' }), { bookingId: 'b1', jobKind: 'refund' });
  assert.deepEqual(reconcileTarget({ booking_id: 'b1', kind: 'payment_updated' }), { bookingId: 'b1', jobKind: 'fulfill' });
  assert.deepEqual(reconcileTarget({ booking_id: 'b1', kind: 'booking_updated' }), { bookingId: 'b1', jobKind: 'fulfill' });
});

test('a voided authorization of a released hold with its stored method is re-authorized once under the release key', () => {
  const now = new Date('2026-12-07T12:00:00Z');
  const booking = { id: '00000000-0000-4000-8000-0000000000b1', total_minor: 15800, currency: 'USD' };
  const voided = { status: 'voided', amountMinor: 15800, currency: 'USD' };
  assert.equal(releaseAuthorizationKey(booking.id, 2), booking.id + ':release:2');
  for (const version of [0, -1, 1.5, '2', null, undefined]) assert.throws(() => releaseAuthorizationKey(booking.id, version), TypeError, String(version));
  assert.throws(() => releaseAuthorizationKey('', 2), TypeError);
  // Allowed: released (a release version), the verified method still stored, and no supplier order yet.
  assert.deepEqual(decideAuthorization({ intent: voided, now, booking, releaseVersion: 2, storedMethod: true }),
    { action: 'reauthorize', idempotencyKey: booking.id + ':release:2' });
  // Denied: any missing condition keeps the old outcome (a voided authorization compensates).
  for (const [label, input] of [
    ['not released', { releaseVersion: null, storedMethod: true }],
    ['method already used or dropped', { releaseVersion: 2, storedMethod: false }],
    ['a supplier order exists', { releaseVersion: 2, storedMethod: true, existingOrder: { status: 'accepted' } }],
    ['no release information (the second decision)', {}],
  ]) {
    assert.equal(decideAuthorization({ intent: voided, now, booking, ...input }).action, 'compensate', label);
  }
  // Only a voided authorization is re-authorized: an open, captured or step-up intent is decided as before.
  assert.deepEqual(decideAuthorization({ intent: { ...voided, status: 'authorized' }, now, booking, releaseVersion: 2, storedMethod: true }), { action: 'proceed' });
  assert.deepEqual(decideAuthorization({ intent: { ...voided, status: 'captured' }, now, booking, releaseVersion: 2, storedMethod: true }), { action: 'proceed' });
  assert.equal(decideAuthorization({ intent: { status: 'action_required' }, now, booking, releaseVersion: 2, storedMethod: true }).code, 'PAYMENT_STEP_UP_REQUIRED');
});
