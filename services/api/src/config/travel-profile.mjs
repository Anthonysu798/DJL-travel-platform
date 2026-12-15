import { paymentClientConfig } from '../modules/bookings/payment-methods.mjs';

// A test client can restrict itself to a known pair. This never selects a
// provider, changes the deployment, or authorizes a traveler.
export function testProfile(config) {
  if (config?.environment !== 'local') return 'unavailable';
  const { travel, payments } = config.providers ?? {};
  if (travel === 'mock' && payments === 'mock') return 'mock';
  if (travel === 'duffel' && payments === 'stripe' &&
      paymentClientConfig(config).provider === 'stripe') return 'sandbox';
  return 'unavailable';
}

export function travelCapabilities(config, adapter) {
  const profile = testProfile(config);
  const synthetic = profile === 'mock';
  const supplier = profile === 'sandbox';
  return Object.freeze({
    profile,
    flights: synthetic || (supplier && adapter?.kinds?.includes('flight') === true),
    stays: synthetic || (supplier && adapter?.kinds?.includes('hotel') === true),
    cars: synthetic,
    counterRentals: supplier && typeof adapter?.carRates === 'function' &&
      ['quote','reserve','lookup','cancel'].every(method => typeof adapter.rentals?.[method] === 'function'),
  });
}
