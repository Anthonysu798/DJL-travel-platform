// The PaymentProvider contract against the stripe adapter, resolved through the provider registry, talking plain
// HTTP to a local fake that serves synthetic Stripe objects (stripe-fake.mjs). No network, no Stripe account.
import { randomBytes, randomUUID } from 'node:crypto';
import { after } from 'node:test';
import { paymentsProvider } from '../../../services/api/src/integrations/registry.mjs';
import { STRIPE_API_VERSION } from '../../../services/api/src/integrations/payments/stripe.mjs';
import { describePaymentProvider } from './payment-provider.contract.mjs';
import { startFakeStripe, stripeSignatureHeader } from './stripe-fake.mjs';

// Synthetic credentials shaped like Stripe's (sk_test_ and whsec_ prefixes); they authenticate only to the fake.
const secretKey = 'sk_test_' + randomBytes(18).toString('hex');
const webhookSecret = 'whsec_' + randomBytes(24).toString('base64url');
const fake = await startFakeStripe({ secretKey, apiVersion: STRIPE_API_VERSION });
after(() => fake.close());

// Sandbox mode: a registered payment provider in the local environment, with test credentials (the registry checks them).
const config = { environment: 'local', providers: { payments: 'stripe' },
  providerSettings: { payments: { DJL_STRIPE_SECRET_KEY: secretKey, DJL_STRIPE_WEBHOOK_SECRET: webhookSecret, DJL_STRIPE_PUBLISHABLE_KEY: 'pk_test_x' } } };

describePaymentProvider('stripe (registry, fake Stripe API over local HTTP)', () => ({
  adapter: paymentsProvider(config, { fetch: fake.fetch, baseUrl: fake.baseUrl }),
  controls: { setAvailable: fake.setAvailable },
}), {
  currency: 'CAD',
  otherCurrency: 'USD',
  newId: () => randomUUID(),
  now: () => new Date(),
  // Online card authorizations are held for 7 days on most networks; capture_before on the charge is authoritative.
  // https://docs.stripe.com/payments/place-a-hold-on-a-payment-method
  authorizationLifetimeMs: 7 * 24 * 3600_000,
  usableMethodRef: 'pm_fake_visa',
  declineMethodRef: 'pm_fake_decline',
  actionRequiredMethodRef: 'pm_fake_3ds',
  unknownMethodRef: 'pm_fake_unknown',
  requiresMethodRef: true,
  verifyReadsMethodOnly: true,
  signWebhook: raw => ({ 'stripe-signature': stripeSignatureHeader(webhookSecret, raw) }),
  secrets: [secretKey, webhookSecret],
});
