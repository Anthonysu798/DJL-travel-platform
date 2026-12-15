// Runs the reusable port contracts against the synthetic adapters, resolved through the provider
// registry exactly as the API will resolve them in local mode.
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { test } from 'node:test';
import { assertPort } from '../../../services/api/src/integrations/ports.mjs';
import { paymentsProvider, travelProvider } from '../../../services/api/src/integrations/registry.mjs';
import { mockWebhookSignature } from '../../../services/api/src/integrations/payments/mock-signature.mjs';
import { memoryPool } from './memory-pool.mjs';
import { describePaymentProvider } from './payment-provider.contract.mjs';
import { describeTravelSupplier } from './travel-supplier.contract.mjs';

const webhookSecret = randomBytes(32);
const config = { environment: 'local', providers: { travel: 'mock', payments: 'mock' }, webhookSecret };
const secrets = [webhookSecret.toString('hex'), webhookSecret.toString('base64')];
const hotelCriteria = { destination: 'Belize City', checkIn: '2027-02-06', checkOut: '2027-02-09', guests: 2 };
const flightCriteria = { origin: 'YYZ', destination: 'BZE', departureDate: '2027-02-07' };
const carCriteria = { pickup: 'YYZ', dropoff: 'YUL', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24' };

describeTravelSupplier('mock (registry, local mode)', () => {
  const db = memoryPool();
  return { adapter: travelProvider(config, { db }), controls: { setAvailable: available => db.setAvailable('travel', available) } };
}, {
  kinds: { hotel: { criteria: hotelCriteria }, flight: { criteria: flightCriteria }, car: { criteria: carCriteria } },
  unsupportedKinds: ['boat', 'train'],
  newBookingId: () => randomUUID(),
  ambiguous: { offerRef: 'hotel-timeout', criteria: hotelCriteria },
  rejected: { offerRef: 'hotel-unavailable', criteria: hotelCriteria },
  signWebhook: raw => ({ 'x-mock-signature': mockWebhookSignature(webhookSecret, 'travel', raw) }),
  secrets,
});

// Car scenarios through the same harness: a lost response reconciles and a supplier refusal is definitive.
describeTravelSupplier('mock car scenarios (registry, local mode)', () => {
  const db = memoryPool();
  return { adapter: travelProvider(config, { db }), controls: { setAvailable: available => db.setAvailable('travel', available) } };
}, {
  kinds: { car: { criteria: carCriteria } },
  unsupportedKinds: ['boat'],
  newBookingId: () => randomUUID(),
  ambiguous: { offerRef: 'car-timeout', criteria: carCriteria },
  rejected: { offerRef: 'car-unavailable', criteria: carCriteria },
  // Free until a day before pickup (2027-02-06 10:00 Toronto), then a late fee until pickup.
  tieredCancellation: { offerRef: 'car-refundable', criteria: carCriteria, early: new Date('2027-01-10T12:00:00Z'),
    late: new Date('2027-02-05T16:00:00Z') },
  signWebhook: raw => ({ 'x-mock-signature': mockWebhookSignature(webhookSecret, 'travel', raw) }),
  secrets,
});

const clock = new Date('2027-02-01T12:00:00Z');
describePaymentProvider('mock (registry, local mode)', () => {
  const db = memoryPool();
  return { adapter: paymentsProvider(config, { db }), controls: { setAvailable: available => db.setAvailable('payments', available) } };
}, {
  currency: 'USD',
  otherCurrency: 'CAD',
  newId: () => randomUUID(),
  now: () => clock,
  authorizationLifetimeMs: 20 * 60_000,
  declineMethodRef: 'tok_mock_decline',
  actionRequiredMethodRef: 'tok_mock_step_up',
  usableMethodRef: 'tok_mock_success',
  unknownMethodRef: 'tok_mock_unknown',
  requiresMethodRef: true,
  signWebhook: raw => ({ 'x-mock-signature': mockWebhookSignature(webhookSecret, 'payment', raw) }),
  secrets,
});

test('PaymentProvider.verifyPaymentMethod is optional for registration and must be a function when present', () => {
  const adapter = paymentsProvider(config, { db: memoryPool() });
  const { verifyPaymentMethod, ...without } = adapter;
  assert.equal(typeof verifyPaymentMethod, 'function');
  assert.equal(assertPort('PaymentProvider', without), without);
  assert.throws(() => assertPort('PaymentProvider', { ...without, verifyPaymentMethod: 'yes' }), /verifyPaymentMethod must be a function/);
});
