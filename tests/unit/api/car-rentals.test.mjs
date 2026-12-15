import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cancellationTerms, getOffer, reprice, searchOffers } from '../../../services/api/src/integrations/travel/mock.mjs';
import {
  car, carPrice, driverAgeBand, rentalDaysBetween, rentalPlan,
} from '../../../services/api/src/integrations/travel/kinds/car.mjs';
import { rentalLocations } from '../../../services/api/src/integrations/travel/shared/rental-locations.mjs';
import { wallTime } from '../../../services/api/src/integrations/travel/shared/time.mjs';
import { catalogPage } from '../../../services/api/src/modules/catalog/page.mjs';
import { assertOfferNotStarted, catalogQuery, offerQuery, quoteBody } from '../../../services/api/src/validation/requests.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const trip = (overrides = {}) => ({
  pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', ...overrides,
});
const ids = items => items.map(offer => offer.id);
const fails = (run, code, field, message) => assert.throws(run, error =>
  error.code === code && error.status === 400 && (field === undefined || error.details?.field === field) &&
  (message === undefined || message.test(error.message)), `${code} ${field ?? ''}`);

test('locations: eight counters with label, zone, country and 07:00-23:00 hours', () => {
  assert.deepEqual(Object.keys(rentalLocations), ['YYZ', 'YVR', 'YYC', 'YUL', 'BZE', 'JFK', 'MIA', 'LHR']);
  for (const location of Object.values(rentalLocations)) {
    assert.ok(location.label && location.zone.includes('/') && /^[A-Z]{2}$/.test(location.country));
    assert.deepEqual(location.counterHours, { open: '07:00', close: '23:00' });
  }
});

test('pricing: base x days plus pickup-country tax; the deposit is never part of the online total', () => {
  const offer = getOffer('car-refundable', trip());
  assert.equal(offer.kind, 'car');
  assert.equal(offer.title, 'Kia Rio or similar');
  assert.equal(offer.subtitle, 'Maple Drive · Toronto Pearson Airport');
  assert.deepEqual([offer.details.baseMinor, offer.details.feeMinor, offer.details.taxMinor, offer.totalMinor], [11700, 0, 1521, 13221]);
  assert.equal(offer.baseMinor + offer.taxMinor, offer.totalMinor);
  assert.equal(offer.propertyFeeMinor, 0);
  assert.equal(offer.unitMinor, 3900);
  assert.equal(offer.refundable, true);
  assert.deepEqual([offer.details.depositMinor, offer.details.depositCurrency], [20000, 'CAD']);
  assert.match(offer.terms, /deposit is held at the counter and is not charged online/);
  const premium = getOffer('car-premium', trip({ pickup: 'LHR', dropoffDate: '2027-02-07' }));
  assert.deepEqual([premium.details.rentalDays, premium.totalMinor, premium.details.taxMinor], [1, 11880, 1980]);
  assert.deepEqual([premium.details.mileage, premium.details.includedKm, premium.details.extraKmMinor], ['limited', 200, 35]);
  assert.deepEqual([premium.details.depositMinor, premium.details.depositCurrency], [50000, 'GBP']);
  assert.equal(getOffer('car-suv', trip({ pickup: 'JFK', dropoffDate: '2027-02-08' })).totalMinor, 13800 + 1242);
});

