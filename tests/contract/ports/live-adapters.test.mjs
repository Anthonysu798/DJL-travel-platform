// Live adapter contract run. Skipped unless DJL_CONTRACT_LIVE names a registered live adapter and
// its sandbox credentials are configured. Never point this at production credentials.
//   DJL_CONTRACT_LIVE=travel:<id> or payments:<id>
//
// The adapter is built exactly as the API builds a sandbox adapter (live-selection.mjs sandboxContractAdapter): the
// provider's LIVE_PROVIDERS entry names its settings, they are read from the environment (NAME or NAME_FILE), refused
// unless they are test credentials, and handed to the factory by the registry with mode 'sandbox'.
//
// travel:duffel runs the TravelSupplier contract against Duffel test mode (https://duffel.com/docs/api/overview/test-mode):
//   DJL_CONTRACT_LIVE=travel:duffel DJL_DUFFEL_BASE_URL=https://api.duffel.com DJL_DUFFEL_ACCESS_TOKEN=<duffel_test_ token> \
//     node --test tests/contract/ports
// It searches Duffel Airways flights and Duffel test stays, creates real test-mode orders and bookings with synthetic
// travelers, and cancels them. DJL_DUFFEL_WEBHOOK_SECRET, when set, adds the webhook signature check.
//
// payments:stripe runs the PaymentProvider contract against a Stripe sandbox:
//   DJL_CONTRACT_LIVE=payments:stripe DJL_STRIPE_SECRET_KEY=<sk_test_ or rk_test_ key> node --test tests/contract/ports
// DJL_STRIPE_WEBHOOK_SECRET is optional here: webhook verification is local, so a synthetic whsec_ secret is used when
// it is unset. DJL_STRIPE_PUBLISHABLE_KEY (pk_test_) is optional too: the server adapter never uses it, so a placeholder
// that passes the sandbox guard stands in when it is unset.
import { randomBytes, randomUUID } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { LIVE_ADAPTERS } from '../../../services/api/src/integrations/registry.mjs';
import { STRIPE_API_BASE, STRIPE_API_VERSION } from '../../../services/api/src/integrations/payments/stripe.mjs';
import { signDuffelWebhook, syntheticOrder } from './duffel-fake-server.mjs';
import { sandboxContractAdapter } from './live-selection.mjs';
import { describePaymentProvider } from './payment-provider.contract.mjs';
import { stripeSignatureHeader } from './stripe-fake.mjs';
import { describeTravelSupplier } from './travel-supplier.contract.mjs';

const selection = process.env.DJL_CONTRACT_LIVE;

if (!selection) {
  test('live adapter contract', { skip: 'set DJL_CONTRACT_LIVE=travel:<id> or payments:<id> with sandbox credentials to run it' }, () => {});
} else {
  test('live adapter selection is registered', () => {
    const [port, id] = selection.split(':');
    assert.ok(['travel', 'payments'].includes(port), 'DJL_CONTRACT_LIVE must start with travel: or payments:');
    assert.ok(Object.hasOwn(LIVE_ADAPTERS[port], id ?? ''),
      'no live ' + port + ' adapter is registered under that id; add it to LIVE_ADAPTERS in services/api/src/integrations/registry.mjs');
  });
  if (selection === 'travel:duffel') describeDuffelSandbox();
  if (selection === 'payments:stripe') await describeStripeSandbox();
}

/** The sandbox adapter, or undefined after registering a failing test that names the variables (never values). */
function sandboxAdapter(env) {
  try {
    return sandboxContractAdapter(selection, env);
  } catch (error) {
    const names = (error?.variables ?? []).map(item => item.variable ?? item).join(', ');
    test(selection + ' sandbox credentials', () => assert.fail('the sandbox run needs test credentials: ' + (names || 'see the provider entry')));
    return undefined;
  }
}

