import { countDestination } from '../modules/discovery/feed.mjs';
import { setTimeout as delay } from 'node:timers/promises';
import { unavailable, ServiceError } from '../errors.mjs';
import { publishRates } from '../modules/rentals/service.mjs';
import { travelCapabilities } from '../config/travel-profile.mjs';
import { assertTravelWindow } from '../validation/dates.mjs';
import { invalid, strictFields } from '../validation/schema.mjs';
import { hasRentalLocation, rentalLocations } from '../integrations/travel/shared/rental-locations.mjs';
import { localInstant } from '../integrations/travel/shared/time.mjs';
import { getOffer, offerAt } from '../integrations/travel/catalog.mjs';
import { kindForCollection } from '../integrations/travel/kinds/index.mjs';
import { catalogPage, catalogPageOf } from '../modules/catalog/page.mjs';
import { domainProviders, externalTravel, providerCall } from '../modules/providers.mjs';
import { assertOfferNotStarted, catalogQuery, chosenStart, offerQuery } from '../validation/requests.mjs';

// A supplier offer is shown with the tier in force when the kind's terms can be read from its details, and as the
// supplier sent it otherwise (details.cancellation omitted, as when supplier terms are unavailable).
const shownAt = (offer, now) => {
  try {
    return offerAt(offer, now);
  } catch {
    return offer;
  }
};

const collectionPath = /^\/v1\/([a-z]{1,32})$/;
const offerPath = /^\/v1\/offers\/([a-z0-9-]{1,80})$/;

// GET /v1/{collection} for every registered kind, and GET /v1/offers/:id. Public, read-only. Offer details carry
// the cancellation tier in force at the request instant (details.cancellation).
//
// Query keys: unknown keys are tolerated and ignored on both routes (PM decision 33). Clients share one search
// state across kinds (a flight's cabin travels with a hotel search, an old link keeps a retired filter), so an
// unrecognised key is not an error. The query is still bounded: the handler refuses more than 32 parameters or a
// key or value over 200 characters with 400 INVALID_QUERY before this route runs (validation/query.mjs), and
// catalogQuery/offerQuery validate every key they do read.
//
// Mock mode browses the synthetic catalog, exactly as before. When the travel port runs a sandbox or live supplier,
// search and offer detail go through the selected adapter (travel.search, travel.getOffer); the platform's
// validation, filters, sort and paging are unchanged, and a kind the supplier does not declare fails closed with
// NOT_SUPPORTED.
export function catalogRoutes({ config, database, bookings }) {
  const external = externalTravel(config);
  let providers = bookings?.providers;
  const travel = () => (providers ??= domainProviders(config, database)).travel;
  return async function catalog({ method, path, query, now, request }) {
    if (method !== 'GET') return null;
    if (path === '/v1/car-rates') {
      if (!external || !travel().carRates) throw new ServiceError('NOT_SUPPORTED', 409, 'Car rates are unavailable.');
      strictFields(query, ['pickup','pickupDate','dropoffDate','age','residence'], {
        code: 'INVALID_QUERY', message: 'Return to the same counter at 10 am local time.',
      });
      const { pickup, pickupDate, dropoffDate, age, residence } = query;
      if ((!hasRentalLocation(pickup) && !(pickup === 'TEST' && config.environment === 'local')) ||
          !/^[A-Z]{2}$/.test(residence ?? '') || !/^\d{2}$/.test(age ?? '') || Number(age) < 21) {
        throw invalid('INVALID_QUERY', 'Choose a location, age and country of residence.');
      }
      const zone = rentalLocations[pickup]?.zone;
      assertTravelWindow({ start: pickupDate, end: dropoffDate, now, zone, maxSpanDays: 30, startField: 'pickupDate', endField: 'dropoffDate' });
      if (!dropoffDate || dropoffDate <= pickupDate) throw invalid('INVALID_DATES', 'Choose a later return date.');
      const pickupAt = zone ? localInstant(pickupDate+'T10:00:00', zone) : null;
      if (pickupAt && pickupAt <= now) throw invalid('INVALID_DATES', 'Choose a future pick-up at 10 am local time.', 'pickupDate');
      const items = await providerCall('travel', () => travel().carRates({ pickup, pickupDate, dropoffDate, age: Number(age), residence }));
      const { counterRentals } = travelCapabilities(config, travel());
      const rates = await publishRates(database,items,{pickup,pickupDate,dropoffDate,age:Number(age),residence},now,{counterRentals,pickupAt});
      return { status:200, body:{ items:rates, testLocation:pickup === 'TEST' } };
    }
    const collection = collectionPath.exec(path);
    // Count only genuine production searches, never curated internal fetches.
    if (request && config.discoveryEnabled && config.environment==='production' &&
        (path==='/v1/hotels'||path==='/v1/flights') && query.destination) {
      catalogQuery(path==='/v1/hotels'?'hotel':'flight',query,now);
      void countDestination(database,query,now).catch(()=>{});
    }
    const module = collection && kindForCollection(collection[1]);
    if (module && external) {
      const validated = catalogQuery(module.kind, query, now);
      const found = await providerCall('travel', () => travel().search(module.kind, validated, { now }));
      const page = catalogPageOf(module.kind, found, validated, { now });
      return { status: 200, body: { ...page, items: page.items.map(offer => shownAt(offer, now)) } };
    }
    const offer = offerPath.exec(path);
    if (offer && external) {
      const { kind, query: validated } = offerQuery(offer[1], query, now, { external });
      const result = await providerCall('travel', () => travel().getOffer(offer[1], validated, { now }));
      if (result?.kind !== kind) throw unavailable();
      if (chosenStart(kind, validated)) assertOfferNotStarted(result, now);
      return { status: 200, body: shownAt(result, now) };
    }
    if (module) {
      const validated = catalogQuery(module.kind, query, now);
      if (config.catalogDelayMs) await delay(config.catalogDelayMs);
      const page = catalogPage(module.kind, validated, { now });
      // Each result carries the cancellation tier in force now (details.cancellation).
      return { status: 200, body: { ...page, items: page.items.map(offer => offerAt(offer, now)) } };
    }
    if (offer) {
      const { kind, query: validated } = offerQuery(offer[1], query, now);
      const result = getOffer(offer[1], validated, { now });
      // Only a start the client chose is checked against the offer's local today; browsing defaults are not.
      if (chosenStart(kind, validated)) assertOfferNotStarted(result, now);
      return { status: 200, body: offerAt(result, now) };
    }
    return null;
  };
}