test('young-driver fee is 2500 per day for 21_24; the one-way fee is 7500; both are taxed and charged online', () => {
  const young = getOffer('car-refundable', trip({ driverAge: '21_24' })).details;
  assert.deepEqual([young.youngDriverFeeMinor, young.oneWayFeeMinor, young.feeMinor, young.taxMinor], [7500, 0, 7500, 2496]);
  assert.equal(getOffer('car-refundable', trip({ driverAge: '21_24' })).totalMinor, 21696);
  const oneWay = getOffer('car-refundable', trip({ dropoff: 'YUL' }));
  assert.deepEqual([oneWay.details.oneWayFeeMinor, oneWay.details.youngDriverFeeMinor, oneWay.totalMinor], [7500, 0, 21696]);
  assert.equal(oneWay.details.dropoffLabel, 'Montréal-Trudeau Airport');
  const both = getOffer('car-refundable', trip({ dropoff: 'yul', driverAge: '21_24' }));
  assert.deepEqual([both.details.feeMinor, both.totalMinor], [15000, 30171]);
  const senior = getOffer('car-refundable', trip({ driverAge: '70_plus' })).details;
  assert.deepEqual([senior.driverAgeBand, senior.youngDriverFeeMinor, senior.drivers], ['70_plus', 0, 1]);
  assert.deepEqual(carPrice({ dailyRate: 1000 }, { rentalDays: 2, driverAge: '21_24', pickup: 'MIA', dropoff: 'JFK' }),
    { baseMinor: 2000, youngDriverFeeMinor: 5000, oneWayFeeMinor: 7500, feeMinor: 12500, taxMinor: 1305, totalMinor: 15805 });
});

test('age bands: 25_69 by default; under 21 and anything unknown are DRIVER_AGE_UNSUPPORTED', () => {
  assert.equal(driverAgeBand(undefined), '25_69');
  assert.equal(driverAgeBand(''), '25_69');
  assert.equal(driverAgeBand(' 21_24 '), '21_24');
  for (const value of ['under_21', '18_20', '20', 'adult', 25, ['21_24']]) {
    fails(() => driverAgeBand(value), 'DRIVER_AGE_UNSUPPORTED', 'driverAge');
    fails(() => getOffer('car-refundable', trip({ driverAge: value })), 'DRIVER_AGE_UNSUPPORTED', 'driverAge');
  }
  fails(() => catalogQuery('car', trip({ driverAge: 'under_21' }), now), 'DRIVER_AGE_UNSUPPORTED', 'driverAge');
});

test('rental length: per started 24 hours, 1 to 30 days, measured in elapsed time across zones and DST', () => {
  const days = overrides => rentalPlan(trip(overrides)).rentalDays;
  assert.equal(days({}), 3);
  assert.equal(days({ dropoffTime: '10:01' }), 4);
  assert.equal(days({ dropoffDate: '2027-02-06', dropoffTime: '10:01' }), 1);
  assert.equal(days({ dropoffDate: '2027-03-08' }), 30);
  fails(() => rentalPlan(trip({ dropoffDate: '2027-03-08', dropoffTime: '10:01' })), 'INVALID_DATES', 'dropoffDate', /1 to 30 days/);
  fails(() => rentalPlan(trip({ dropoffDate: '2027-02-06' })), 'INVALID_DATES', 'dropoffDate', /after pick-up/);
  fails(() => rentalPlan(trip({ dropoffDate: '2027-02-05' })), 'INVALID_DATES', 'dropoffDate', /after pick-up/);
  // Toronto springs forward on 2027-03-14: 10:00 to 10:00 the next day is 23 elapsed hours.
  assert.equal(days({ pickupDate: '2027-03-13', dropoffDate: '2027-03-14', dropoffTime: '11:00' }), 1);
  assert.equal(days({ pickupDate: '2027-03-13', dropoffDate: '2027-03-14', dropoffTime: '11:01' }), 2);
  // Vancouver to Toronto: each end is read in its own zone (10:00 PT, then 14:00 ET the next day is 25 or
  // 26 elapsed hours, depending on whether the installed tzdata keeps BC on permanent daylight time).
  const crossZone = rentalPlan(trip({ pickup: 'YVR', dropoff: 'YYZ', dropoffDate: '2027-02-07', dropoffTime: '14:00' }));
  assert.equal(crossZone.rentalDays, 2);
  assert.equal(wallTime(crossZone.pickupAt, 'America/Vancouver'), '2027-02-06T10:00:00');
  assert.equal(wallTime(crossZone.dropoffAt, 'America/Toronto'), '2027-02-07T14:00:00');
  assert.equal(rentalDaysBetween(new Date(0), new Date(72 * 3_600_000)), 3);
  fails(() => rentalPlan(trip({ dropoffDate: '2027-03-14', dropoffTime: '02:30' })), 'INVALID_DATES', 'dropoffTime', /clock change/);
});

