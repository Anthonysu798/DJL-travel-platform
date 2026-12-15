import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cancellationTerms, getOffer, reprice, searchOffers } from '../../../services/api/src/integrations/travel/mock.mjs';
import {
  assertKindModule, kindForCollection, kindInterface, kindModule, offerRecord, quoteFieldUnion, registeredKinds,
} from '../../../services/api/src/integrations/travel/kinds/index.mjs';

// The request clock: absent dates browse a sample trip dated from it (today + 35 days in the local zone).
const now = new Date('2026-12-07T12:00:00Z');

test('hotel, flight and car are registered and implement the full kind interface', () => {
  assert.deepEqual(registeredKinds().map(module => module.kind), ['hotel', 'flight', 'car']);
  for (const module of registeredKinds()) {
    assert.equal(assertKindModule(module), module);
    for (const [name, type] of Object.entries(kindInterface)) assert.equal(typeof module[name], type, `${module.kind}.${name}`);
    assert.ok(Object.isFrozen(module), `${module.kind} is immutable`);
    assert.ok(module.fixtures.length > 0);
    assert.equal(kindForCollection(module.collection), module);
  }
});

test('kind specifics: fulfilment status, delay, party size and deadline zone', () => {
  const hotel = kindModule('hotel');
  const flight = kindModule('flight');
  assert.equal(hotel.fulfilledStatus, 'confirmed');
  assert.equal(flight.fulfilledStatus, 'ticketed');
  assert.equal(hotel.fulfillDelayMs, 0);
  assert.equal(flight.fulfillDelayMs, 1500);
  assert.equal(hotel.partySize({ guests: 3, passengers: 9 }), 3);
  assert.equal(flight.partySize({ guests: 9, passengers: 2 }), 2);
  assert.equal(hotel.deadlineZone({ timeZone: 'Asia/Tokyo' }), 'Asia/Tokyo');
  assert.equal(flight.deadlineZone({ segments: [{ departureTimeZone: 'Europe/Paris' }] }), 'Europe/Paris');
  assert.match(hotel.soldOutMessage, /room/);
  assert.match(flight.soldOutMessage, /flight/);
  const car = kindModule('car');
  assert.equal(car.collection, 'cars');
  assert.equal(car.fulfilledStatus, 'confirmed');
  assert.equal(car.fulfillDelayMs, 0);
  assert.equal(car.partySize({ guests: 4, passengers: 3 }), 1);
  assert.equal(car.deadlineZone({ pickupZone: 'Europe/London', dropoffZone: 'Europe/London' }), 'Europe/London');
  assert.deepEqual(car.requiredTravelerFields, ['passengerName']);
  assert.equal(car.soldOutMessage, 'This vehicle class is no longer available.');
});

test('unknown kinds fail closed with UNSUPPORTED_KIND and are never treated as flights', () => {
  for (const kind of ['boat', 'Car', 'Flight', '', undefined, null, 7, 'constructor', '__proto__']) {
    assert.throws(() => kindModule(kind), { code: 'UNSUPPORTED_KIND', status: 400 }, String(kind));
  }
  assert.throws(() => searchOffers('boat', {}), { code: 'UNSUPPORTED_KIND' });
  assert.throws(() => searchOffers(undefined, {}), { code: 'UNSUPPORTED_KIND' });
  const hotelOffer = getOffer('hotel-refund', {}, { now });
  assert.throws(() => reprice({ ...hotelOffer, kind: 'boat' }), { code: 'UNSUPPORTED_KIND' });
  assert.throws(() => cancellationTerms({ ...hotelOffer, kind: 'boat' }), { code: 'UNSUPPORTED_KIND' });
  assert.equal(kindForCollection('cars').kind, 'car');
  assert.equal(kindForCollection('boats'), undefined);
  assert.equal(kindForCollection('constructor'), undefined);
});

test('offer ids resolve to their kind; unknown ids read as unavailable', () => {
  assert.equal(offerRecord('hotel-refund').module.kind, 'hotel');
  assert.equal(offerRecord('flight-risk').module.kind, 'flight');
  assert.equal(offerRecord('car-risk-hold').module.kind, 'car');
  for (const id of ['nope', '', undefined, 42, 'toString', '__proto__']) {
    assert.throws(() => offerRecord(id), { code: 'NOT_FOUND', status: 404 });
    assert.throws(() => getOffer(id, {}), { code: 'NOT_FOUND', status: 404 });
  }
});

