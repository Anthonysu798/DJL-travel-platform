// PM decision 4: browsing defaults (offer detail and catalog values the query leaves out) are dated from the request
// clock (config.now, pinned by DJL_FIXED_CLOCK and here), today + 35 days in the pick-up, property or origin zone,
// never from fixed 2027-02-0x dates and never from the wall clock.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { getOffer, offerAt, searchOffers } from '../../../services/api/src/integrations/travel/catalog.mjs';
import { assertPickupAhead, rentalPlan } from '../../../services/api/src/integrations/travel/kinds/car.mjs';
import { rentalLocations } from '../../../services/api/src/integrations/travel/shared/rental-locations.mjs';
import { browseLeadDays, browseStartDate, localDate, localInstant } from '../../../services/api/src/integrations/travel/shared/time.mjs';
import { catalogPage } from '../../../services/api/src/modules/catalog/page.mjs';
import { assertOfferNotStarted, catalogQuery, offerQuery, quoteBody } from '../../../services/api/src/validation/requests.mjs';

const hourMs = 3_600_000;

test('the browse start date is today + 35 days in the given zone, switching exactly at local midnight', () => {
  assert.equal(browseLeadDays, 35);
  const noon = new Date('2026-12-07T12:00:00Z');
  assert.equal(browseStartDate(noon, 'America/Toronto'), '2027-01-11');
  // 03:00Z is still 2026-12-06 in Toronto but already 2026-12-07 in Tokyo.
  const early = new Date('2026-12-07T03:00:00Z');
  assert.equal(browseStartDate(early, 'America/Toronto'), '2027-01-10');
  assert.equal(browseStartDate(early, 'Asia/Tokyo'), '2027-01-11');
  // Toronto midnight (EST, UTC-5) is 05:00Z: one millisecond before it is still the previous day.
  const midnight = new Date('2026-12-08T05:00:00Z');
  assert.equal(browseStartDate(new Date(midnight.getTime() - 1), 'America/Toronto'), '2027-01-11');
  assert.equal(browseStartDate(midnight, 'America/Toronto'), '2027-01-12');
  // Across a month and year end, and from a DST day (2027-03-14 spring forward in Toronto).
  assert.equal(browseStartDate(new Date('2027-12-31T12:00:00Z'), 'America/Toronto'), '2028-02-04');
  assert.equal(browseStartDate(new Date('2027-03-14T12:00:00Z'), 'America/Toronto'), '2027-04-18');
  assert.equal(localDate(new Date('2027-03-14T06:59:59.999Z'), 'America/Toronto'), '2027-03-14');
});

test('a default never reads the wall clock: without a request clock it is a programming error', () => {
  for (const now of [undefined, null, '2026-12-07T12:00:00Z', new Date('nope'), Date.now()]) {
    assert.throws(() => browseStartDate(now, 'America/Toronto'), TypeError, String(now));
  }
  assert.throws(() => getOffer('hotel-refund', {}), TypeError);
  assert.throws(() => getOffer('flight-direct', {}), TypeError);
  assert.throws(() => getOffer('car-suv', {}), TypeError);
  assert.throws(() => searchOffers('hotel', {}), TypeError);
  // A caller that names its dates needs no clock (quotes always do).
  assert.equal(getOffer('hotel-refund', { startDate: '2027-02-06', endDate: '2027-02-07' }).details.startDate, '2027-02-06');
  assert.equal(getOffer('flight-direct', { startDate: '2027-02-07' }).details.startDate, '2027-02-07');
});