test('counter hours: pickup must start between 07:00 and 23:00 local; drop-off may be after hours', () => {
  fails(() => rentalPlan(trip({ pickupTime: '06:59' })), 'OUTSIDE_COUNTER_HOURS', 'pickupTime', /07:00–23:00/);
  fails(() => rentalPlan(trip({ pickupTime: '23:01' })), 'OUTSIDE_COUNTER_HOURS', 'pickupTime');
  fails(() => catalogQuery('car', trip({ pickupTime: '00:30', dropoffTime: '00:30' }), now), 'OUTSIDE_COUNTER_HOURS', 'pickupTime');
  assert.equal(rentalPlan(trip({ pickupTime: '07:00' })).pickupLocal, '2027-02-06T07:00:00');
  assert.equal(rentalPlan(trip({ pickupTime: '23:00', dropoffTime: '02:00' })).dropoffLocal, '2027-02-09T02:00:00');
  for (const pickupTime of ['7:00', '24:00', '10:60', '10:00:00', 'noon']) fails(() => rentalPlan(trip({ pickupTime })), 'INVALID_DATES', 'pickupTime');
});

test('routes: supported counters only, drop-off defaults to pickup and must stay in the same country', () => {
  assert.equal(rentalPlan(trip()).dropoff, 'YYZ');
  assert.equal(rentalPlan(trip({ pickup: 'mia', dropoff: 'JFK' })).dropoff, 'JFK');
  fails(() => rentalPlan(trip({ dropoff: 'JFK' })), 'INVALID_ROUTE', 'dropoff', /same country/);
  fails(() => rentalPlan(trip({ pickup: 'LHR', dropoff: 'YYZ' })), 'INVALID_ROUTE', 'dropoff');
  fails(() => rentalPlan(trip({ pickup: 'CDG' })), 'INVALID_ROUTE', 'pickup');
  fails(() => rentalPlan(trip({ pickup: 'YYZZ' })), 'INVALID_ROUTE', 'pickup');
  fails(() => rentalPlan(trip({ dropoff: 'HND' })), 'INVALID_ROUTE', 'dropoff');
  fails(() => rentalPlan({ pickupDate: '2027-02-06' }, { required: true }), 'INVALID_ROUTE', 'pickup');
});

test('search: GET /v1/cars requires the full request and a pickup still in the future', () => {
  catalogQuery('car', trip(), now);
  fails(() => catalogQuery('car', {}, now), 'INVALID_ROUTE', 'pickup');
  for (const field of ['pickupDate', 'pickupTime', 'dropoffDate', 'dropoffTime']) {
    const query = trip();
    delete query[field];
    fails(() => catalogQuery('car', query, now), 'INVALID_DATES', field);
  }
  // 07:00 in Toronto is exactly 12:00Z: not in the future. 08:00 is.
  const today = { pickupDate: '2026-12-07', dropoffDate: '2026-12-08' };
  fails(() => catalogQuery('car', trip({ ...today, pickupTime: '07:00' }), now), 'INVALID_DATES', 'pickupDate', /future/);
  catalogQuery('car', trip({ ...today, pickupTime: '08:00' }), now);
  fails(() => catalogQuery('car', trip({ pickupDate: '2026-12-01' }), now), 'INVALID_DATES', 'pickupDate');
  fails(() => catalogQuery('car', trip({ dropoffDate: '2027-03-09' }), now), 'INVALID_DATES', 'dropoffDate', /1 to 30 days/);
  fails(() => catalogQuery('car', trip({ dropoffDate: '2027-03-12' }), now), 'INVALID_DATES', 'dropoffDate', /1 to 30 days/);
  fails(() => catalogQuery('car', trip({ vehicleClass: 'tank' }), now), 'INVALID_QUERY', 'vehicleClass');
  fails(() => catalogQuery('car', trip({ transmission: 'cvt' }), now), 'INVALID_QUERY', 'transmission');
  fails(() => catalogQuery('car', trip({ supplier: 'acme' }), now), 'INVALID_QUERY', 'supplier');
  fails(() => catalogQuery('car', trip({ seats: '1' }), now), 'INVALID_QUERY', 'seats');
  fails(() => catalogQuery('car', trip({ sort: 'rating' }), now), 'INVALID_QUERY', 'sort');
  assert.equal(catalogQuery('car', trip({ sort: 'price_desc', vehicleClass: 'SUV' }), now).sort, 'price_desc');
});