test('cancellation terms never throw a TypeError for any fixture, refundable or not', () => {
  for (const module of registeredKinds()) {
    for (const record of module.fixtures) {
      const offer = getOffer(record.id, {}, { now });
      if (record.refundable) {
        const terms = cancellationTerms(offer);
        // Cars cancel free until 24 hours before pickup; hotels and flights always keep a fee.
        assert.ok(Number.isInteger(terms.feeMinor) && (module.kind === 'car' ? terms.feeMinor === 0 : terms.feeMinor > 0), record.id);
        assert.ok(Number.isFinite(terms.deadline.getTime()), record.id);
        assert.equal(offer.details.cancellationDeadlineAt, terms.deadline.toISOString());
      } else {
        assert.throws(() => cancellationTerms(offer), { code: 'NOT_CANCELLABLE' }, record.id);
      }
    }
  }
  assert.throws(() => cancellationTerms(undefined), { code: 'NOT_CANCELLABLE' });
  assert.throws(() => cancellationTerms({ kind: 'hotel' }), { code: 'NOT_CANCELLABLE' });
});

test('a new kind plugs in as one module: the interface check names what is missing', () => {
  const boat = { kind: 'boat', collection: 'boats' };
  assert.throws(() => assertKindModule(boat), error => /boat is missing: .*fixtures.*search.*deadlineZone/.test(error.message));
  assert.throws(() => assertKindModule(undefined), /missing/);
  // A kind's own quote fields need a rule (so they are validated, not silently dropped) and every rule needs a field.
  const hotel = kindModule('hotel');
  const unruled = { ...hotel, kind: 'car', quoteFields: [...hotel.quoteFields, 'pickupLocation'] };
  assert.throws(() => assertKindModule(unruled), /car quote rules do not match/);
  const stray = { ...hotel, kind: 'car', quoteRules: { pickupLocation: { max: 40 } } };
  assert.throws(() => assertKindModule(stray), /car quote rules do not match/);
  const ruled = { ...unruled, quoteRules: { pickupLocation: { max: 40 } } };
  assert.equal(assertKindModule(ruled), ruled);
  // Date aliases and required quote fields must name ruled kind fields.
  assert.throws(() => assertKindModule({ ...ruled, quoteDateFields: { startDate: 'pickupDay' } }), /quote rules do not match/);
  assert.throws(() => assertKindModule({ ...ruled, quoteRequiredFields: { dropoffLocation: { code: 'X', message: 'x' } } }), /quote rules do not match/);
  assert.equal(assertKindModule({ ...ruled, quoteRequiredFields: { pickupLocation: { code: 'X', message: 'x' } } }).kind, 'car');
});

test('quote fields are the union across kinds, so a body is checked before its offer resolves', () => {
  assert.deepEqual(quoteFieldUnion().sort(), ['cabin', 'destination', 'driverAge', 'dropoff', 'dropoffDate', 'dropoffTime', 'endDate',
    'origin', 'pickup', 'pickupDate', 'pickupTime', 'quantity', 'startDate']);
});

test('reprice: kind wording for sold out, return-leg failure only with a return, rate change adds 1200', () => {
  const room = getOffer('hotel-refund', { startDate: '2027-03-01', endDate: '2027-03-03' });
  assert.throws(() => reprice(room, 'sold_out'), { code: 'SOLD_OUT', message: 'This room is sold out. Choose another room.' });
  const changed = reprice(room, 'rate_changes_then_expires');
  assert.equal(changed.totalMinor, room.totalMinor + 1200);
  assert.equal(changed.baseMinor, room.baseMinor + 1200);
  assert.equal(changed.details.stayTotalMinor, room.details.stayTotalMinor + 1200);
  assert.equal(room.totalMinor, getOffer('hotel-refund', { startDate: '2027-03-01', endDate: '2027-03-03' }).totalMinor, 'input offer untouched');
  const fare = getOffer('flight-direct', { startDate: '2027-03-01' });
  assert.throws(() => reprice(fare, 'sold_out'), { code: 'SOLD_OUT', message: 'This fare is sold out. Choose another flight.' });
  assert.equal(reprice(fare, 'unavailable_return'), fare);
  assert.equal('stayTotalMinor' in reprice(fare, 'rate_changes_then_expires').details, false);
  const roundTrip = getOffer('flight-return-unavailable', { startDate: '2027-03-01', endDate: '2027-03-05' });
  assert.throws(() => reprice(roundTrip), { code: 'RETURN_UNAVAILABLE', status: 409 });
});

test('flight offers enforce the requested cabin; hotel search filters by destination and category', () => {
  assert.throws(() => getOffer('flight-business', { cabin: 'economy' }), { code: 'CABIN_UNAVAILABLE', status: 409 });
  assert.equal(getOffer('flight-direct', { cabin: 'Economy' }, { now }).details.cabin, 'Economy Light');
  assert.deepEqual(searchOffers('hotel', { category: 'SKI' }, { now }).map(offer => offer.id), ['hotel-whistler-creekside']);
  assert.ok(searchOffers('hotel', { q: 'tokyo' }, { now }).every(offer => offer.subtitle.includes('Tokyo')));
  assert.deepEqual(searchOffers('flight', { origin: 'XXX' }), []);
  assert.deepEqual(searchOffers('flight', { origin: 'YYZ', destination: 'yyz' }), []);
});
