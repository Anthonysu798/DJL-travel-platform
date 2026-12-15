// Stripe payment adapter: error and status mapping, idempotency keys and metadata, lost responses reconciled by
// lookup, expiry, 3-D Secure, key modes and webhook signatures. Runs against the local fake Stripe server
// (tests/contract/ports/stripe-fake.mjs); synthetic data only, no network beyond 127.0.0.1.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { after, describe, test } from 'node:test';
import { LIVE_PROVIDERS } from '../../../services/api/src/config/providers.mjs';
import { credentialProblems } from '../../../services/api/src/config/provider-credentials.mjs';
import { API_VARIABLES } from '../../../services/api/src/config/schema.mjs';
import { LIVE_ADAPTERS, paymentsProvider } from '../../../services/api/src/integrations/registry.mjs';
import {
  STRIPE_API_VERSION, STRIPE_CAPABILITIES, STRIPE_WEBHOOK_EVENTS, createStripePaymentProvider, formEncode, parseStripeWebhook, stripeFailure,
  toPortIntent, verifyStripeSignature, voidIdempotencyKey,
} from '../../../services/api/src/integrations/payments/stripe.mjs';
import { parseForm, startFakeStripe, stripeSignatureHeader } from '../../contract/ports/stripe-fake.mjs';