test('hotel defaults use the property zone, flight defaults the origin airport zone, car defaults the pick-up zone', () => {
  // 16:00Z: already 2026-12-08 in Tokyo (01:00), still 2026-12-07 in Vancouver (08:00) and Belize (10:00).
  const now = new Date('2026-12-07T16:00:00Z');
  const tokyo = getOffer('hotel-tokyo-garden', {}, { now });
  assert.deepEqual([tokyo.details.startDate, tokyo.details.endDate], ['2027-01-12', '2027-01-13']);
  assert.equal(getOffer('hotel-vancouver-coal-harbour', {}, { now }).details.startDate, '2027-01-11');
  assert.equal(getOffer('hotel-refund', {}, { now }).details.checkIn, '2027-01-11');
  const stays = Object.fromEntries(searchOffers('hotel', {}, { now }).map(offer => [offer.id, offer.details.startDate]));
  assert.equal(stays['hotel-tokyo-garden'], '2027-01-12');
  assert.equal(stays['hotel-london-southbank'], '2027-01-11');
  // Flights: the default departure is dated in the origin airport's zone; one-way, no return.
  assert.equal(getOffer('flight-direct', {}, { now }).details.startDate, '2027-01-11');
  const fromTokyo = getOffer('flight-premium', { origin: 'HND', destination: 'YVR' }, { now });
  assert.equal(fromTokyo.details.startDate, '2027-01-12');
  assert.equal(fromTokyo.details.endDate, undefined);
  // An unknown origin is still INVALID_ROUTE, not a date error.
  assert.throws(() => getOffer('flight-direct', { origin: 'ZZZ' }, { now }), { code: 'INVALID_ROUTE' });
  // Cars: 10:00 on today + 35 in the pick-up zone, three days, drop-off at the pick-up counter.
  const london = getOffer('car-suv', { pickup: 'LHR' }, { now });
  assert.deepEqual([london.details.pickupLocal, london.details.dropoffLocal, london.details.rentalDays],
    ['2027-01-11T10:00:00', '2027-01-14T10:00:00', 3]);
  const yyz = getOffer('car-suv', {}, { now });
  assert.deepEqual([yyz.details.pickup, yyz.details.pickupLocal, yyz.details.pickupZone], ['YYZ', '2027-01-11T10:00:00', 'America/Toronto']);
  // A chosen date wins over the default; a default never replaces a chosen value.
  assert.equal(getOffer('car-suv', { pickupDate: '2027-03-01', dropoffDate: '2027-03-02' }, { now }).details.pickupLocal, '2027-03-01T10:00:00');
});

test('a pinned clock in 2028 still returns bookable defaults for every kind', () => {
  const now = new Date('2028-06-15T12:00:00Z');
  for (const [id, kind] of [['hotel-refund', 'hotel'], ['flight-overnight', 'flight'], ['car-refundable', 'car']]) {
    assert.equal(offerQuery(id, {}, now).kind, kind);
    const offer = getOffer(id, {}, { now });
    assert.equal(offer.details.startDate, '2028-07-20', id);
    // The browse dates pass the checks a chosen start gets, and quote as-is.
    assertOfferNotStarted(offer, now);
    const body = { offerId: id, startDate: offer.details.startDate,
      ...(offer.details.endDate ? { endDate: offer.details.endDate } : {}) };
    if (kind === 'car') {
      Object.assign(body, { pickup: offer.details.pickup, pickupDate: offer.details.startDate, pickupTime: '10:00',
        dropoffDate: offer.details.endDate, dropoffTime: '10:00' });
    }
    assert.equal(quoteBody(body, now).offerId, id);
    // A refundable browse offer is in its first tier, with a deadline still ahead.
    const status = offerAt(offer, now).details.cancellation;
    assert.equal(status.tier, kind === 'car' ? 'free' : 'fee', id);
    assert.ok(Date.parse(status.deadlineAt) > now.getTime(), id);
  }
  catalogQuery('hotel', {}, now);
  catalogQuery('flight', {}, now);
  const hotels = catalogPage('hotel', { limit: '50' }, { now });
  assert.equal(hotels.items.length, 20);
  assert.ok(hotels.items.every(offer => offer.details.startDate === '2028-07-20'));
  const flights = catalogPage('flight', {}, { now });
  assert.ok(flights.items.length > 0 && flights.items.every(offer => offer.details.startDate === '2028-07-20'));
  // Leap year: 2028-01-26 + 35 days is 2028-03-01.
  assert.equal(getOffer('hotel-refund', {}, { now: new Date('2028-01-26T18:00:00Z') }).details.startDate, '2028-03-01');
});