test('filters and sort: class, transmission, supplier, seats, free cancellation; price ascending and descending', () => {
  const page = query => ids(catalogPage('car', { ...trip(), limit: '50', ...query }).items);
  assert.equal(page({}).length, car.fixtures.length);
  assert.deepEqual(page({}).slice(0, 2), ['car-refundable', 'car-nonrefundable']);
  assert.deepEqual(page({ vehicleClass: 'midsize' }), ['car-reprice', 'car-risk-hold', 'car-electric-midsize']);
  assert.deepEqual(page({ transmission: 'manual' }), ['car-manual-compact']);
  assert.deepEqual(page({ seats: '7' }), ['car-minivan']);
  assert.ok(page({ supplier: 'harbour' }).every(id => getOffer(id, trip()).details.supplier === 'Harbour Car Hire'));
  const refundable = page({ refundable: 'true' });
  assert.ok(!refundable.includes('car-nonrefundable') && !refundable.includes('car-manual-compact'));
  const ascending = catalogPage('car', { ...trip(), sort: 'price', limit: '50' }).items.map(offer => offer.totalMinor);
  assert.deepEqual(ascending, [...ascending].sort((first, second) => first - second));
  assert.deepEqual(page({ sort: 'price_desc' })[0], 'car-premium');
  assert.deepEqual(page({ sort: 'price' })[0], 'car-unavailable');
});

test('search, offer detail and reprice agree for identical inputs', () => {
  const query = trip({ dropoff: 'YUL', driverAge: '21_24' });
  for (const listed of searchOffers('car', query)) {
    const detail = getOffer(listed.id, query);
    assert.deepEqual(detail, listed, listed.id);
    const { details } = detail;
    assert.equal(details.baseMinor + details.feeMinor + details.taxMinor, detail.totalMinor, listed.id);
    if (!['car-reprice', 'car-sold-out'].includes(listed.id)) assert.deepEqual(reprice(detail), detail);
  }
});

test('scenarios: rate change adds 1200 to the base, sold out uses the vehicle message, prepaid cannot cancel', () => {
  const offer = getOffer('car-reprice', trip());
  const changed = reprice(offer);
  assert.equal(changed.totalMinor, offer.totalMinor + 1200);
  assert.equal(changed.details.baseMinor, offer.details.baseMinor + 1200);
  assert.equal(changed.details.baseMinor + changed.details.feeMinor + changed.details.taxMinor, changed.totalMinor);
  assert.throws(() => reprice(getOffer('car-sold-out', trip())), { code: 'SOLD_OUT', status: 409, message: 'This vehicle class is no longer available.' });
  const prepaid = getOffer('car-nonrefundable', trip());
  assert.deepEqual(prepaid.capabilities, ['book', 'receipt']);
  assert.equal(prepaid.refundable, false);
  assert.equal(prepaid.details.cancellationDeadlineAt, undefined);
  assert.match(prepaid.terms, /prepaid rate is nonrefundable/);
  assert.throws(() => cancellationTerms(prepaid, now), { code: 'NOT_CANCELLABLE' });
  const expected = { 'car-timeout': 'accept_then_timeout', 'car-unavailable': 'provider_unavailable', 'car-risk-hold': 'risk_hold',
    'car-refund-outage': 'refund_processor_unavailable', 'car-sold-out': 'sold_out', 'car-reprice': 'rate_changes_then_expires' };
  for (const [id, scenario] of Object.entries(expected)) assert.equal(getOffer(id, trip()).scenario, scenario, id);
  assert.throws(() => getOffer('car-refundable', { ...trip(), quantity: 2 }), { code: 'INVALID_QUANTITY' });
  assert.equal(getOffer('car-refundable', { ...trip(), quantity: 1 }).details.drivers, 1);
});