function describeDuffelSandbox() {
  const adapter = sandboxAdapter(process.env);
  if (!adapter) return;
  const webhookSecret = process.env.DJL_DUFFEL_WEBHOOK_SECRET;
  const day = offset => new Date(Date.now() + offset * 86_400_000).toISOString().slice(0, 10);
  // Duffel Airways (owner ZZ) answers test-mode searches (https://duffel.com/docs/api/overview/test-mode).
  const flightCriteria = { origin: 'LHR', destination: 'JFK', departureDate: day(60), returnDate: day(67), passengers: 1 };
  // Coordinates of the documented stays examples (London, 5 km).
  const hotelCriteria = { checkIn: day(60), checkOut: day(62), guests: 1, latitude: 51.5071, longitude: -0.1416, radiusKm: 5 };
  describeTravelSupplier('duffel (Duffel test mode)', () => ({ adapter }), {
    // Hotels only when DJL_DUFFEL_STAYS=on (Duffel Stays access is granted separately); otherwise hotel must fail closed.
    kinds: adapter.kinds.includes('hotel')
      ? { flight: { criteria: flightCriteria }, hotel: { criteria: hotelCriteria } }
      : { flight: { criteria: flightCriteria } },
    unsupportedKinds: adapter.kinds.includes('hotel') ? ['car', 'boat'] : ['hotel', 'car', 'boat'],
    newBookingId: () => randomUUID(),
    order: syntheticOrder,
    ...(webhookSecret ? { signWebhook: raw => signDuffelWebhook(webhookSecret, raw), signWebhookAt: (raw, at) => signDuffelWebhook(webhookSecret, raw, at) } : {}),
    secrets: [process.env.DJL_DUFFEL_ACCESS_TOKEN, ...(webhookSecret ? [webhookSecret] : [])].filter(Boolean),
  });
}

// Stripe sandbox run. Test PaymentMethods from https://docs.stripe.com/testing: pm_card_visa (authorizes),
// pm_card_visa_chargeDeclined (card_declined), pm_card_authenticationRequired (3-D Secure on every transaction).
// verifyPaymentMethod retrieves a PaymentMethod, so the usable fixture is a real sandbox PaymentMethod created from
// the tok_visa test token; authorizations use pm_card_visa, which yields a fresh PaymentMethod on every use.
async function describeStripeSandbox() {
  const webhookSecret = process.env.DJL_STRIPE_WEBHOOK_SECRET || 'whsec_' + randomBytes(24).toString('base64url');
  const adapter = sandboxAdapter({ ...process.env, DJL_STRIPE_WEBHOOK_SECRET: webhookSecret, DJL_STRIPE_WEBHOOK_SECRET_FILE: undefined,
    DJL_STRIPE_PUBLISHABLE_KEY: process.env.DJL_STRIPE_PUBLISHABLE_KEY || 'pk_test_contract' });
  if (!adapter) return;
  // The key passed the sandbox guard above (sk_test_ or rk_test_) before it is used for the fixture request.
  // Read it as the adapter does: NAME, or the file NAME_FILE names (the local sandbox.env uses files).
  const keyFile = process.env.DJL_STRIPE_SECRET_KEY_FILE;
  const secretKey = process.env.DJL_STRIPE_SECRET_KEY || (keyFile ? readFileSync(keyFile, 'utf8').trim() : undefined);
  const response = await fetch(STRIPE_API_BASE + '/v1/payment_methods', {
    method: 'POST',
    headers: { authorization: 'Bearer ' + secretKey, 'stripe-version': STRIPE_API_VERSION, 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ type: 'card', 'card[token]': 'tok_visa' }),
  });
  const usable = response.ok ? (await response.json()).id : undefined;
  test('stripe sandbox fixture PaymentMethod was created', () => assert.ok(usable, 'POST /v1/payment_methods failed with status ' + response.status));
  describePaymentProvider('stripe (sandbox)', () => ({ adapter }), {
    currency: 'CAD',
    otherCurrency: 'USD',
    newId: () => randomUUID(),
    now: () => new Date(),
    authorizationLifetimeMs: 7 * 24 * 3600_000,
    usableMethodRef: usable,
    authorizeMethodRef: 'pm_card_visa',
    declineMethodRef: 'pm_card_visa_chargeDeclined',
    actionRequiredMethodRef: 'pm_card_authenticationRequired',
    unknownMethodRef: 'pm_djlcontract' + randomBytes(8).toString('hex'),
    requiresMethodRef: true,
    verifyReadsMethodOnly: true,
    signWebhook: raw => ({ 'stripe-signature': stripeSignatureHeader(webhookSecret, raw) }),
    secrets: [secretKey, webhookSecret],
  });
}