test('car defaults never produce a past pick-up, at any hour, in any pick-up zone, across DST changes', () => {
  // Every 11 hours (so each hour of day is hit) from 2026-12-01 to 2029-01-01, plus each zone's local midnight edges.
  const clocks = [];
  for (let at = Date.parse('2026-12-01T00:00:00Z'); at < Date.parse('2029-01-01T00:00:00Z'); at += 11 * hourMs) clocks.push(new Date(at));
  for (const day of ['2027-03-14', '2027-03-28', '2027-11-07', '2027-10-31', '2028-03-12', '2028-11-05', '2027-02-07', '2027-02-21']) {
    for (const { zone } of Object.values(rentalLocations)) {
      const midnight = localInstant(day + 'T00:00:00', zone).getTime();
      clocks.push(new Date(midnight - 1), new Date(midnight), new Date(midnight + 23 * hourMs + 59 * 60_000));
    }
  }
  let checked = 0;
  for (const now of clocks) {
    for (const [code, { zone }] of Object.entries(rentalLocations)) {
      const plan = rentalPlan({ pickup: code }, { now });
      assertPickupAhead(plan.pickupAt, now);
      // At least 34 days ahead (35 calendar days at 10:00, whatever the hour now and any DST shift between).
      assert.ok(plan.pickupAt.getTime() - now.getTime() > 34 * 24 * hourMs, code + ' ' + now.toISOString());
      assert.equal(plan.pickupDate, browseStartDate(now, zone));
      // PM decision 12: the default drop-off is 72 elapsed hours after pick-up, so it always prices as 3 days, even
      // across a DST change; its wall time is then 09:00 (fall-back) or 11:00 (spring-forward) instead of 10:00.
      const hours = (plan.dropoffAt.getTime() - plan.pickupAt.getTime()) / hourMs;
      assert.equal(hours, 72, code + ' ' + now.toISOString());
      assert.equal(plan.rentalDays, 3, code + ' ' + now.toISOString());
      assert.ok(['09:00', '10:00', '11:00'].includes(plan.dropoffTime), code + ' ' + now.toISOString());
      assert.equal(plan.dropoffLocal, plan.dropoffDate + 'T' + plan.dropoffTime + ':00');
      assert.equal(localInstant(plan.dropoffLocal, zone).getTime(), plan.dropoffAt.getTime(), code + ' ' + now.toISOString());
      checked++;
    }
  }
  assert.ok(checked > 12_000, 'swept ' + checked + ' clock and counter pairs');
  // The default pick-up lands on a DST change day (2027-03-14 in Toronto, 10:00 exists after the 02:00 jump).
  const onChange = rentalPlan({}, { now: new Date('2027-02-07T15:00:00Z') });
  assert.equal(onChange.pickupLocal, '2027-03-14T10:00:00');
  assert.equal(onChange.rentalDays, 3);
  // A default rental that spans the change (pick-up 2027-03-12 10:00 EST) drops off 72 hours later, 2027-03-15 11:00 EDT.
  const spanning = rentalPlan({}, { now: new Date('2027-02-05T15:00:00Z') });
  assert.equal(spanning.pickupLocal, '2027-03-12T10:00:00');
  assert.equal(spanning.dropoffLocal, '2027-03-15T11:00:00');
  assert.equal(spanning.dropoffAt.getTime() - spanning.pickupAt.getTime(), 72 * hourMs);
  assert.equal(spanning.rentalDays, 3);
  // The default offer detail is free-cancellation (more than 24 hours ahead) for a refundable rate.
  const now = new Date('2027-02-07T15:00:00Z');
  assert.equal(offerAt(getOffer('car-refundable', {}, { now }), now).details.cancellation.tier, 'free');
});