test('cancellation: free until 24 elapsed hours before pickup in the pickup zone, then 1500 until pickup (DST-safe)', () => {
  // Toronto springs forward on 2027-03-14. Pickup 10:00 EDT is 14:00Z; 24 hours earlier is 09:00 EST.
  const offer = getOffer('car-refundable', trip({ pickupDate: '2027-03-14', dropoffDate: '2027-03-16' }));
  assert.equal(offer.details.cancellationDeadline, '2027-03-13T09:00:00');
  assert.equal(offer.details.cancellationTimeZone, 'America/Toronto');
  assert.equal(offer.details.cancellationDeadlineAt, '2027-03-13T14:00:00.000Z');
  assert.equal(offer.details.lateCancellationFeeMinor, 1500);
  const free = cancellationTerms(offer, new Date('2027-03-13T13:59:59Z'));
  assert.deepEqual([free.feeMinor, free.deadline.toISOString()], [0, '2027-03-13T14:00:00.000Z']);
  const late = cancellationTerms(offer, new Date('2027-03-13T14:00:00Z'));
  assert.deepEqual([late.feeMinor, late.deadline.toISOString()], [1500, '2027-03-14T14:00:00.000Z']);
  assert.equal(cancellationTerms(offer).feeMinor, 0);
  // London moves to BST on 2027-03-28: pickup 10:00 BST is 09:00Z, the free window ends 09:00 GMT the day before.
  const london = getOffer('car-suv', trip({ pickup: 'LHR', pickupDate: '2027-03-28', dropoffDate: '2027-03-30' }));
  assert.equal(london.details.cancellationDeadlineAt, '2027-03-27T09:00:00.000Z');
  assert.equal(london.details.cancellationDeadline, '2027-03-27T09:00:00');
  assert.equal(car.cancellationTerms({ pickupLocal: '2027-06-01T08:00:00', pickupZone: 'America/Belize' }).deadline.toISOString(), '2027-05-31T14:00:00.000Z');
});

test('offer detail browses defaults, but a chosen pickup must still be ahead in the pickup zone', () => {
  assert.equal(offerQuery('car-suv', {}, now).kind, 'car');
  // The browsing pick-up is today + 35 days at 10:00 in the pick-up zone (2026-12-07 in Toronto at 12:00Z).
  assert.equal(getOffer('car-suv', {}, { now }).details.pickupLocal, '2027-01-11T10:00:00');
  assert.throws(() => getOffer('car-suv', {}), TypeError, 'a browsing default never reads the wall clock');
  fails(() => offerQuery('car-suv', { pickup: 'YYZ', dropoff: 'MIA' }, now), 'INVALID_ROUTE', 'dropoff');
  const started = getOffer('car-suv', trip({ pickupDate: '2026-12-07', pickupTime: '07:00', dropoffDate: '2026-12-08' }));
  fails(() => assertOfferNotStarted(started, now), 'INVALID_DATES', 'pickupDate', /future/);
  assertOfferNotStarted(getOffer('car-suv', trip({ pickupDate: '2026-12-07', pickupTime: '08:00', dropoffDate: '2026-12-08' })), now);
});

