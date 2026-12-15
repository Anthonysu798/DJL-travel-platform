// The TravelSupplier contract against the Duffel adapter, with a local fake Duffel API (duffel-fake-server.mjs) that
// serves synthetic responses shaped from Duffel's documentation. Runs on every `node --test tests/contract/ports`;
// no network, no real token. The live run against Duffel test mode is wired in live-adapters.test.mjs.
import { randomBytes, randomUUID } from 'node:crypto';
import { after } from 'node:test';
import { travelProvider } from '../../../services/api/src/integrations/registry.mjs';
import { flightOfferId, stayOfferId } from '../../../services/api/src/integrations/travel/duffel.mjs';
import { signDuffelWebhook, startFakeDuffel, syntheticDuffelToken, syntheticOrder } from './duffel-fake-server.mjs';
import { describeTravelSupplier } from './travel-supplier.contract.mjs';

const DAY = 86_400_000;
const token = syntheticDuffelToken();
const webhookSecret = randomBytes(24).toString('base64');
const secrets = [token, webhookSecret];

const flightServer = await startFakeDuffel({ token });
const hotelServer = await startFakeDuffel({ token });
after(() => Promise.all([flightServer.close(), hotelServer.close()]));

// Built through the registry in sandbox mode (environment local), as the API builds it; only fetch is the fake's.
const adapterFor = server => () => ({
  adapter: travelProvider({ environment: 'local', providers: { travel: 'duffel' }, providerSettings: { travel: {
    DJL_DUFFEL_BASE_URL: server.origin, DJL_DUFFEL_ACCESS_TOKEN: token, DJL_DUFFEL_WEBHOOK_SECRET: webhookSecret, DJL_DUFFEL_STAYS: 'on' } } }, { fetch: server.fetch }),
  controls: { setAvailable: server.setAvailable },
});

const flightCriteria = server => ({ origin: 'YYZ', destination: 'BZE', departureDate: server.dates.departure, returnDate: server.dates.back, passengers: 1 });
// The public offer ids the adapter issues for the fake's Duffel ids (lower case, <kind>-<reference>).
const flight = offerId => flightOfferId(offerId);
const stay = (searchResultId, rateId) => stayOfferId(searchResultId, rateId);
const hotelCriteria = server => ({ checkIn: server.dates.checkIn, checkOut: server.dates.checkOut, guests: 2, latitude: 17.25, longitude: -88.76 });

// Both kinds; a lost response on a flight order is reconciled by lookup.
describeTravelSupplier('duffel (fake Duffel API, flights and stays)', adapterFor(flightServer), {
  kinds: { flight: { criteria: flightCriteria(flightServer) }, hotel: { criteria: hotelCriteria(flightServer) } },
  unsupportedKinds: ['car', 'boat'],
  newBookingId: () => randomUUID(),
  order: syntheticOrder,
  ambiguous: { offerRef: flight('off_0000Lost'), criteria: flightCriteria(flightServer) },
  rejected: { offerRef: flight('off_0000Rejected'), criteria: flightCriteria(flightServer) },
  signWebhook: raw => signDuffelWebhook(webhookSecret, raw),
  signWebhookAt: (raw, at) => signDuffelWebhook(webhookSecret, raw, at),
  secrets,
});

// Stays first, searched by destination name (Places suggestions); a lost booking response is reconciled by lookup and
// the cancellation quote follows the rate's timeline at context.now.
const now = Date.now();
describeTravelSupplier('duffel stays (fake Duffel API)', adapterFor(hotelServer), {
  kinds: { hotel: { criteria: { checkIn: hotelServer.dates.checkIn, checkOut: hotelServer.dates.checkOut, guests: 2, destination: 'Belize City' } } },
  unsupportedKinds: ['car'],
  newBookingId: () => randomUUID(),
  order: syntheticOrder,
  ambiguous: { offerRef: stay('srr_0000Gamma', 'rat_0000Lost'), criteria: hotelCriteria(hotelServer) },
  rejected: { offerRef: stay('srr_0000Gamma', 'rat_0000Rejected'), criteria: hotelCriteria(hotelServer) },
  // Full refund until day 20, half until day 40.
  tieredCancellation: { offerRef: stay('srr_0000Alpha', 'rat_0000Tiered'), criteria: hotelCriteria(hotelServer),
    early: new Date(now + 10 * DAY), late: new Date(now + 30 * DAY) },
  signWebhook: raw => signDuffelWebhook(webhookSecret, raw),
  signWebhookAt: (raw, at) => signDuffelWebhook(webhookSecret, raw, at),
  secrets,
});
