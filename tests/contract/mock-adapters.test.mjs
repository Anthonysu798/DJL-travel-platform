import assert from 'node:assert/strict';
import { test } from 'node:test';
import { getOffer, reprice, searchOffers } from '../../services/api/src/integrations/travel/mock.mjs';
import { mockPaymentToken } from '../../services/api/src/integrations/payments/mock.mjs';

test('hotel pricing covers stay and taxes, with no chargeable sold-out quote', () => {
  const input = { destination: 'Belize City', checkIn: '2027-02-06', checkOut: '2027-02-09', guests: 2 };
  const [hotel] = searchOffers('hotel', input);
  assert.equal(hotel.totalMinor, 47400);
  assert.equal(reprice(hotel, 'rate_changes_then_expires').totalMinor, 48600);
  assert.throws(() => reprice(hotel, 'sold_out'), { code: 'SOLD_OUT' });
  assert.ok(getOffer(hotel.id, input).capabilities.includes('cancel'));
});

test('flight offers retain local next-day dates and partial provider capability', () => {
  const [offer] = searchOffers('flight', { origin: 'YYZ', destination: 'BZE', departureDate: '2027-02-07' });
  assert.equal(offer.details.segments[0].departureLocal, '2027-02-07T22:30:00');
  assert.equal(offer.details.segments[0].arrivalLocal, '2027-02-08T06:15:00');
  assert.ok(!offer.capabilities.includes('change'));
});

test('payment token boundary accepts fixture tokens and rejects raw card-like values', () => {
  assert.equal(mockPaymentToken('tok_mock_success'), 'success');
  assert.equal(mockPaymentToken('tok_mock_decline'), 'decline');
  assert.throws(() => mockPaymentToken('4111111111111111'), { code: 'INVALID_PAYMENT_TOKEN' });
});

test('property fees are represented as a separate hotel payment', () => {
  // One night (explicit dates: a browsing default would need the request clock).
  const offer = getOffer('hotel-nonrefundable', { startDate: '2027-02-06', endDate: '2027-02-07' });
  assert.equal(offer.totalMinor, 13500);
  assert.equal(offer.propertyFeeMinor, 600);
  assert.equal(offer.details.stayTotalMinor, 14100);
  assert.match(offer.terms, /USD 6.00 separately at the property/);
});

test('passenger counts survive list, detail and quote payloads for a return fare', () => {
  const search={startDate:'2027-03-13',endDate:'2027-03-17',guests:'2',origin:'JFK',destination:'BZE'};
  const listed=searchOffers('flight',search)[0];
  const detail=getOffer(listed.id,search);
  const final=reprice(getOffer(listed.id,{...search,quantity:2}));
  assert.equal(listed.details.passengers,2);
  assert.equal(detail.totalMinor,final.totalMinor);
  assert.equal(detail.totalMinor,4*detail.unitMinor);
  const unavailable=getOffer('flight-return-unavailable',search);
  assert.throws(()=>reprice(unavailable),{code:'RETURN_UNAVAILABLE'});
  assert.equal(reprice(getOffer(unavailable.id,{...search,endDate:undefined})).details.segments.length,1);
});

test('car offers: totals for economy, young driver and one-way, with the deposit excluded and car scenarios intact', () => {
  const trip = { pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09', dropoffTime: '10:00' };
  const offers = searchOffers('car', trip);
  assert.ok(offers.length >= 13 && offers.every(offer => offer.kind === 'car' && offer.currency === 'USD'));
  assert.equal(getOffer('car-refundable', trip).totalMinor, 13221);
  assert.equal(getOffer('car-refundable', { ...trip, driverAge: '21_24' }).totalMinor, 21696);
  const oneWay = getOffer('car-refundable', { ...trip, dropoff: 'YUL' });
  assert.equal(oneWay.totalMinor, 21696);
  assert.equal(oneWay.details.depositMinor, 20000);
  assert.ok(oneWay.totalMinor < oneWay.totalMinor + oneWay.details.depositMinor && oneWay.propertyFeeMinor === 0);
  assert.equal(reprice(getOffer('car-reprice', trip)).totalMinor, getOffer('car-reprice', trip).totalMinor + 1200);
  assert.throws(() => reprice(getOffer('car-sold-out', trip)), { code: 'SOLD_OUT', message: 'This vehicle class is no longer available.' });
  assert.deepEqual(getOffer('car-nonrefundable', trip).capabilities, ['book', 'receipt']);
  for (const [query, code] of [[{ ...trip, dropoff: 'JFK' }, 'INVALID_ROUTE'], [{ ...trip, pickup: 'CDG' }, 'INVALID_ROUTE'],
    [{ ...trip, pickupTime: '05:00' }, 'OUTSIDE_COUNTER_HOURS'], [{ ...trip, driverAge: 'under_21' }, 'DRIVER_AGE_UNSUPPORTED'],
    [{ ...trip, dropoffDate: '2027-03-10' }, 'INVALID_DATES'], [{ ...trip, dropoffDate: '2027-02-05' }, 'INVALID_DATES']]) {
    assert.throws(() => getOffer('car-refundable', query), { code, status: 400 }, JSON.stringify(query));
  }
});