test('quote body: car fields are required, validated by the car rules, and stand in for startDate/endDate', () => {
  const body = { offerId: 'car-refundable', ...trip(), dropoff: 'YUL', driverAge: '21_24' };
  assert.deepEqual(quoteBody(body, now), {
    offerId: 'car-refundable', startDate: '2027-02-06', endDate: '2027-02-09', pickup: 'YYZ', dropoff: 'YUL',
    pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00', driverAge: '21_24',
  });
  assert.equal(quoteBody({ ...body, startDate: '2027-02-06', endDate: '2027-02-09' }, now).startDate, '2027-02-06');
  const { pickupDate: _p, dropoffDate: _d, ...legacyDates } = body;
  assert.equal(quoteBody({ ...legacyDates, startDate: '2027-02-06', endDate: '2027-02-09' }, now).endDate, '2027-02-09');
  fails(() => quoteBody({ ...body, startDate: '2027-02-07' }, now), 'INVALID_DATES', 'startDate', /matching/);
  fails(() => quoteBody({ ...body, pickupDate: undefined }, now), 'INVALID_DATES', 'pickupDate');
  fails(() => quoteBody({ ...body, dropoffDate: undefined }, now), 'INVALID_DATES', 'dropoffDate');
  fails(() => quoteBody({ ...body, pickup: undefined }, now), 'INVALID_ROUTE', 'pickup');
  fails(() => quoteBody({ ...body, pickupTime: '' }, now), 'INVALID_DATES', 'pickupTime');
  fails(() => quoteBody({ ...body, dropoffTime: undefined }, now), 'INVALID_DATES', 'dropoffTime');
  fails(() => quoteBody({ ...body, pickupTime: '7am' }, now), 'INVALID_DATES', 'pickupTime');
  fails(() => quoteBody({ ...body, pickup: 'TORONTO' }, now), 'INVALID_ROUTE', 'pickup');
  fails(() => quoteBody({ ...body, driverAge: 'x'.repeat(17) }, now), 'DRIVER_AGE_UNSUPPORTED', 'driverAge');
  // Date errors name the field the client sent: pickupDate/dropoffDate, or startDate/endDate for a legacy body.
  fails(() => quoteBody({ ...body, pickupDate: '2026-12-01' }, now), 'INVALID_DATES', 'pickupDate', /not passed/);
  fails(() => quoteBody({ ...body, pickupDate: '2026-12-01', startDate: '2026-12-01' }, now), 'INVALID_DATES', 'pickupDate');
  fails(() => quoteBody({ ...legacyDates, startDate: '2026-12-01', endDate: '2026-12-04' }, now), 'INVALID_DATES', 'startDate');
  fails(() => quoteBody({ ...body, dropoffDate: '2027-03-12' }, now), 'INVALID_DATES', 'dropoffDate', /1 to 30 days/);
  fails(() => quoteBody({ ...legacyDates, startDate: '2027-02-06', endDate: '2027-03-12' }, now), 'INVALID_DATES', 'endDate');
  fails(() => quoteBody({ ...body, pickupDate: '2027-02-30' }, now), 'INVALID_DATES', 'pickupDate');
  fails(() => quoteBody({ ...body, licence: 'X1' }, now), 'INVALID_REQUEST');
  // Another kind's quote ignores car fields after bounding them.
  const hotel = quoteBody({ offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08', pickup: 'YYZ' }, now);
  assert.equal('pickup' in hotel, false);
  fails(() => quoteBody({ offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-08', pickup: 'x'.repeat(121) }, now), 'INVALID_REQUEST', 'pickup');
});

test('the 18-month booking horizon applies to car pickups in search, offer detail and quotes', () => {
  // Today in UTC-12 is 2026-12-07; 550 days ahead is 2028-06-09.
  const last = trip({ pickupDate: '2028-06-09', dropoffDate: '2028-06-12' });
  const beyond = trip({ pickupDate: '2028-06-10', dropoffDate: '2028-06-12' });
  catalogQuery('car', last, now);
  offerQuery('car-suv', last, now);
  fails(() => catalogQuery('car', beyond, now), 'INVALID_DATES', 'pickupDate', /18 months/);
  fails(() => offerQuery('car-suv', beyond, now), 'INVALID_DATES', 'pickupDate', /18 months/);
  const body = { offerId: 'car-refundable', ...last };
  assert.equal(quoteBody(body, now).startDate, '2028-06-09');
  fails(() => quoteBody({ ...body, ...beyond }, now), 'INVALID_DATES', 'pickupDate', /18 months/);
  // A return up to 31 days past the horizon is accepted with a pickup inside it; later is refused by its own field.
  fails(() => quoteBody({ ...body, dropoffDate: '2028-07-11' }, now), 'INVALID_DATES', 'dropoffDate');
});