const secretKey = 'sk_test_' + randomBytes(18).toString('hex');
const webhookSecret = 'whsec_' + randomBytes(24).toString('base64url');
// pk_test_x is a placeholder that only exercises the mode guard (the adapter never uses the publishable key).
const settings = { DJL_STRIPE_SECRET_KEY: secretKey, DJL_STRIPE_WEBHOOK_SECRET: webhookSecret, DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' };
const fake = await startFakeStripe({ secretKey, apiVersion: STRIPE_API_VERSION });
after(() => fake.close());

const adapter = (options = {}) => createStripePaymentProvider({ providers: { payments: 'stripe' } },
  { mode: 'sandbox', fetch: fake.fetch, baseUrl: fake.baseUrl, settings, ...options });
const authorizeRequest = (overrides = {}) => ({ bookingId: randomUUID(), amountMinor: 12_345, currency: 'CAD', paymentMethodRef: 'pm_fake_visa', ...overrides });
const rejection = async promise => promise.then(() => assert.fail('expected a rejection'), error => error);
const intentsCreated = () => fake.requestsTo('POST', '/v1/payment_intents').length;
const leaks = error => [secretKey, webhookSecret, 'pi_fake', 'secret_synthetic', 'Your card', 'No such'].filter(text =>
  (String(error.message) + JSON.stringify(error)).includes(text));

describe('error mapping (stripeFailure)', () => {
  // Every row cites the Stripe page it comes from in stripe.mjs.
  const cases = [
    [429, { type: 'invalid_request_error', code: 'rate_limit' }, 'authorize', 'RATE_LIMITED'],
    [429, { type: 'invalid_request_error', code: 'lock_timeout' }, 'capture', 'RATE_LIMITED'],
    [500, { type: 'api_error' }, 'authorize', 'OUTCOME_UNKNOWN'],
    [503, { type: 'api_error' }, 'refund', 'OUTCOME_UNKNOWN'],
    [502, {}, 'lookup', 'PROVIDER_UNAVAILABLE'],
    [424, {}, 'void', 'OUTCOME_UNKNOWN'],
    [401, { type: 'invalid_request_error' }, 'authorize', 'PROVIDER_MISCONFIGURED'],
    [403, { type: 'invalid_request_error' }, 'lookup', 'PROVIDER_MISCONFIGURED'],
    [400, { type: 'invalid_request_error', code: 'testmode_charges_only' }, 'authorize', 'PROVIDER_MISCONFIGURED'],
    [401, { type: 'invalid_request_error', code: 'api_key_expired' }, 'capture', 'PROVIDER_MISCONFIGURED'],
    [400, { type: 'idempotency_error' }, 'authorize', 'IDEMPOTENCY_CONFLICT'],
    [409, { type: 'invalid_request_error', code: 'idempotency_key_in_use' }, 'refund', 'OUTCOME_UNKNOWN'],
    [409, { type: 'invalid_request_error', code: 'idempotency_key_in_use' }, 'lookup', 'PROVIDER_UNAVAILABLE'],
    [402, { type: 'card_error', code: 'card_declined', decline_code: 'generic_decline' }, 'authorize', 'PAYMENT_DECLINED'],
    [402, { type: 'card_error', code: 'card_declined', decline_code: 'insufficient_funds' }, 'authorize', 'PAYMENT_DECLINED'],
    [402, { type: 'card_error', code: 'expired_card' }, 'authorize', 'PAYMENT_DECLINED'],
    [402, { type: 'card_error', code: 'incorrect_cvc' }, 'authorize', 'PAYMENT_DECLINED'],
    [402, { type: 'card_error', code: 'processing_error' }, 'authorize', 'PAYMENT_DECLINED'],
    [400, { type: 'invalid_request_error', code: 'payment_intent_authentication_failure' }, 'authorize', 'PAYMENT_DECLINED'],
    [402, { type: 'card_error', code: 'authentication_required' }, 'authorize', 'PAYMENT_ACTION_REQUIRED'],
    [400, { type: 'invalid_request_error', code: 'charge_expired_for_capture' }, 'capture', 'AUTHORIZATION_EXPIRED'],
    [400, { type: 'invalid_request_error', code: 'capture_charge_authorization_expired' }, 'capture', 'AUTHORIZATION_EXPIRED'],
    [400, { type: 'invalid_request_error', code: 'charge_already_refunded' }, 'refund', 'REFUND_REJECTED'],
    [400, { type: 'invalid_request_error', code: 'charge_disputed' }, 'refund', 'REFUND_REJECTED'],
    [400, { type: 'invalid_request_error', param: 'amount' }, 'refund', 'REFUND_REJECTED'],
    [400, { type: 'invalid_request_error', code: 'payment_intent_unexpected_state' }, 'capture', 'INVALID_INPUT'],
    [400, { type: 'invalid_request_error', code: 'parameter_missing' }, 'authorize', 'INVALID_INPUT'],
    [404, { type: 'invalid_request_error', code: 'resource_missing' }, 'verify', 'INVALID_INPUT'],
    [404, { type: 'invalid_request_error', code: 'resource_missing' }, 'capture', 'NOT_FOUND'],
  ];
  for (const [status, body, operation, expected] of cases) {
    test(status + ' ' + (body.code ?? body.type ?? '-') + ' on ' + operation + ' is ' + expected, () => {
      const error = stripeFailure(status, { ...body, message: 'Leaky ' + secretKey }, { operation, retryAfterSeconds: 3 });
      assert.equal(error.code, expected);
      assert.equal(error.provider, 'stripe');
      assert.ok(!(error.message + JSON.stringify(error)).includes(secretKey), 'no Stripe message in the error');
      if (body.code) assert.equal(error.providerCode, body.code.toUpperCase());
      if (expected === 'RATE_LIMITED') assert.equal(error.retryAfterSeconds, 3);
    });
  }

  test('PaymentIntent statuses map to port statuses; never-authorized ones are not port intents', () => {
    const base = { id: 'pi_x', amount: 100, currency: 'cad' };
    assert.equal(toPortIntent({ ...base, status: 'requires_capture' }, 'b').status, 'authorized');
    assert.equal(toPortIntent({ ...base, status: 'requires_action' }, 'b').status, 'action_required');
    assert.equal(toPortIntent({ ...base, status: 'succeeded' }, 'b').status, 'captured');
    assert.equal(toPortIntent({ ...base, status: 'canceled' }, 'b').status, 'voided');
    for (const status of ['requires_payment_method', 'requires_confirmation', 'processing']) assert.equal(toPortIntent({ ...base, status }, 'b'), null);
    const held = toPortIntent({ ...base, status: 'requires_capture', latest_charge: { payment_method_details: { card: { capture_before: 1_800_000_000 } } } }, 'b');
    assert.deepEqual(held, { bookingId: 'b', providerRef: 'pi_x', amountMinor: 100, currency: 'CAD', status: 'authorized', expiresAt: new Date(1_800_000_000_000) });
  });

  test('bodies are form encoded with Stripe bracket nesting', () => {
    const encoded = formEncode({ amount: 5, metadata: { djl_booking_id: 'b' }, expand: ['latest_charge'], confirm: true, skip: undefined });
    assert.equal(decodeURIComponent(encoded), 'amount=5&metadata[djl_booking_id]=b&expand[]=latest_charge&confirm=true');
    assert.deepEqual(parseForm(encoded), { amount: '5', metadata: { djl_booking_id: 'b' }, expand: ['latest_charge'], confirm: 'true' });
  });
});

describe('configuration and registration', () => {
  test('key modes follow the documented prefixes in the provider catalog (sk_/rk_ then _test_ or _live_)', () => {
    const entry = LIVE_PROVIDERS.payments.stripe;
    assert.equal(entry.keyVariable, 'DJL_STRIPE_SECRET_KEY');
    const problems = (mode, key) => credentialProblems({ port: 'payments', mode, entry, settings: { DJL_STRIPE_SECRET_KEY: key }, selector: 'DJL_PAYMENT_MODE' })
      .map(problem => problem.variable);
    for (const key of ['sk_test_' + 'a'.repeat(24), 'rk_test_' + 'a'.repeat(24)]) assert.deepEqual([problems('sandbox', key), problems('live', key)], [[], ['DJL_STRIPE_SECRET_KEY']]);
    for (const key of ['sk_live_' + 'a'.repeat(24), 'rk_live_' + 'a'.repeat(24)]) assert.deepEqual([problems('live', key), problems('sandbox', key)], [[], ['DJL_STRIPE_SECRET_KEY']]);
    for (const bad of ['pk_test_' + 'a'.repeat(24), 'sk_test_', 'sk_org_test_' + 'a'.repeat(24), 'whsec_abc']) {
      assert.deepEqual([problems('sandbox', bad), problems('live', bad)], [['DJL_STRIPE_SECRET_KEY'], ['DJL_STRIPE_SECRET_KEY']], bad);
    }
    assert.deepEqual([...entry.variables, ...entry.secrets], ['DJL_STRIPE_PUBLISHABLE_KEY', 'DJL_STRIPE_SECRET_KEY', 'DJL_STRIPE_WEBHOOK_SECRET']);
    for (const name of entry.secrets) {
      const variable = API_VARIABLES.find(item => item.name === name);
      assert.ok(variable?.secret && variable.file && variable.production === 'optional', name);
    }
  });

  test('the registry builds the stripe adapter from config.providerSettings and checks it against the port', () => {
    assert.equal(LIVE_ADAPTERS.payments.stripe, createStripePaymentProvider);
    const built = paymentsProvider({ environment: 'local', providers: { payments: 'stripe' }, providerSettings: { payments: settings } });
    assert.equal(built.id, 'stripe');
    assert.deepEqual(built.capabilities(), [...STRIPE_CAPABILITIES]);
    assert.deepEqual([...STRIPE_CAPABILITIES], ['authorize', 'capture', 'void', 'refund', 'partial_refund', 'step_up', 'webhooks']);
  });

  test('missing, malformed or wrong-mode credentials are PROVIDER_MISCONFIGURED and never echoed', () => {
    const live = 'sk_live_' + randomBytes(18).toString('hex');
    const cases = [
      {}, { DJL_STRIPE_SECRET_KEY: secretKey }, { DJL_STRIPE_WEBHOOK_SECRET: webhookSecret },
      { ...settings, DJL_STRIPE_SECRET_KEY: '' }, { ...settings, DJL_STRIPE_WEBHOOK_SECRET: 'not-a-secret' },
    ];
    for (const values of cases) {
      assert.throws(() => createStripePaymentProvider({}, { mode: 'sandbox', settings: values }), error => error.code === 'PROVIDER_MISCONFIGURED');
    }
    // Without a mode (built outside the registry) the adapter refuses.
    assert.throws(() => createStripePaymentProvider({}, { settings }), { code: 'PROVIDER_MISCONFIGURED', providerCode: 'MODE_REQUIRED' });
    // A key of the other mode, or not a secret or restricted key, is refused by the registry before the adapter is built.
    const config = (environment, key) => ({ environment, providers: { payments: 'stripe' }, providerSettings: { payments: { ...settings, DJL_STRIPE_SECRET_KEY: key,
      DJL_STRIPE_PUBLISHABLE_KEY: environment === 'production' ? 'pk_live_x' : 'pk_test_x' } } });
    for (const [environment, key] of [['local', live], ['production', secretKey], ['local', 'pk_test_' + 'a'.repeat(24)]]) {
      assert.throws(() => paymentsProvider(config(environment, key)),
        error => error.code === 'PROVIDER_UNAVAILABLE' && !(error.message + JSON.stringify(error)).includes(key));
    }
    assert.equal(paymentsProvider(config('production', live)).id, 'stripe');
  });
});

describe('requests', () => {
  test('every request pins the API version, authenticates with the key and form-encodes the body', async () => {
    const before = fake.state.requests.length;
    const request = authorizeRequest();
    await adapter().authorize(request);
    const sent = fake.state.requests.slice(before);
    assert.ok(sent.length >= 1);
    for (const entry of sent) {
      assert.equal(entry.version, STRIPE_API_VERSION);
      assert.equal(entry.authorization, 'Bearer ' + secretKey);
    }
    const create = sent.find(entry => entry.path === '/v1/payment_intents');
    assert.equal(create.contentType, 'application/x-www-form-urlencoded');
    assert.equal(create.idempotencyKey, request.bookingId);
    assert.deepEqual(create.form, {
      amount: '12345', currency: 'cad', capture_method: 'manual', confirm: 'true', allowed_payment_method_types: ['card'],
      metadata: { djl_booking_id: request.bookingId, djl_authorization_key: request.bookingId }, expand: ['latest_charge'],
      payment_method: 'pm_fake_visa', use_stripe_sdk: 'true',
    });
  });

  test('a ConfirmationToken is sent as confirmation_token; card data and other references never are', async () => {
    const stripe = adapter();
    const request = authorizeRequest({ paymentMethodRef: 'ctoken_fake_ok' });
    assert.equal((await stripe.authorize(request)).status, 'authorized');
    const create = fake.requestsTo('POST', '/v1/payment_intents').at(-1);
    assert.equal(create.form.confirmation_token, 'ctoken_fake_ok');
    assert.equal(create.form.payment_method, undefined);
    const count = fake.state.requests.length;
    for (const paymentMethodRef of ['4242424242424242', 'tok_visa', 'tok_mock_success', 'pm_', 'pm_bad id', 'src_123', { number: '4242' }]) {
      assert.equal((await rejection(stripe.authorize(authorizeRequest({ paymentMethodRef })))).code, 'INVALID_INPUT', String(paymentMethodRef));
    }
    assert.equal(fake.state.requests.length, count, 'refused before any request');
  });

  test('capture, void and refund use the documented idempotency keys and metadata', async () => {
    const stripe = adapter();
    const paid = authorizeRequest();
    const intent = await stripe.authorize(paid);
    await stripe.capture({ bookingId: paid.bookingId });
    assert.equal(fake.requestsTo('POST', '/v1/payment_intents/' + intent.providerRef + '/capture')[0].idempotencyKey, 'capture-' + paid.bookingId);
    const refundId = randomUUID();
    await stripe.refund({ refundId, bookingId: paid.bookingId, amountMinor: 345, currency: 'CAD', beneficiary: 'original_tender' });
    const refund = fake.requestsTo('POST', '/v1/refunds').at(-1);
    assert.equal(refund.idempotencyKey, refundId);
    assert.deepEqual(refund.form, { payment_intent: intent.providerRef, amount: '345', metadata: { djl_refund_id: refundId, djl_booking_id: paid.bookingId } });
    const held = authorizeRequest();
    const hold = await stripe.authorize(held);
    await stripe.void({ bookingId: held.bookingId });
    assert.equal(fake.requestsTo('POST', '/v1/payment_intents/' + hold.providerRef + '/cancel')[0].idempotencyKey, 'void-' + held.bookingId + ':' + hold.providerRef);
    assert.equal(voidIdempotencyKey('b', 'pi_' + 'x'.repeat(300)).length, 'void-b:'.length + 64);
  });

  test('a released risk hold is authorized again under the release key; voids name the intent they cancel', async () => {
    const stripe = adapter();
    const request = authorizeRequest();
    const first = await stripe.authorize(request);
    const voided = await stripe.void({ bookingId: request.bookingId });
    assert.equal(voided.status, 'voided');
    assert.equal(voided.providerRef, first.providerRef);
    assert.equal((await stripe.lookup({ bookingId: request.bookingId })).status, 'voided');
    const releaseKey = request.bookingId + ':release:3';
    const second = await stripe.authorize({ ...request, idempotencyKey: releaseKey });
    assert.notEqual(second.providerRef, first.providerRef);
    const create = fake.requestsTo('POST', '/v1/payment_intents').at(-1);
    assert.equal(create.idempotencyKey, releaseKey);
    assert.equal(create.form.metadata.djl_authorization_key, releaseKey);
    assert.equal((await stripe.lookup({ bookingId: request.bookingId })).providerRef, second.providerRef, 'lookup returns the newest payment');
    await stripe.void({ bookingId: request.bookingId });
    const keys = fake.state.requests.filter(entry => entry.path.endsWith('/cancel') && entry.form !== undefined && entry.idempotencyKey?.startsWith('void-' + request.bookingId))
      .map(entry => entry.idempotencyKey);
    assert.deepEqual(keys, ['void-' + request.bookingId + ':' + first.providerRef, 'void-' + request.bookingId + ':' + second.providerRef]);
    assert.equal((await stripe.void({ bookingId: request.bookingId })).status, 'voided', 'a repeated void returns the cancelled intent');
  });
});

describe('lost responses reconcile by lookup', () => {
  test('authorize: OUTCOME_UNKNOWN, then lookup finds the authorization and a retry under the same key creates nothing', async () => {
    const stripe = adapter();
    const request = authorizeRequest();
    fake.loseResponse(entry => entry.path === '/v1/payment_intents' && entry.idempotencyKey === request.bookingId);
    const lost = await rejection(stripe.authorize(request));
    assert.equal(lost.code, 'OUTCOME_UNKNOWN');
    assert.equal(lost.disposition, 'reconcile');
    // A fresh process (no memory of the request) finds it by DJL reference through search.
    const found = await adapter().lookup({ bookingId: request.bookingId });
    assert.equal(found.status, 'authorized');
    assert.equal(found.amountMinor, request.amountMinor);
    const created = intentsCreated();
    const retried = await adapter().authorize(request);
    assert.equal(retried.providerRef, found.providerRef);
    assert.equal(intentsCreated(), created + 1, 'one replayed request');
    assert.equal([...fake.state.intents.values()].filter(intent => intent.metadata.djl_booking_id === request.bookingId).length, 1, 'one PaymentIntent');
  });

  test('refund: OUTCOME_UNKNOWN, then lookupRefund finds it and a re-post returns it without refunding twice', async () => {
    const stripe = adapter();
    const paid = authorizeRequest();
    await stripe.authorize(paid);
    await stripe.capture({ bookingId: paid.bookingId });
    const refund = { refundId: randomUUID(), bookingId: paid.bookingId, amountMinor: 2_000, currency: 'CAD', beneficiary: 'original_tender' };
    fake.loseResponse(entry => entry.path === '/v1/refunds' && entry.method === 'POST' && entry.idempotencyKey === refund.refundId);
    assert.equal((await rejection(stripe.refund(refund))).code, 'OUTCOME_UNKNOWN');
    const found = await adapter().lookupRefund({ refundId: refund.refundId, bookingId: paid.bookingId });
    assert.deepEqual(found, { refundId: refund.refundId, bookingId: paid.bookingId, amountMinor: 2_000, currency: 'CAD' });
    const posts = fake.requestsTo('POST', '/v1/refunds').length;
    assert.deepEqual(await adapter().refund(refund), found);
    assert.equal(fake.requestsTo('POST', '/v1/refunds').length, posts, 'the earlier refund was found by listing; nothing was posted');
    assert.equal(fake.state.refunds.filter(entry => entry.metadata.djl_refund_id === refund.refundId).length, 1);
    assert.equal(await adapter().lookupRefund({ refundId: refund.refundId }), null, 'without the booking id the refund cannot be listed');
    assert.equal((await rejection(adapter().refund({ ...refund, amountMinor: 2_001 }))).code, 'IDEMPOTENCY_CONFLICT');
  });

  test('a search that has not caught up: the same instance still finds its own intent; providerRef always does', async () => {
    const stripe = adapter();
    const request = authorizeRequest();
    const intent = await stripe.authorize(request);
    fake.hideFromSearch(intent.providerRef);
    assert.equal((await stripe.lookup({ bookingId: request.bookingId })).providerRef, intent.providerRef);
    assert.equal(await adapter().lookup({ bookingId: request.bookingId }), null);
    assert.equal((await adapter().lookup({ bookingId: request.bookingId, providerRef: intent.providerRef })).providerRef, intent.providerRef);
    const notYet = await rejection(adapter().capture({ bookingId: request.bookingId }));
    assert.equal(notYet.code, 'PROVIDER_UNAVAILABLE', 'nothing was captured, so the worker may retry');
    assert.equal((await adapter().capture({ bookingId: request.bookingId, providerRef: intent.providerRef })).status, 'captured');
  });

  test('a success body that cannot be read is OUTCOME_UNKNOWN on a mutation and retryable on a read', async () => {
    const stripe = adapter();
    const request = authorizeRequest();
    fake.failNext(entry => entry.path === '/v1/payment_intents' && entry.idempotencyKey === request.bookingId, { status: 200, body: 'not an intent' });
    assert.equal((await rejection(stripe.authorize(request))).code, 'OUTCOME_UNKNOWN');
    fake.failNext(entry => entry.path === '/v1/payment_intents/search', { status: 200, body: { data: 'nope' } });
    assert.equal((await rejection(adapter().lookup({ bookingId: request.bookingId }))).code, 'PROVIDER_UNAVAILABLE');
  });

  test('a Stripe 5xx on a mutation is OUTCOME_UNKNOWN; on a read it is retryable; 429 is RATE_LIMITED', async () => {
    const stripe = adapter();
    const request = authorizeRequest();
    fake.failNext(entry => entry.path === '/v1/payment_intents', { status: 500, body: { error: { type: 'api_error', message: secretKey } } });
    const unknown = await rejection(stripe.authorize(request));
    assert.equal(unknown.code, 'OUTCOME_UNKNOWN');
    assert.deepEqual(leaks(unknown), []);
    fake.failNext(entry => entry.path === '/v1/payment_intents/search', { status: 503, body: { error: { type: 'api_error' } } });
    assert.equal((await rejection(stripe.lookup({ bookingId: request.bookingId }))).code, 'PROVIDER_UNAVAILABLE');
    fake.failNext(entry => entry.path === '/v1/payment_intents', { status: 429, body: { error: { type: 'invalid_request_error', code: 'rate_limit' } }, headers: { 'retry-after': '2' } });
    const limited = await rejection(stripe.authorize(request));
    assert.equal(limited.code, 'RATE_LIMITED');
    assert.equal(limited.retryAfterSeconds, 2);
    fake.failNext(entry => entry.path === '/v1/payment_intents', { status: 401, body: { error: { type: 'invalid_request_error' } } });
    assert.equal((await rejection(stripe.authorize(request))).code, 'PROVIDER_MISCONFIGURED');
  });

  test('a refused connection is PROVIDER_UNAVAILABLE even on authorize (nothing was sent)', async () => {
    fake.setAvailable(false);
    try {
      const error = await rejection(adapter().authorize(authorizeRequest()));
      assert.equal(error.code, 'PROVIDER_UNAVAILABLE');
      assert.equal(error.providerCode, 'ECONNREFUSED');
    } finally {
      fake.setAvailable(true);
    }
  });
});

describe('declines, 3-D Secure and expiry', () => {
  test('declines are PAYMENT_DECLINED with the Stripe code kept, never the decline text', async () => {
    for (const [paymentMethodRef, providerCode, code] of [['pm_fake_decline', 'CARD_DECLINED', 'PAYMENT_DECLINED'],
      ['pm_fake_insufficient', 'CARD_DECLINED', 'PAYMENT_DECLINED'], ['pm_fake_auth_required', 'AUTHENTICATION_REQUIRED', 'PAYMENT_ACTION_REQUIRED']]) {
      const request = authorizeRequest({ paymentMethodRef });
      const error = await rejection(adapter().authorize(request));
      assert.equal(error.code, code, paymentMethodRef);
      assert.equal(error.providerCode, providerCode);
      assert.deepEqual(leaks(error), []);
      assert.equal(await adapter().lookup({ bookingId: request.bookingId }), null, 'a declined attempt holds nothing');
      assert.equal(await adapter().void({ bookingId: request.bookingId }), null);
    }
  });

  test('requires_action is action_required; once the traveler completes it, a replayed authorize reports the hold', async () => {
    const stripe = adapter();
    const request = authorizeRequest({ paymentMethodRef: 'pm_fake_3ds' });
    const pending = await stripe.authorize(request);
    assert.equal(pending.status, 'action_required');
    assert.equal(pending.expiresAt, undefined);
    assert.equal((await rejection(stripe.capture({ bookingId: request.bookingId }))).code, 'PAYMENT_ACTION_REQUIRED');
    fake.completeAction(pending.providerRef);
    const replayed = await stripe.authorize(request);
    assert.equal(replayed.providerRef, pending.providerRef);
    assert.equal(replayed.status, 'authorized');
  });

  test('expiry: capture_before passed, Stripe cancelled the hold, or Stripe refuses the capture', async () => {
    const stripe = adapter();
    const first = authorizeRequest();
    const intent = await stripe.authorize(first);
    assert.ok(intent.expiresAt instanceof Date);
    const late = new Date(intent.expiresAt.getTime() + 1_000);
    const before = fake.state.requests.length;
    const windowClosed = await rejection(stripe.capture({ bookingId: first.bookingId }, { now: late }));
    assert.equal(windowClosed.code, 'AUTHORIZATION_EXPIRED');
    assert.equal(windowClosed.providerCode, 'CAPTURE_WINDOW_CLOSED');
    assert.ok(!fake.state.requests.slice(before).some(entry => entry.path.endsWith('/capture')), 'no capture request after capture_before');

    const second = authorizeRequest();
    const lapsed = await stripe.authorize(second);
    fake.expire(lapsed.providerRef);
    assert.equal((await stripe.lookup({ bookingId: second.bookingId })).status, 'voided');
    const cancelled = await rejection(stripe.capture({ bookingId: second.bookingId }));
    assert.equal(cancelled.code, 'AUTHORIZATION_EXPIRED');
    assert.equal(cancelled.providerCode, 'AUTHORIZATION_LAPSED');

    const third = authorizeRequest();
    const racing = await stripe.authorize(third);
    fake.shortenCaptureWindow(racing.providerRef, Math.floor(Date.now() / 1000) - 1);
    const refused = await rejection(stripe.capture({ bookingId: third.bookingId }, { now: new Date(0) }));
    assert.equal(refused.code, 'AUTHORIZATION_EXPIRED');
    assert.equal(refused.providerCode, 'CHARGE_EXPIRED_FOR_CAPTURE');
  });

  test('a pending refund stays unresolved across a restart until its own payment reports success', async () => {
    const stripe = adapter();
    const {bookingId} = authorizeRequest();
    const intent = await stripe.authorize(authorizeRequest({bookingId}));
    await stripe.capture({bookingId});
    const refundId = randomUUID();
    const request = {bookingId,refundId,amountMinor:1300,currency:'CAD',beneficiary:'original_tender'};
    const sent = {id:'re_synthetic',object:'refund',amount:1300,currency:'cad',status:'pending',
      metadata:{djl_refund_id:refundId,djl_booking_id:bookingId}, payment_intent:intent.providerRef};
    fake.failNext(entry => entry.method === 'POST' && entry.path === '/v1/refunds',
      {status:200,body:sent});
    assert.equal((await rejection(stripe.refund(request))).disposition,'reconcile');
    fake.state.refunds.push(sent);
    const attempts = fake.requestsTo('POST','/v1/refunds').length;
    for (const status of ['pending','requires_action',null,undefined,'unknown']) {
      sent.status=status;
      assert.equal((await rejection(adapter().lookupRefund({bookingId,refundId}))).disposition,'reconcile');
      assert.equal((await rejection(adapter().refund(request))).disposition,'reconcile');
    }
    for (const status of ['failed','canceled']) {
      sent.status=status;
      assert.equal((await rejection(adapter().lookupRefund({bookingId,refundId}))).code,'REFUND_REJECTED');
    }
    sent.status='succeeded';
    assert.deepEqual(await adapter().lookupRefund({bookingId,refundId}),{bookingId,refundId,amountMinor:1300,currency:'CAD'});
    assert.equal(fake.requestsTo('POST','/v1/refunds').length,attempts);
  });

  test('refund responses must identify the original transaction and the approved booking', async () => {
    const stripe = adapter();
    const {bookingId} = authorizeRequest();
    const intent = await stripe.authorize(authorizeRequest({bookingId}));
    await stripe.capture({bookingId});
    const refundId = randomUUID();
    const valid = {id:'re_synthetic',object:'refund',amount:500,currency:'cad',status:'succeeded',
      metadata:{djl_refund_id:refundId,djl_booking_id:bookingId},payment_intent:intent.providerRef};
    for (const wrong of [{payment_intent:'pi_unrelated'}, {metadata:{...valid.metadata,djl_booking_id:randomUUID()}}]) {
      fake.failNext(entry => entry.method === 'GET' && entry.path === '/v1/refunds',
        {status:200,body:{data:[{...valid,...wrong}],has_more:false}});
      const error = await rejection(stripe.lookupRefund({bookingId,refundId}));
      assert.equal(error.code,'IDEMPOTENCY_CONFLICT');
      assert.deepEqual(leaks(error),[]);
    }
  });

  test('refund rules: captured only, same currency, original tender, aggregate cap, partial then full', async () => {
    const stripe = adapter();
    const held = authorizeRequest();
    await stripe.authorize(held);
    const refund = fields => stripe.refund({ refundId: randomUUID(), bookingId: held.bookingId, amountMinor: 1_000, currency: 'CAD', beneficiary: 'original_tender', ...fields });
    assert.equal((await rejection(refund())).providerCode, 'NOT_CAPTURED');
    await stripe.capture({ bookingId: held.bookingId });
    assert.equal((await rejection(refund({ currency: 'USD' }))).providerCode, 'CURRENCY_MISMATCH');
    assert.equal((await rejection(refund({ beneficiary: 'other_account' }))).code, 'INVALID_INPUT');
    assert.equal((await refund({ amountMinor: 12_000 })).amountMinor, 12_000);
    assert.equal((await rejection(refund({ amountMinor: 346 }))).code, 'REFUND_REJECTED');
    assert.equal((await refund({ amountMinor: 345 })).amountMinor, 345);
    assert.equal((await rejection(refund({ amountMinor: 1 }))).providerCode, 'CHARGE_ALREADY_REFUNDED');
  });
});

describe('verifyPaymentMethod', () => {
  test('reads the PaymentMethod or ConfirmationToken without creating an intent', async () => {
    const stripe = adapter();
    const check = (paymentMethodRef, now) => stripe.verifyPaymentMethod({ paymentMethodRef, bookingId: randomUUID(), amountMinor: 5_000, currency: 'CAD' }, now ? { now } : {});
    const created = intentsCreated();
    assert.deepEqual(await check('pm_fake_visa'), { status: 'usable' });
    assert.deepEqual(await check('pm_fake_sepa'), { status: 'declined' });
    assert.deepEqual(await check('ctoken_fake_ok'), { status: 'usable' });
    assert.equal((await rejection(check('pm_fake_unknown'))).code, 'INVALID_INPUT');
    assert.equal((await rejection(check('ctoken_fake_expired'))).providerCode, 'TOKEN_EXPIRED');
    assert.equal((await rejection(check('ctoken_fake_used'))).providerCode, 'TOKEN_USED');
    assert.equal((await rejection(check('tok_mock_success'))).code, 'INVALID_INPUT');
    assert.equal(intentsCreated(), created);
  });
});

describe('verifyWebhook (Stripe-Signature)', () => {
  const raw = JSON.stringify({ id: 'evt_synthetic', type: 'payment_intent.succeeded', data: { object: { id: 'pi_synthetic' } } });
  const nowSeconds = 1_800_000_000;
  const at = seconds => new Date(seconds * 1000);
  const stripe = adapter({ clock: () => at(nowSeconds) });

  test('accepts a valid signature over the raw body, as a string or a Buffer, under any header case', () => {
    const header = stripeSignatureHeader(webhookSecret, raw, nowSeconds);
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': header }), true);
    assert.equal(stripe.verifyWebhook(Buffer.from(raw), { 'Stripe-Signature': header }), true);
  });

  test('rejects tampering, another secret, a missing or malformed header and v0-only signatures', () => {
    const header = stripeSignatureHeader(webhookSecret, raw, nowSeconds);
    assert.equal(stripe.verifyWebhook(raw + ' ', { 'stripe-signature': header }), false);
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': stripeSignatureHeader('whsec_other_secret_value', raw, nowSeconds) }), false);
    assert.equal(stripe.verifyWebhook(raw, {}), false);
    assert.equal(stripe.verifyWebhook(raw, undefined), false);
    for (const bad of ['', 't=' + nowSeconds, 'v1=' + 'a'.repeat(64), 'garbage', header.replace('v1=', 'v0='),
      header + ',t=' + nowSeconds, header.replace(/v1=([a-f0-9]{64})/, (_, hex) => 'v1=' + hex.toUpperCase())]) {
      assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': bad }), false, bad);
    }
    assert.equal(stripe.verifyWebhook({ not: 'raw' }, { 'stripe-signature': header }), false);
  });

  test('rejects a replay outside the 300 second tolerance, in either direction; accepts inside it', () => {
    const replayed = stripeSignatureHeader(webhookSecret, raw, nowSeconds - 301);
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': replayed }), false);
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': stripeSignatureHeader(webhookSecret, raw, nowSeconds + 301) }), false);
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': stripeSignatureHeader(webhookSecret, raw, nowSeconds - 299) }), true);
    // Changing t to a fresh value breaks the signature, because t is signed.
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': replayed.replace('t=' + (nowSeconds - 301), 't=' + nowSeconds) }), false);
  });

  test('accepts any one valid v1 (rolled secrets) and ignores debug entries', () => {
    const valid = stripeSignatureHeader(webhookSecret, raw, nowSeconds).split(',')[1];
    const header = ['t=' + nowSeconds, 'v1=' + 'b'.repeat(64), valid, 'v0=' + 'c'.repeat(64), 'secret=whsec_****abcd', 'destination=we_synthetic', 'payload=a25aefc6'].join(',');
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': header }), true);
    assert.equal(verifyStripeSignature({ secret: webhookSecret, raw, header, now: at(nowSeconds), toleranceSeconds: 0 }), false, 'a zero tolerance is refused');
  });
});

describe('webhook events (parseWebhook)', () => {
  const bookingId = randomUUID();
  const event = (type, object, overrides = {}) => ({ id: 'evt_1SyntheticEvent00000001', object: 'event', type, livemode: false, created: 1_800_000_000,
    api_version: STRIPE_API_VERSION, data: { object: { metadata: { djl_booking_id: bookingId }, ...object } }, ...overrides });
  const parse = (body, mode = 'sandbox') => parseStripeWebhook(JSON.stringify(body), { mode });
  const occurredAt = new Date(1_800_000_000 * 1000).toISOString();

  test('PaymentIntent events are payment_updated and refund events (including refund.failed) are refund_updated', () => {
    for (const [type, kind] of Object.entries(STRIPE_WEBHOOK_EVENTS)) {
      const object = type.startsWith('refund.') ? { id: 're_synthetic', object: 'refund' } : { id: 'pi_synthetic', object: 'payment_intent' };
      assert.deepEqual(parse(event(type, object)), { id: 'evt_1SyntheticEvent00000001', bookingId, kind, occurredAt }, type);
    }
    assert.equal(STRIPE_WEBHOOK_EVENTS['refund.failed'], 'refund_updated');
    assert.equal(STRIPE_WEBHOOK_EVENTS['payment_intent.amount_capturable_updated'], 'payment_updated');
    assert.equal(parse(event('payment_intent.succeeded', {}, { livemode: true }), 'live')?.kind, 'payment_updated');
  });

  test('other events, objects DJL did not create, other-mode events and unreadable bodies are dropped (null)', () => {
    for (const body of [event('charge.succeeded', {}), event('customer.created', {}), event('payment_intent.succeeded', { metadata: {} }),
      event('payment_intent.succeeded', {}, { livemode: true }), event('payment_intent.succeeded', {}, { object: 'payment_intent' }),
      event('payment_intent.succeeded', {}, { id: 'ch_notanevent' }), event('payment_intent.succeeded', {}, { created: 'now' }),
      event('refund.failed', { metadata: { djl_booking_id: 'x' } })]) {
      assert.equal(parse(body), null, JSON.stringify(body).slice(0, 90));
    }
    assert.equal(parse(event('payment_intent.succeeded', {}), 'live'), null);
    for (const raw of ['not json', '', 'null', '[]', Buffer.from('{')]) assert.equal(parseStripeWebhook(raw, { mode: 'sandbox' }), null);
  });

  test('the adapter verifies the signature first, then parses with its own mode', () => {
    const stripe = adapter();
    const raw = JSON.stringify(event('refund.failed', { id: 're_synthetic', object: 'refund' }));
    assert.equal(stripe.verifyWebhook(raw, { 'stripe-signature': stripeSignatureHeader(webhookSecret, raw) }), true);
    assert.deepEqual(stripe.parseWebhook(raw), { id: 'evt_1SyntheticEvent00000001', bookingId, kind: 'refund_updated', occurredAt });
  });
});

// Client card entry (web Payment Element, mobile CardField): the 3-D Secure step-up hands the PaymentIntent's
// client_secret to the payer's client, which completes it with handleNextAction and resubmits the same booking.
describe('3-D Secure step-up for the client SDKs', () => {
  const secretShape = /^pi_[A-Za-z0-9]+_secret_[A-Za-z0-9]+$/;

  test('action_required carries the intent client_secret; no other status does', async () => {
    const stripe = adapter();
    const request = authorizeRequest({ paymentMethodRef: 'pm_fake_3ds' });
    const pending = await stripe.authorize(request);
    assert.equal(pending.status, 'action_required');
    assert.match(pending.clientSecret, secretShape);
    assert.equal(pending.clientSecret, fake.state.intents.get(pending.providerRef).client_secret);
    const held = await stripe.authorize(authorizeRequest());
    assert.equal(held.status, 'authorized');
    assert.equal(Object.hasOwn(held, 'clientSecret'), false);
    fake.completeAction(pending.providerRef);
    const resumed = await stripe.authorize(request);
    assert.equal(resumed.status, 'authorized');
    assert.equal(Object.hasOwn(resumed, 'clientSecret'), false);
    // Lookups never hand the secret out.
    assert.equal(Object.hasOwn(await stripe.lookup({ bookingId: request.bookingId }), 'clientSecret'), false);
  });

  test('a malformed client_secret is never passed on', async () => {
    const stripe = adapter();
    const request = authorizeRequest({ paymentMethodRef: 'pm_fake_3ds' });
    fake.failNext(entry => entry.method === 'POST' && entry.path === '/v1/payment_intents', {
      status: 200, body: { id: 'pi_fakeodd', object: 'payment_intent', amount: request.amountMinor, currency: 'cad', status: 'requires_action',
        client_secret: 'not a secret', metadata: { djl_booking_id: request.bookingId } } });
    const pending = await stripe.authorize(request);
    assert.equal(pending.status, 'action_required');
    assert.equal(Object.hasOwn(pending, 'clientSecret'), false);
  });

  test('a ConfirmationToken already used by this booking\'s own intent verifies again; one used elsewhere does not', async () => {
    const stripe = adapter();
    const token = 'ctoken_fake_3ds_' + randomBytes(6).toString('hex');
    const request = authorizeRequest({ paymentMethodRef: token });
    const check = bookingId => stripe.verifyPaymentMethod({ paymentMethodRef: token, bookingId, amountMinor: request.amountMinor, currency: 'CAD' });
    assert.deepEqual(await check(request.bookingId), { status: 'usable' });
    const pending = await stripe.authorize(request);
    assert.equal(pending.status, 'action_required');
    fake.completeAction(pending.providerRef);
    // The resubmitted booking: the token now names this booking's intent.
    assert.deepEqual(await check(request.bookingId), { status: 'usable' });
    assert.equal((await rejection(check(randomUUID()))).providerCode, 'TOKEN_USED');
    const created = fake.state.intents.size;
    const resumed = await stripe.authorize(request);
    assert.deepEqual([resumed.status, resumed.providerRef, fake.state.intents.size], ['authorized', pending.providerRef, created]);
  });
});

describe('publishable key (client checkout)', () => {
  const entry = LIVE_PROVIDERS.payments.stripe;
  const problems = (mode, key) => credentialProblems({ port: 'payments', mode, entry,
    settings: { DJL_STRIPE_SECRET_KEY: mode === 'live' ? 'sk_live_x' : 'sk_test_x', DJL_STRIPE_PUBLISHABLE_KEY: key }, selector: 'DJL_PAYMENT_MODE' })
    .map(problem => problem.variable);

  test('DJL_STRIPE_PUBLISHABLE_KEY is a required, non-secret setting guarded by the same mode check (pk_test_ / pk_live_)', () => {
    assert.ok(entry.variables.includes('DJL_STRIPE_PUBLISHABLE_KEY'));
    assert.ok(!entry.secrets.includes('DJL_STRIPE_PUBLISHABLE_KEY'));
    const variable = API_VARIABLES.find(item => item.name === 'DJL_STRIPE_PUBLISHABLE_KEY');
    assert.ok(variable && !variable.secret && variable.production === 'optional');
    assert.deepEqual([problems('sandbox', 'pk_test_x'), problems('live', 'pk_live_x')], [[], []]);
    assert.deepEqual([problems('sandbox', 'pk_live_x'), problems('live', 'pk_test_x')], [['DJL_STRIPE_PUBLISHABLE_KEY'], ['DJL_STRIPE_PUBLISHABLE_KEY']]);
    for (const bad of ['sk_test_x', 'pk_x', 'whsec_x', 'pk_test_']) {
      assert.deepEqual(problems('sandbox', bad), ['DJL_STRIPE_PUBLISHABLE_KEY'], bad);
    }
    // The secret key keeps its own guard.
    assert.deepEqual(credentialProblems({ port: 'payments', mode: 'sandbox', entry, selector: 'DJL_PAYMENT_MODE',
      settings: { DJL_STRIPE_SECRET_KEY: 'sk_live_x', DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' } }).map(problem => problem.variable), ['DJL_STRIPE_SECRET_KEY']);
  });
});
