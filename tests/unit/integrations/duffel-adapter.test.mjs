// Duffel travel adapter: money, offer, rate, order, traveler and error mappings, mode guards, webhook signatures, and
// request shapes against the local fake Duffel API (tests/contract/ports/duffel-fake-server.mjs). Synthetic data only.
import { offerAt } from '../../../services/api/src/integrations/travel/catalog.mjs';
import assert from 'node:assert/strict';
import { randomBytes, randomUUID } from 'node:crypto';
import { after, describe, test } from 'node:test';
import { LIVE_ADAPTERS, travelProvider } from '../../../services/api/src/integrations/registry.mjs';
import { LIVE_PROVIDERS } from '../../../services/api/src/config/providers.mjs';
import { credentialProblems } from '../../../services/api/src/config/provider-credentials.mjs';
import { offerKindModule } from '../../../services/api/src/validation/requests.mjs';
import {
  BOOKING_METADATA_KEY, DUFFEL_WEBHOOK_EVENTS, bookableRate, createDuffelSupplier, currencyExponent, decodeDuffelBody, duffelError,
  duffelTravelFactory, encodeDuffelBody, flightOfferId, flightPassengers, fromMinor, mapFlightOffer, mapStayRate, mapSupplierOrder,
  offerRequestBody, parseDuffelWebhook, parseOfferId, retryAfterFromReset, stayGuests, stayOfferId, staySearchBody, toMinor,
  verifyDuffelSignature,
} from '../../../services/api/src/integrations/travel/duffel.mjs';
import { signDuffelWebhook, startFakeDuffel, syntheticDuffelToken, syntheticOrder } from '../../contract/ports/duffel-fake-server.mjs';

const context = { provider: 'duffel', operation: 'create' };
const token = syntheticDuffelToken();
const webhookSecret = randomBytes(24).toString('base64');

// ------------------------------------------------------------------------------------------------ money
describe('money', () => {
  test('decimal strings become integer minor units by ISO 4217 exponent', () => {
    assert.equal(toMinor('45.00', 'GBP'), 4500);
    assert.equal(toMinor('45', 'GBP'), 4500);
    assert.equal(toMinor('0.5', 'USD'), 50);
    assert.equal(toMinor('1.000', 'CAD'), 100, 'trailing zeros beyond the exponent are exact');
    assert.equal(toMinor('1200', 'JPY'), 1200);
    assert.equal(toMinor('1.234', 'KWD'), 1234);
    assert.equal(currencyExponent('CLF'), 4);
  });

  test('anything inexact or malformed is refused rather than rounded', () => {
    for (const [amount, currency] of [['1.005', 'USD'], ['12.50', 'JPY'], ['-1.00', 'USD'], ['1e3', 'USD'], [' 1.00', 'USD'],
      [1.5, 'USD'], [null, 'USD'], ['1.00', 'usd'], ['1.00', 'US'], ['1.00', undefined], ['9999999999999999.00', 'USD']]) {
      assert.equal(toMinor(amount, currency), undefined, JSON.stringify([amount, currency]));
    }
  });

  test('minor units format back to the exact decimal string', () => {
    assert.equal(fromMinor(42050, 'GBP'), '420.50');
    assert.equal(fromMinor(5, 'USD'), '0.05');
    assert.equal(fromMinor(1200, 'JPY'), '1200');
    assert.equal(fromMinor(1234, 'BHD'), '1.234');
  });
});

// ------------------------------------------------------------------------------------------------ flight offers
const flightRaw = (overrides = {}) => ({
  id: 'off_0000UnitFlight', live_mode: false, total_amount: '420.50', total_currency: 'GBP', base_amount: '380.00', base_currency: 'GBP',
  tax_amount: '40.50', tax_currency: 'GBP', expires_at: '2027-01-01T10:00:00Z', owner: { name: 'Synthetic Air', iata_code: 'ZZ' },
  passengers: [{ id: 'pas_0000A', type: 'adult' }, { id: 'pas_0000B', type: 'adult' }],
  slices: [{ duration: 'PT4H', segments: [{ origin: { iata_code: 'YYZ', name: 'Toronto', time_zone: 'America/Toronto' },
    destination: { iata_code: 'BZE', name: 'Belize', time_zone: 'America/Belize' }, departing_at: '2027-02-07T09:30:00',
    arriving_at: '2027-02-07T13:15:00', marketing_carrier: { iata_code: 'ZZ' }, marketing_carrier_flight_number: '101',
    passengers: [{ cabin_class: 'economy' }] }] }],
  conditions: { refund_before_departure: { allowed: true, penalty_amount: '75.00', penalty_currency: 'GBP' } },
  payment_requirements: { requires_instant_payment: true },
  ...overrides,
});

describe('flight offer mapping', () => {
  test('omits flights requiring identity documents the checkout cannot collect', () => {
    assert.equal(mapFlightOffer(flightRaw({passenger_identity_documents_required:true})),undefined);
    assert.equal(mapFlightOffer(flightRaw({passenger_identity_documents_required:false})).kind,'flight');
  });
  test('catalog reads the actual fee and departure cutoff, including the last 24 hours', () => {
    const offer = mapFlightOffer(flightRaw({ conditions: { refund_before_departure:
      { allowed: true, penalty_amount: '30.00', penalty_currency: 'GBP' } } }));
    const cutoff = offer.details.departureAt;
    const now = new Date(Date.parse(cutoff) - 1000);
    assert.deepEqual(offerAt(offer, now).details.cancellation, { tier: 'fee', feeMinor: 3000, deadlineAt: cutoff });
    assert.deepEqual(offerAt(offer, new Date(cutoff)).details.cancellation, { tier: 'none' });
    offer.details.refundBeforeDeparture.penaltyMinor = null;
    assert.deepEqual(offerAt(offer, now).details.cancellation, { tier: 'none' });
  });

  test('hotel catalog follows the supplier timeline through its cutoff', () => {
    const offer = { kind: 'hotel', currency: 'CAD', totalMinor: 24000, capabilities: ['cancel'],
      details: { cancellationTimeline: [
        { before: '2027-01-10T00:00:00.000Z', refundMinor: 24000 },
        { before: '2027-01-11T00:00:00.000Z', refundMinor: 7000 },
      ] } };
    assert.equal(offerAt(offer, new Date('2027-01-09')).details.cancellation.tier, 'free');
    assert.equal(offerAt(offer, new Date('2027-01-10')).details.cancellation.feeMinor, 17000);
    assert.equal(offerAt(offer, new Date('2027-01-11')).details.cancellation.tier, 'none');
  });

  test('price, itinerary and refund conditions map to a NormalizedOffer', () => {
    const offer = mapFlightOffer(flightRaw());
    assert.equal(offer.id, flightOfferId('off_0000UnitFlight'));
    assert.deepEqual(parseOfferId(offer.id), { kind: 'flight', offerId: 'off_0000UnitFlight' });
    assert.equal(offer.kind, 'flight');
    assert.deepEqual([offer.currency, offer.baseMinor, offer.taxMinor, offer.totalMinor], ['GBP', 38000, 4050, 42050]);
    assert.deepEqual(offer.capabilities, ['book', 'receipt', 'cancel', 'refund']);
    assert.match(offer.terms, /GBP 75\.00/);
    assert.equal(offer.details.passengers, 2);
    assert.equal(offer.details.cabin, 'economy');
    assert.equal(offer.details.segments[0].stops, 0);
    assert.equal(offer.details.segments[0].durationMinutes, 240);
    assert.equal(offer.details.durationMinutes, 240);
    assert.equal(offer.details.segments[0].dayOffset, 0);
    // 09:30 in Toronto in February is 14:30 UTC.
    assert.equal(offer.details.departureAt, '2027-02-07T14:30:00.000Z');
    assert.equal(offer.details.cancellationDeadlineAt, offer.details.departureAt);
    assert.deepEqual(offer.details.refundBeforeDeparture, { allowed: true, penaltyMinor: 7500 });
  });

  test('tax is derived from the total when the base is missing or in another currency, never invented', () => {
    assert.deepEqual(pick(mapFlightOffer(flightRaw({ base_amount: null, base_currency: null }))), [38000, 4050, 42050]);
    assert.deepEqual(pick(mapFlightOffer(flightRaw({ tax_amount: null, tax_currency: null }))), [38000, 4050, 42050]);
    assert.deepEqual(pick(mapFlightOffer(flightRaw({ base_currency: 'USD' }))), [38000, 4050, 42050]);
    assert.equal(mapFlightOffer(flightRaw({ base_amount: null, tax_amount: null })), undefined);
    assert.equal(mapFlightOffer(flightRaw({ total_amount: '420.505' })), undefined);
    assert.equal(mapFlightOffer(flightRaw({ id: '../orders' })), undefined);
    assert.equal(mapFlightOffer(flightRaw({ slices: [] })), undefined);
  });

  test('a fare is cancellable only when Duffel states the refund is allowed with a known penalty in the offer currency', () => {
    for (const rule of [null, { allowed: false, penalty_amount: null, penalty_currency: null },
      { allowed: true, penalty_amount: null, penalty_currency: null }, { allowed: true, penalty_amount: '75.00', penalty_currency: 'USD' },
      { allowed: true, penalty_amount: '500.00', penalty_currency: 'GBP' }]) {
      const offer = mapFlightOffer(flightRaw({ conditions: { refund_before_departure: rule } }));
      assert.deepEqual(offer.capabilities, ['book', 'receipt'], JSON.stringify(rule));
      assert.equal(offer.terms, 'This fare is nonrefundable.');
    }
  });
});
const pick = offer => [offer.baseMinor, offer.taxMinor, offer.totalMinor];

// ------------------------------------------------------------------------------------------------ public offer ids
describe('public offer ids', () => {
  // The longest ids in Duffel's documentation examples (22-character bodies):
  // https://duffel.com/docs/api/v2/offers, https://duffel.com/docs/api/v2/search-result, https://duffel.com/docs/api/v2/accommodation
  const documented = { offer: 'off_00009htYpSCXrwaB9DnUm0', searchResult: 'srr_0000AWr2VsUNIF1Vl91xg0', rate: 'rat_0000BTVRuKZTavzrZDJ4cb' };
  const API_OFFER_ID = /^[a-z0-9-]{1,80}$/;

  test('mixed-case Duffel ids round-trip through lower-case <kind>-<reference> ids within 80 characters', () => {
    const flight = flightOfferId(documented.offer);
    const hotel = stayOfferId(documented.searchResult, documented.rate);
    for (const id of [flight, hotel]) assert.match(id, API_OFFER_ID);
    assert.ok(flight.startsWith('flight-') && hotel.startsWith('hotel-'));
    assert.ok(flight.length <= 40 && hotel.length <= 70, flight.length + ' ' + hotel.length);
    assert.deepEqual(parseOfferId(flight), { kind: 'flight', offerId: documented.offer });
    assert.deepEqual(parseOfferId(hotel), { kind: 'hotel', searchResultId: documented.searchResult, rateId: documented.rate });
    // The platform resolves the kind from the prefix, as for any sandbox or live supplier.
    assert.equal(offerKindModule(flight, { external: true }).kind, 'flight');
    assert.equal(offerKindModule(hotel, { external: true }).kind, 'hotel');
  });

  test('ids that differ only in case get different public ids, and every body round-trips', () => {
    assert.notEqual(flightOfferId('off_0000AbC'), flightOfferId('off_0000aBc'));
    for (let index = 0; index < 200; index++) {
      const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
      const body = Array.from(randomBytes(1 + (index % 30)), byte => alphabet[byte % alphabet.length]).join('');
      const [lower, mask] = encodeDuffelBody(body).split('-');
      assert.equal(decodeDuffelBody(lower, mask), body);
      assert.deepEqual(parseOfferId(flightOfferId('off_' + body)), { kind: 'flight', offerId: 'off_' + body });
    }
  });

  test('anything the adapter did not issue is refused, and an id that would exceed 80 characters is not offered', () => {
    for (const bad of ['off_0000Unit', 'flight-abc', 'flight-abc-1-2', 'flight-ABC-0', 'flight-abc-01', 'flight-123-1', 'flight-abc-8',
      'hotel-abc-0', 'car-abc-0', 'srr_0000A:rat_0000B', '', undefined, 'flight-' + 'a'.repeat(80) + '-0']) {
      assert.equal(parseOfferId(bad), undefined, String(bad));
    }
    // A 64-character rate body cannot fit beside a search result id: the rate is dropped rather than truncated.
    assert.equal(stayOfferId(documented.searchResult, 'rat_' + 'A'.repeat(64)), undefined);
    assert.equal(mapStayRate({ id: documented.searchResult }, {}, {}, { id: 'rat_' + 'A'.repeat(64), payment_type: 'pay_now',
      available_payment_methods: ['balance'], total_amount: '1.00', total_currency: 'USD', base_amount: '1.00' }), undefined);
  });
});

// ------------------------------------------------------------------------------------------------ stays rates
const stayResult = { id: 'srr_0000Unit', check_in_date: '2027-02-06', check_out_date: '2027-02-09', rooms: 1, guests: [{ type: 'adult' }] };
const accommodation = { id: 'acc_0000Unit', name: 'Synthetic Hotel', location: { address: { city_name: 'Synthetic City', country_code: 'BZ' } } };
const stayRate = (overrides = {}) => ({
  id: 'rat_0000Unit', name: 'Flexible', total_amount: '640.00', total_currency: 'USD', base_amount: '600.00', base_currency: 'USD',
  tax_amount: '30.00', tax_currency: 'USD', fee_amount: '10.00', fee_currency: 'USD', due_at_accommodation_amount: '25.00',
  due_at_accommodation_currency: 'USD', payment_type: 'pay_now', available_payment_methods: ['balance'],
  cancellation_timeline: [{ refund_amount: '640.00', currency: 'USD', before: '2027-01-20T12:00:00Z' },
    { refund_amount: '320.00', currency: 'USD', before: '2027-02-01T12:00:00Z' }],
  ...overrides,
});

describe('stays rate mapping', () => {
  test('flight and room mapping never discards a malformed supplier expiry', () => {
    for (const expires_at of ['bad-date', '2027-02-29T12:00:00Z', '2027-03-01T12:00:00', 4500]) {
      assert.equal(mapFlightOffer(flightRaw({ expires_at })), undefined);
      assert.equal(mapStayRate(stayResult, accommodation, {}, stayRate({ expires_at })), undefined);
    }
    assert.equal(mapFlightOffer(flightRaw({ expires_at:'2027-02-28T04:00:00-05:00' })).details.expiresAt,
      '2027-02-28T09:00:00.000Z');
  });

  test('total = base + tax + fee: base stays base, taxes and fees are tax, the property fee stays outside the total', () => {
    const offer = mapStayRate(stayResult, accommodation, { name: 'King' }, stayRate());
    assert.equal(offer.id, stayOfferId('srr_0000Unit', 'rat_0000Unit'));
    assert.deepEqual(parseOfferId(offer.id), { kind: 'hotel', searchResultId: 'srr_0000Unit', rateId: 'rat_0000Unit' });
    assert.deepEqual([offer.baseMinor, offer.taxMinor, offer.totalMinor, offer.propertyFeeMinor], [60000, 4000, 64000, 2500]);
    assert.deepEqual(offer.capabilities, ['book', 'receipt', 'cancel', 'refund']);
    assert.deepEqual(offer.details.cancellationTimeline, [{ refundMinor: 64000, before: '2027-01-20T12:00:00.000Z' },
      { refundMinor: 32000, before: '2027-02-01T12:00:00.000Z' }]);
    assert.equal(offer.details.cancellationDeadlineAt, '2027-02-01T12:00:00.000Z');
    assert.match(offer.terms, /full refund.*USD 25\.00 separately at the property/);
  });

  test('a missing base is derived from the known tax and fee; with neither the rate is not offered', () => {
    assert.deepEqual(pick(mapStayRate(stayResult, accommodation, {}, stayRate({ base_amount: null }))), [60000, 4000, 64000]);
    assert.equal(mapStayRate(stayResult, accommodation, {}, stayRate({ base_amount: null, tax_amount: null })), undefined);
    assert.equal(mapStayRate(stayResult, accommodation, {}, stayRate({ fee_currency: 'EUR' })), undefined);
  });

  test('a property fee in another currency is kept apart, and an unknown one is flagged', () => {
    const other = mapStayRate(stayResult, accommodation, {}, stayRate({ due_at_accommodation_currency: 'BZD' }));
    assert.equal(other.propertyFeeMinor, undefined);
    assert.deepEqual(other.details.dueAtProperty, { amountMinor: 2500, currency: 'BZD' });
    const unknown = mapStayRate(stayResult, accommodation, {}, stayRate({ due_at_accommodation_amount: null }));
    assert.equal(unknown.details.dueAtPropertyKnown, false);
  });

  test('only pay-now rates payable from the Duffel balance are sold', () => {
    assert.equal(bookableRate(stayRate()), true);
    assert.equal(bookableRate(stayRate({ available_payment_methods: [['balance']] })), true);
    for (const rate of [stayRate({ payment_type: 'deposit' }), stayRate({ payment_type: 'guarantee' }), stayRate({ available_payment_methods: ['card'] })]) {
      assert.equal(mapStayRate(stayResult, accommodation, {}, rate), undefined);
    }
  });

  test('an unreadable cancellation timeline is treated as nonrefundable, as Duffel does', () => {
    for (const timeline of [[], null, [{ refund_amount: '640.00', currency: 'EUR', before: '2027-01-20T12:00:00Z' }],
      [{ refund_amount: '700.00', currency: 'USD', before: '2027-01-20T12:00:00Z' }], [{ refund_amount: '1.00', currency: 'USD', before: 'soon' }]]) {
      const offer = mapStayRate(stayResult, accommodation, {}, stayRate({ cancellation_timeline: timeline }));
      assert.deepEqual(offer.capabilities, ['book', 'receipt'], JSON.stringify(timeline));
      assert.deepEqual(offer.details.cancellationTimeline, []);
    }
  });
});

// ------------------------------------------------------------------------------------------------ orders
describe('order mapping', () => {
  const bookingId = randomUUID();
  const metadata = { [BOOKING_METADATA_KEY]: bookingId };
  test('flight orders and stays bookings map to SupplierOrder by their documented status fields', () => {
    assert.deepEqual(mapSupplierOrder({ id: 'ord_0000A', metadata, cancelled_at: null }), { bookingId, providerRef: 'ord_0000A', status: 'accepted' });
    assert.equal(mapSupplierOrder({ id: 'ord_0000A', metadata, cancelled_at: '2027-01-01T00:00:00Z' }).status, 'cancelled');
    assert.equal(mapSupplierOrder({ id: 'bok_0000A', metadata, status: 'confirmed' }).status, 'accepted');
    assert.equal(mapSupplierOrder({ id: 'bok_0000A', metadata, status: 'cancelled' }).status, 'cancelled');
    assert.equal(mapSupplierOrder({ id: 'bok_0000A', metadata, status: 'something_new' }).status, 'pending');
  });
  test('the airline booking reference, e-tickets and the stay reference are mapped when Duffel sends them (v1.2.6)', () => {
    // https://duffel.com/docs/api/v2/orders: booking_reference (the airline record locator) and documents
    // [{type: electronic_ticket, unique_identifier, passenger_ids}]; https://duffel.com/docs/api/v2/bookings: reference.
    const documents = [{ type: 'electronic_ticket', unique_identifier: '1252145678901', passenger_ids: ['pas_0000A'] },
      { type: 'electronic_miscellaneous_document_associated', unique_identifier: '1259999999999' },
      { type: 'electronic_ticket', unique_identifier: '1252145678902' }, { type: 'electronic_ticket', unique_identifier: '' },
      { type: 'electronic_ticket', unique_identifier: 'x'.repeat(65) }];
    assert.deepEqual(mapSupplierOrder({ id: 'ord_0000A', metadata, cancelled_at: null, booking_reference: 'RZPNX8', documents }), {
      bookingId, providerRef: 'ord_0000A', status: 'accepted', reference: 'RZPNX8',
      documents: [{ type: 'e_ticket', reference: '1252145678901' }, { type: 'e_ticket', reference: '1252145678902' }] });
    assert.deepEqual(mapSupplierOrder({ id: 'bok_0000A', metadata, status: 'confirmed', reference: 'HTL 5521' }),
      { bookingId, providerRef: 'bok_0000A', status: 'accepted', reference: 'HTL 5521' });
    // Null, empty, overlong or control-character references are left out, never shown.
    for (const reference of [null, '', 'x'.repeat(65), 'AB\nC', 42]) {
      assert.deepEqual(mapSupplierOrder({ id: 'bok_0000A', metadata, status: 'confirmed', reference }),
        { bookingId, providerRef: 'bok_0000A', status: 'accepted' }, JSON.stringify(reference));
    }
  });
  test('offers declare the traveler details Duffel needs: every flight passenger in full, a stay\'s lead guest without a date of birth', () => {
    assert.deepEqual(mapFlightOffer(flightRaw()).details.travelerRequirements, { travelers: 2,
      fields: ['title', 'givenName', 'familyName', 'gender', 'bornOn'], contact: ['contactEmail', 'contactPhone'], minimumAge: 18 });
    assert.deepEqual(mapStayRate(stayResult, accommodation, {}, stayRate()).details.travelerRequirements,
      { travelers: 1, fields: ['givenName', 'familyName'], contact: ['contactEmail', 'contactPhone'] });
  });
  test('a resource without the DJL booking id or with an unknown id is not an order', () => {
    assert.equal(mapSupplierOrder({ id: 'ord_0000A' }), null);
    assert.equal(mapSupplierOrder({ id: 'xyz_0000A', metadata }), null);
    assert.equal(mapSupplierOrder({ data: { message: 'The booking has been confirmed.' } }), null);
    assert.equal(mapSupplierOrder(undefined), null);
  });
});

// ------------------------------------------------------------------------------------------------ travelers
describe('travelers', () => {
  const offerPassengers = [{ id: 'pas_0000A' }];
  const traveler = { givenName: 'Avery', familyName: 'Example', bornOn: '1990-04-12', gender: 'f', title: 'ms' };
  test('flight passengers carry every field Duffel requires, using the contact for email and phone', () => {
    assert.deepEqual(flightPassengers(offerPassengers, [traveler], syntheticOrder.contact, context), [{ id: 'pas_0000A', given_name: 'Avery',
      family_name: 'Example', born_on: '1990-04-12', gender: 'f', title: 'ms', email: 'traveler@example.com', phone_number: '+14165550123' }]);
  });
  test('a missing or invalid field is INVALID_INPUT, never guessed', () => {
    const cases = [[{ ...traveler, gender: 'x' }], [{ ...traveler, title: 'sir' }], [{ ...traveler, bornOn: '12/04/1990' }],
      [{ name: 'Avery Example' }], [], [traveler, traveler]];
    for (const travelers of cases) {
      assert.throws(() => flightPassengers(offerPassengers, travelers, syntheticOrder.contact, context),
        { code: 'INVALID_INPUT', providerCode: 'TRAVELER_DETAILS_REQUIRED' });
    }
    assert.throws(() => flightPassengers(offerPassengers, [traveler], { email: 'traveler@example.com', phoneNumber: '4165550123' }, context),
      { code: 'INVALID_INPUT' });
  });
  test('stays need guest names and the lead guest email and phone', () => {
    assert.deepEqual(stayGuests([traveler], syntheticOrder.contact, context),
      { guests: [{ given_name: 'Avery', family_name: 'Example' }], email: 'traveler@example.com', phone_number: '+14165550123' });
    assert.throws(() => stayGuests([traveler], {}, context), { code: 'INVALID_INPUT' });
    assert.throws(() => stayGuests([], syntheticOrder.contact, context), { code: 'INVALID_INPUT' });
  });
});

// ------------------------------------------------------------------------------------------------ criteria
describe('search criteria', () => {
  test('flight criteria become an offer request with slices, adult passengers, cabin and connections', () => {
    assert.deepEqual(offerRequestBody({ origin: 'yyz', destination: 'BZE', departureDate: '2027-02-07', returnDate: '2027-02-14', passengers: 2,
      cabin: 'Premium Economy', stops: '0' }), {
      slices: [{ origin: 'YYZ', destination: 'BZE', departure_date: '2027-02-07' }, { origin: 'BZE', destination: 'YYZ', departure_date: '2027-02-14' }],
      passengers: [{ type: 'adult' }, { type: 'adult' }], cabin_class: 'premium_economy', max_connections: 0 });
    for (const criteria of [{ origin: 'YYZ', destination: 'YYZ', departureDate: '2027-02-07' }, { origin: 'YYZ', destination: 'BZE' },
      { origin: 'YYZ', destination: 'BZE', departureDate: '2027-02-07', returnDate: '2027-02-01' },
      { origin: 'YYZ', destination: 'BZE', departureDate: '2027-02-07', passengers: 10 },
      { origin: 'YYZ', destination: 'BZE', departureDate: '2027-02-07', cabin: 'steerage' }]) {
      assert.throws(() => offerRequestBody(criteria, context), { code: 'INVALID_INPUT' }, JSON.stringify(criteria));
    }
  });
  test('hotel criteria need dates, guests and coordinates or accommodation ids (a destination is resolved later)', () => {
    assert.deepEqual(staySearchBody({ checkIn: '2027-02-06', checkOut: '2027-02-09', guests: 2, latitude: 17.25, longitude: -88.76, radiusKm: 10 }), {
      check_in_date: '2027-02-06', check_out_date: '2027-02-09', rooms: 1, guests: [{ type: 'adult' }, { type: 'adult' }],
      location: { geographic_coordinates: { latitude: 17.25, longitude: -88.76 }, radius: 10 } });
    assert.deepEqual(staySearchBody({ checkIn: '2027-02-06', checkOut: '2027-02-09', accommodationIds: ['acc_0000A'] }).accommodation,
      { ids: ['acc_0000A'], fetch_rates: true });
    assert.equal(staySearchBody({ checkIn: '2027-02-06', checkOut: '2027-02-09', destination: 'Belize City' }).radius, 5);
    for (const criteria of [{ checkIn: '2027-02-09', checkOut: '2027-02-06' }, { checkIn: '2027-02-06', checkOut: '2027-02-09', rooms: 3, guests: 2 },
      { checkIn: '2027-02-06', checkOut: '2027-02-09', latitude: 95, longitude: 0 }, { checkIn: '2027-02-06', checkOut: '2027-02-09', radiusKm: 101 },
      { checkIn: '2027-02-06', checkOut: '2027-02-09', accommodationIds: ['../x'] }]) {
      assert.throws(() => staySearchBody(criteria, context), { code: 'INVALID_INPUT' }, JSON.stringify(criteria));
    }
  });
});

// ------------------------------------------------------------------------------------------------ errors
describe('error mapping', () => {
  const body = (type, code) => ({ type, code });
  const cases = [
    [422, body('airline_error', 'offer_no_longer_available'), 'create', 'SOLD_OUT', 'definitive'],
    [422, body('invalid_state_error', 'offer_expired'), 'create', 'SOLD_OUT', 'definitive'],
    [422, body('invalid_state_error', 'rate_unavailable'), 'reprice', 'SOLD_OUT', 'definitive'],
    [422, body('airline_error', 'price_changed'), 'create', 'PRICE_CHANGED', 'definitive'],
    [422, body('invalid_state_error', 'order_not_cancellable'), 'cancel', 'NOT_CANCELLABLE', 'definitive'],
    [422, body('invalid_state_error', 'too_late_to_cancel'), 'cancel', 'NOT_CANCELLABLE', 'definitive'],
    [422, body('invalid_state_error', 'expired_confirmation'), 'cancel', 'PROVIDER_UNAVAILABLE', 'retryable'],
    [422, body('invalid_state_error', 'order_creation_already_attempted'), 'create', 'OUTCOME_UNKNOWN', 'reconcile'],
    [422, body('invalid_state_error', 'booking_already_attempted'), 'create', 'OUTCOME_UNKNOWN', 'reconcile'],
    [422, body('invalid_state_error', 'insufficient_balance'), 'create', 'SUPPLIER_REJECTED', 'definitive'],
    [422, body('fraud_error', 'high_fraud_risk'), 'create', 'SUPPLIER_REJECTED', 'definitive'],
    [422, body('validation_error', 'invalid_phone_number'), 'create', 'INVALID_INPUT', 'definitive'],
    [422, body('airline_error', 'something_undocumented'), 'create', 'SUPPLIER_REJECTED', 'definitive'],
    [400, body('invalid_request_error', 'unsupported_version'), 'search', 'PROVIDER_MISCONFIGURED', 'definitive'],
    [401, body('authentication_error', 'access_token_not_found'), 'search', 'PROVIDER_MISCONFIGURED', 'definitive'],
    [503, body('api_error', 'service_unavailable'), 'create', 'PROVIDER_UNAVAILABLE', 'retryable'],
    [429, body('rate_limit_error', 'rate_limit_exceeded'), 'search', 'RATE_LIMITED', 'retryable'],
    [500, undefined, 'create', 'OUTCOME_UNKNOWN', 'reconcile'],
    [502, body('airline_error', 'airline_internal'), 'create', 'OUTCOME_UNKNOWN', 'reconcile'],
    [502, body('airline_error', 'airline_internal'), 'search', 'PROVIDER_UNAVAILABLE', 'retryable'],
    [504, undefined, 'search', 'PROVIDER_UNAVAILABLE', 'retryable'],
    [422, undefined, 'search', 'INVALID_INPUT', 'definitive'],
  ];
  for (const [status, error, operation, code, disposition] of cases) {
    test(status + ' ' + (error?.code ?? '(no body)') + ' on ' + operation + ' -> ' + code, () => {
      const mapped = duffelError(status, error, { provider: 'duffel', operation });
      assert.equal(mapped.code, code);
      assert.equal(mapped.disposition, disposition);
      if (error?.code) assert.equal(mapped.providerCode, error.code.toUpperCase());
    });
  }
  test('codes that are not plain identifiers are ignored and messages stay fixed', () => {
    const mapped = duffelError(422, { type: 'airline_error', code: 'evil code <' + token + '>', message: 'leak ' + token }, context);
    assert.equal(mapped.providerCode, undefined);
    assert.ok(!(mapped.message + JSON.stringify(mapped)).includes(token));
  });
  test('ratelimit-reset becomes retryAfterSeconds', () => {
    const now = new Date('2027-01-01T00:00:00Z');
    assert.equal(retryAfterFromReset(new Headers({ 'ratelimit-reset': 'Fri, 01 Jan 2027 00:00:42 GMT' }), now), 42);
    assert.equal(retryAfterFromReset(new Headers({ 'ratelimit-reset': 'Thu, 31 Dec 2026 23:00:00 GMT' }), now), 1);
    assert.equal(retryAfterFromReset(new Headers({}), now), undefined);
  });
});

// ------------------------------------------------------------------------------------------------ webhooks
describe('webhook signatures', () => {
  const raw = JSON.stringify({ id: 'wev_0000Unit', type: 'order.created', live_mode: false, idempotency_key: 'ord_0000Unit', data: { object: {} } });
  const now = new Date('2027-01-01T00:00:00Z');
  const header = signDuffelWebhook(webhookSecret, raw, now)['X-Duffel-Signature'];
  test('the documented t=,v1= HMAC-SHA256 over "t.body" verifies, in either pair order', () => {
    assert.equal(verifyDuffelSignature({ secret: webhookSecret, raw, header, now }), true);
    assert.equal(verifyDuffelSignature({ secret: webhookSecret, raw: Buffer.from(raw), header: header.split(',').reverse().join(','), now }), true);
  });
  test('tampering, another secret, a stale timestamp or a malformed header fail', () => {
    assert.equal(verifyDuffelSignature({ secret: webhookSecret, raw: raw.replace('order.created', 'order.updated'), header, now }), false);
    assert.equal(verifyDuffelSignature({ secret: 'other', raw, header, now }), false);
    assert.equal(verifyDuffelSignature({ secret: webhookSecret, raw, header, now: new Date(now.getTime() + 301_000) }), false);
    for (const bad of ['', 'v1=abc', 't=1,v1=zz', header.replace('v1=', 'v0='), undefined, 'x'.repeat(600)]) {
      assert.equal(verifyDuffelSignature({ secret: webhookSecret, raw, header: bad, now }), false);
    }
    assert.equal(verifyDuffelSignature({ secret: undefined, raw, header, now }), false);
  });
});

// ------------------------------------------------------------------------------------------------ configuration
describe('mode guards and registration', () => {
  const base = { baseUrl: 'https://api.duffel.test', fetch: async () => assert.fail('no network') };
  test('a sandbox run refuses a live token and a live run refuses a test token (catalog guard, config and registry)', () => {
    const live = syntheticDuffelToken('live');
    const entry = LIVE_PROVIDERS.travel.duffel;
    const problems = (mode, value) => credentialProblems({ port: 'travel', mode, entry, settings: { DJL_DUFFEL_ACCESS_TOKEN: value }, selector: 'DJL_TRAVEL_MODE' });
    assert.deepEqual(problems('sandbox', token), []);
    assert.deepEqual(problems('live', live), []);
    assert.deepEqual(problems('sandbox', live).map(problem => problem.variable), ['DJL_DUFFEL_ACCESS_TOKEN']);
    assert.deepEqual(problems('live', token).map(problem => problem.variable), ['DJL_DUFFEL_ACCESS_TOKEN']);
    assert.equal(createDuffelSupplier({}, { ...base, accessToken: live, mode: 'live' }).id, 'duffel');
    for (const options of [{ ...base, accessToken: token }, { ...base, accessToken: token, mode: 'mock' }, { ...base, accessToken: '', mode: 'sandbox' },
      { ...base, baseUrl: 'http://api.duffel.test', accessToken: token, mode: 'sandbox' }]) {
      assert.throws(() => createDuffelSupplier({}, options), { code: 'PROVIDER_MISCONFIGURED' });
    }
  });

  test('the catalog lists the variables, the secret, the optional webhook secret and the key patterns', () => {
    const entry = LIVE_PROVIDERS.travel.duffel;
    assert.deepEqual(entry.variables, ['DJL_DUFFEL_BASE_URL']);
    assert.deepEqual(entry.secrets, ['DJL_DUFFEL_ACCESS_TOKEN']);
    assert.deepEqual(entry.optionalSecrets, ['DJL_DUFFEL_WEBHOOK_SECRET']);
    assert.equal(entry.keyVariable, 'DJL_DUFFEL_ACCESS_TOKEN');
    assert.ok(entry.testKeyPattern.test('duffel_test_abc') && !entry.testKeyPattern.test('duffel_live_abc'));
    assert.ok(entry.liveKeyPattern.test('duffel_live_abc') && !entry.liveKeyPattern.test('duffel_test_abc'));
  });

  test('the registry hands duffel its mode and settings, and refuses a token of the wrong mode', () => {
    assert.equal(LIVE_ADAPTERS.travel.duffel, duffelTravelFactory);
    const settings = { DJL_DUFFEL_BASE_URL: 'https://api.duffel.test', DJL_DUFFEL_ACCESS_TOKEN: token };
    const config = (environment, values) => ({ environment, providers: { travel: 'duffel' }, providerSettings: { travel: values } });
    // Duffel Stays access is granted separately: hotels only when DJL_DUFFEL_STAYS=on (default off).
    const flightsOnly = travelProvider(config('local', settings));
    assert.deepEqual([flightsOnly.id, flightsOnly.kinds], ['duffel', ['flight']]);
    assert.throws(() => flightsOnly.capabilities('hotel'), { code: 'NOT_SUPPORTED' });
    const sandbox = travelProvider(config('local', { ...settings, DJL_DUFFEL_STAYS: 'on' }));
    assert.deepEqual([sandbox.id, sandbox.kinds], ['duffel', ['flight', 'hotel']]);
    assert.deepEqual(travelProvider(config('local', { ...settings, DJL_DUFFEL_STAYS: 'off' })).kinds, ['flight']);
    assert.throws(() => travelProvider(config('local', { ...settings, DJL_DUFFEL_STAYS: 'yes' })), { code: 'PROVIDER_MISCONFIGURED' });
    assert.ok(!sandbox.capabilities('flight').includes('webhooks'), 'no webhook secret, no webhooks capability');
    assert.ok(travelProvider(config('local', { ...settings, DJL_DUFFEL_STAYS: 'on', DJL_DUFFEL_WEBHOOK_SECRET: webhookSecret })).capabilities('hotel').includes('webhooks'));
    assert.equal(travelProvider(config('production', { ...settings, DJL_DUFFEL_ACCESS_TOKEN: syntheticDuffelToken('live') })).id, 'duffel');
    // A test token in production (live mode), a live token locally (sandbox), or missing settings: refused before building.
    assert.throws(() => travelProvider(config('production', settings)), { code: 'PROVIDER_UNAVAILABLE' });
    assert.throws(() => travelProvider(config('local', { ...settings, DJL_DUFFEL_ACCESS_TOKEN: syntheticDuffelToken('live') })), { code: 'PROVIDER_UNAVAILABLE' });
    assert.throws(() => travelProvider(config('local', { DJL_DUFFEL_ACCESS_TOKEN: token })), { code: 'PROVIDER_UNAVAILABLE' });
    // Built outside the registry without a mode, the factory refuses too.
    assert.throws(() => duffelTravelFactory({}, { settings }), { code: 'PROVIDER_MISCONFIGURED', providerCode: 'MODE_REQUIRED' });
  });

  test('capabilities are the documented ones; car, hold, change and partial refunds are not declared', () => {
    const adapter = createDuffelSupplier({}, { ...base, accessToken: token, webhookSecret, mode: 'sandbox' });
    assert.deepEqual(adapter.capabilities('flight'), ['search', 'reprice', 'book', 'receipt', 'cancel', 'cancel_quote', 'refund', 'webhooks']);
    assert.deepEqual(adapter.capabilities('hotel'), ['search', 'reprice', 'book', 'receipt', 'cancel', 'cancel_quote', 'refund', 'webhooks']);
    assert.throws(() => adapter.capabilities('car'), { code: 'NOT_SUPPORTED' });
  });
});

// ------------------------------------------------------------------------------------------------ against the fake API
describe('requests against the fake Duffel API', async () => {
  const server = await startFakeDuffel({ token });
  after(() => server.close());
  const adapter = (options = {}) => createDuffelSupplier({}, { fetch: server.fetch, baseUrl: server.origin, accessToken: token, webhookSecret,
    mode: 'sandbox', ...options });
  const flightCriteria = { origin: 'YYZ', destination: 'BZE', departureDate: server.dates.departure, returnDate: server.dates.back, passengers: 1 };
  const flight = () => adapter().getOffer(flightOfferId('off_0000Refundable'));
  const hotel = () => adapter().getOffer(stayOfferId('srr_0000Alpha', 'rat_0000Tiered'));
  const posts = path => server.requests.filter(request => request.method === 'POST' && request.path === path);

  test('a flights-only configuration refuses every direct hotel action before any provider read', async () => {
    const offer = await hotel();
    const off = adapter({stays:false});
    const bookingId = randomUUID();
    const before = server.requests.length;
    const rejected = await Promise.allSettled([
      off.search('hotel',{}),
      off.getOffer(offer.id),
      off.reprice(offer),
      off.quoteCancellation(offer),
      off.create({bookingId, offer, ...syntheticOrder}),
      off.lookup({bookingId,offerRef:offer.id}),
      off.lookup({bookingId,providerRef:'bok_0000Fixture'}),
      off.cancel({bookingId,providerRef:'bok_0000Fixture'}),
    ]);
    assert.deepEqual(rejected.map(r=>r.reason?.code),Array(8).fill('NOT_SUPPORTED'));
    assert.equal(server.requests.length,before);
  });

  test('a different supplier reference cannot be read or cancelled under matching metadata', async () => {
    const bookingId = randomUUID();
    const providerRef = 'ord_0000Bound';
    const mismatched = {id:'ord_0000Different',metadata:{[BOOKING_METADATA_KEY]:bookingId},live_mode:false};
    const before = posts('/air/order_cancellations').length;
    for (const action of ['lookup','cancel']) {
      server.failNext('GET','/air/orders/'+providerRef,{status:200,body:{data:mismatched}});
      await assert.rejects(adapter()[action]({bookingId,providerRef}),
        {code:'IDEMPOTENCY_CONFLICT',providerCode:'REFERENCE_MISMATCH'});
    }
    assert.equal(posts('/air/order_cancellations').length,before);
  });

  test('every request carries the bearer token, Duffel-Version v2, JSON headers and a data envelope', async () => {
    const before = server.requests.length;
    await adapter().search('flight', flightCriteria);
    const [offerRequest, list] = server.requests.slice(before);
    assert.equal(offerRequest.path, '/air/offer_requests');
    assert.equal(offerRequest.search, '?return_offers=false&supplier_timeout=20000');
    assert.equal(offerRequest.headers.authorization, 'Bearer ' + token);
    assert.equal(offerRequest.headers['duffel-version'], 'v2');
    assert.match(offerRequest.headers['content-type'], /application\/json/);
    assert.deepEqual(offerRequest.body.data.passengers, [{ type: 'adult' }]);
    assert.equal(offerRequest.headers['idempotency-key'], undefined, 'Duffel documents no idempotency key');
    assert.match(list.search, /^\?offer_request_id=orq_[A-Za-z0-9]+&sort=total_amount&limit=20$/);
  });

  test('a flight order is an instant order paid from the balance with the exact total, tagged with the DJL booking id', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await flight(), ...syntheticOrder });
    assert.deepEqual([order.bookingId, order.status], [bookingId, 'accepted']);
    const sent = posts('/air/orders').at(-1).body.data;
    assert.equal(sent.type, 'instant');
    assert.deepEqual(sent.selected_offers, ['off_0000Refundable']);
    assert.deepEqual(sent.payments, [{ type: 'balance', amount: '420.50', currency: 'GBP' }]);
    assert.deepEqual(sent.metadata, { [BOOKING_METADATA_KEY]: bookingId });
    assert.equal(sent.passengers[0].id, 'pas_0000Synthetic1');
    // The order's own references come back with it (the fake answers as Duffel documents them).
    assert.match(order.reference, /^SYN\d{3}$/);
    assert.deepEqual(order.documents.map(document => document.type), ['e_ticket']);
    assert.match(order.documents[0].reference, /^\d{13}$/);
    // The repeat finds the order by offer_id and metadata and books nothing.
    const count = posts('/air/orders').length;
    assert.deepEqual(await adapter().create({ bookingId, offer: await flight(), ...syntheticOrder }), order);
    assert.equal(posts('/air/orders').length, count);
    assert.ok(server.requests.some(request => request.path === '/air/orders' && request.search.includes('offer_id=off_0000Refundable')));
  });

  test('a stays booking quotes the rate, then books the quote paid from the balance (no payment object)', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await hotel(), ...syntheticOrder });
    assert.match(order.providerRef, /^bok_/);
    assert.match(order.reference, /^SYNREF\d+$/);
    const sent = posts('/stays/bookings').at(-1).body.data;
    assert.match(sent.quote_id, /^quo_/);
    assert.equal(sent.payment, undefined);
    assert.deepEqual(sent.guests, [{ given_name: 'Avery', family_name: 'Example' }]);
    assert.deepEqual([sent.email, sent.phone_number], ['traveler@example.com', '+14165550123']);
    assert.equal(posts('/stays/quotes').at(-1).body.data.rate_id, 'rat_0000Tiered');
  });

  test('missing traveler details stop a create before anything is booked', async () => {
    const count = posts('/air/orders').length + posts('/stays/bookings').length;
    await assert.rejects(adapter().create({ bookingId: randomUUID(), offer: await flight() }), { code: 'INVALID_INPUT', providerCode: 'TRAVELER_DETAILS_REQUIRED' });
    await assert.rejects(adapter().create({ bookingId: randomUUID(), offer: await hotel(), travelers: [{ name: 'Avery Example' }] }), { code: 'INVALID_INPUT' });
    assert.equal(posts('/air/orders').length + posts('/stays/bookings').length, count);
  });

  test('flight and stay repricing keep the earliest verified expiry from the two reads', async () => {
    for (const get of [flight, hotel]) {
      const original = await get();
      const end = Date.parse(original.details.expiresAt);
      assert.ok(Number.isFinite(end));
      for (const change of [-30_000, 30_000]) {
        const modified = { ...original, details: { ...original.details, expiresAt:new Date(end+change).toISOString() } };
        const result = await adapter().reprice(modified);
        assert.equal(Date.parse(result.details.expiresAt), Math.min(end, end+change));
      }
    }
  });

  test('a changed price is PRICE_CHANGED on reprice and on create, and nothing is booked', async () => {
    const offer = await flight();
    const dearer = { ...offer, totalMinor: offer.totalMinor - 100, baseMinor: offer.baseMinor - 100 };
    await assert.rejects(adapter().reprice(dearer), { code: 'PRICE_CHANGED' });
    const count = posts('/air/orders').length;
    await assert.rejects(adapter().create({ bookingId: randomUUID(), offer: dearer, ...syntheticOrder }), { code: 'PRICE_CHANGED' });
    assert.equal(posts('/air/orders').length, count);
  });

  test('a flight read cannot substitute another offer with the same total', async () => {
    server.failNext('GET','/air/offers/',{status:200,body:{data:flightRaw({id:'off_0000Different'})}});
    await assert.rejects(flight(), {code:'SUPPLIER_REJECTED',providerCode:'REFERENCE_MISMATCH'});
  });

  // These tests alter only synthetic responses. The fake transport checks
  // the origin and forwards exclusively to its private loopback listener.
  const revisedSupplier = (path, edit) => adapter({
    async fetch(url, init) {
      const response = await server.fetch(url, init);
      if (!new URL(url).pathname.startsWith(path) || !response.ok) return response;
      const data = await response.json();
      edit(data.data);
      return Response.json(data,{status:response.status});
    },
  });

  for (const [label, kind, edit, code] of [
    ['different departure', 'flight', raw => { raw.slices[0].segments[0].departing_at = '2027-12-12T10:10:00'; }],
    ['different return airport', 'flight', raw => { raw.slices[1].segments[0].destination.iata_code = 'YVR'; }],
    ['different cabin', 'flight', raw => { raw.slices[0].segments[0].passengers[0].cabin_class = 'business'; }],
    ['lower airline refund', 'flight', raw => { raw.conditions.refund_before_departure.penalty_amount = '95.00'; }],
    ['different property', 'hotel', raw => { raw.accommodation.id = 'acc_0000Other'; }],
    ['different room', 'hotel', raw => { raw.accommodation.rooms[0].name = 'Another room'; }],
    ['different dates', 'hotel', raw => { raw.check_in_date = '2027-12-12'; }],
    ['fewer guests', 'hotel', raw => { raw.guests.pop(); }],
    ['smaller refundable amount', 'hotel', raw => { raw.accommodation.rooms[0].rates[0].cancellation_timeline[0].refund_amount = '320.00'; }],
    ['higher cost due at the property', 'hotel', raw => { raw.due_at_accommodation_amount = '250.00'; },'PRICE_CHANGED'],
    ['ambiguous replacement rates', 'hotel', raw => {
      const source = raw.accommodation.rooms[0].rates[0];
      raw.accommodation.rooms[0].rates = [{...source,id:'rat_001Other'},{...source,id:'rat_002Other'}];
    }],
  ]) {
    test('rejects an unchanged total with ' + label + ' before ordering', async () => {
      const offer = kind==='hotel' ? await hotel() : await flight();
      const path = kind==='hotel' ? '/stays/quotes' : '/air/offers/';
      const supplier = revisedSupplier(path, edit);
      const count = posts('/air/orders').length + posts('/stays/bookings').length;
      await assert.rejects(supplier.reprice(offer), {code:code ?? 'SUPPLIER_REJECTED'});
      await assert.rejects(supplier.create({bookingId:randomUUID(),offer,...syntheticOrder}), {code:code ?? 'SUPPLIER_REJECTED'});
      assert.equal(posts('/air/orders').length + posts('/stays/bookings').length,count);
    });
  }

  test('a single replacement rate identifier with unchanged terms is allowed', async () => {
    const offer = await hotel();
    const supplier = revisedSupplier('/stays/quotes', raw => {
      raw.accommodation.rooms[0].rates[0].id = 'rat_0000Refreshed';
    });
    assert.equal((await supplier.reprice(offer)).id,offer.id);
  });

  test('an expired offer is not submitted when inventory verification crosses its lifetime', async () => {
    for (const get of [flight,hotel]) {
      const offer = await get();
      const now = new Date(offer.details.expiresAt);
      const count = posts('/air/orders').length + posts('/stays/bookings').length;
      await assert.rejects(adapter({clock:()=>now}).create({bookingId:randomUUID(),offer,...syntheticOrder}),
        {code:'SUPPLIER_REJECTED',providerCode:'OFFER_EXPIRED'});
      assert.equal(posts('/air/orders').length + posts('/stays/bookings').length,count);
    }
  });

  test('200 and 202 creation answers are pending outcomes to reconcile, never failures', async () => {
    for (const status of [200, 202]) {
      server.failNext('POST', '/air/orders', { status, body: { data: { message: 'The booking has been confirmed. It will appear in the system soon.' } } });
      await assert.rejects(adapter().create({ bookingId: randomUUID(), offer: await flight(), ...syntheticOrder }), { code: 'OUTCOME_UNKNOWN', disposition: 'reconcile' });
    }
  });

  test('documented error bodies decide the taxonomy code; upstream text never reaches the error', async () => {
    const leak = (type, code) => ({ errors: [{ type, code, title: 'x', message: 'contains ' + token }], meta: { status: 422 } });
    server.failNext('POST', '/air/orders', { status: 422, body: leak('invalid_state_error', 'insufficient_balance') });
    const error = await adapter().create({ bookingId: randomUUID(), offer: await flight(), ...syntheticOrder }).catch(failure => failure);
    assert.deepEqual([error.code, error.providerCode], ['SUPPLIER_REJECTED', 'INSUFFICIENT_BALANCE']);
    assert.ok(!(error.message + JSON.stringify(error)).includes(token));
    server.failNext('POST', '/air/orders', { status: 502, body: leak('airline_error', 'airline_internal') });
    const unknown = await adapter().create({ bookingId: randomUUID(), offer: await flight(), ...syntheticOrder }).catch(failure => failure);
    assert.equal(unknown.code, 'OUTCOME_UNKNOWN', 'a 502 on create may have booked: reconcile, never report failure');
    server.failNext('POST', '/air/orders', { status: 500, body: 'not json' });
    await assert.rejects(adapter().create({ bookingId: randomUUID(), offer: await flight(), ...syntheticOrder }), { code: 'OUTCOME_UNKNOWN' });
    server.failNext('GET', '/air/offers/', { status: 429, body: leak('rate_limit_error', 'rate_limit_exceeded'),
      headers: { 'ratelimit-reset': new Date(Date.now() + 30_000).toUTCString() } });
    const limited = await flight().catch(failure => failure);
    assert.equal(limited.code, 'RATE_LIMITED');
    assert.ok(limited.retryAfterSeconds >= 29 && limited.retryAfterSeconds <= 31);
  });

  test('a response from the other mode is refused as misconfiguration', async () => {
    const live = await startFakeDuffel({ token, liveMode: true });
    try {
      await assert.rejects(createDuffelSupplier({}, { fetch: live.fetch, baseUrl: live.origin, accessToken: token, mode: 'sandbox' }).getOffer(flightOfferId('off_0000Nonrefund')),
        { code: 'PROVIDER_MISCONFIGURED', providerCode: 'LIVE_MODE_MISMATCH' });
    } finally {
      await live.close();
    }
  });

  test('a flight cancellation is quoted, checked against the bound refund, then confirmed', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await flight(), ...syntheticOrder });
    // Refund quoted: 420.50 - 75.00 = 345.50 GBP. A larger bound refund is refused and nothing is confirmed.
    await assert.rejects(adapter().cancel({ bookingId, providerRef: order.providerRef, minimumRefund: { amountMinor: 34551, currency: 'GBP' } }),
      { code: 'PRICE_CHANGED', providerCode: 'REFUND_CHANGED' });
    assert.equal((await adapter().lookup({ bookingId, providerRef: order.providerRef })).status, 'accepted');
    const cancelled = await adapter().cancel({ bookingId, providerRef: order.providerRef, minimumRefund: { amountMinor: 34550, currency: 'GBP' } });
    assert.deepEqual(cancelled, { bookingId, providerRef: order.providerRef, status: 'cancelled' });
  });

  test('a lost confirmation is OUTCOME_UNKNOWN; already_cancelled after a race is a cancelled order', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await flight(), ...syntheticOrder });
    server.failNext('POST', '/air/order_cancellations/', { destroy: true });
    await assert.rejects(adapter().cancel({ bookingId, providerRef: order.providerRef }), { code: 'OUTCOME_UNKNOWN' });
    server.failNext('POST', '/air/order_cancellations/', { status: 422, body: { errors: [{ type: 'airline_error', code: 'already_cancelled' }] } });
    assert.equal((await adapter().cancel({ bookingId, providerRef: order.providerRef })).status, 'cancelled');
  });

  test('a stays cancellation past the deadline is NOT_CANCELLABLE', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await hotel(), ...syntheticOrder });
    server.failNext('POST', '/stays/bookings/', { status: 422, body: { errors: [{ type: 'invalid_state_error', code: 'too_late_to_cancel' }] } });
    await assert.rejects(adapter().cancel({ bookingId, providerRef: order.providerRef }), { code: 'NOT_CANCELLABLE' });
    assert.equal((await adapter().lookup({ bookingId })).status, 'accepted');
  });

  test('lookup refuses a reference that belongs to another booking and never claims "not found" from a partial scan', async () => {
    const bookingId = randomUUID();
    const order = await adapter().create({ bookingId, offer: await hotel(), ...syntheticOrder });
    await assert.rejects(adapter().lookup({ bookingId: randomUUID(), providerRef: order.providerRef }), { code: 'IDEMPOTENCY_CONFLICT' });
    assert.equal(await adapter().lookup({ bookingId, providerRef: 'bok_0000Missing' }), null);
    await adapter().create({ bookingId: randomUUID(), offer: await hotel(), ...syntheticOrder });
    // The fake pages 50 at a time; with one page allowed and more than 50 bookings the scan is incomplete.
    for (let index = 0; index < 50; index++) server.bookings.push({ id: 'bok_0000Filler' + index, status: 'confirmed', metadata: {} });
    await assert.rejects(adapter({ lookupMaxPages: 1 }).lookup({ bookingId: randomUUID(), kind: 'hotel' }),
      { code: 'PROVIDER_UNAVAILABLE', providerCode: 'LOOKUP_INCOMPLETE' });
    assert.equal(await adapter().lookup({ bookingId: randomUUID(), kind: 'hotel' }), null);
    server.bookings.splice(-50);
  });

  test('a flight lookup by booking id stops at orders older than the window', async () => {
    const old = { id: 'ord_0000Old', created_at: '2020-01-01T00:00:00Z', metadata: {}, cancelled_at: null };
    server.orders.push(old);
    assert.equal(await adapter().lookup({ bookingId: randomUUID(), kind: 'flight' }), null);
    server.orders.splice(server.orders.indexOf(old), 1);
  });

  test('stays search drops deposit rates and resolves a destination through Places', async () => {
    const offers = await adapter().search('hotel', { checkIn: server.dates.checkIn, checkOut: server.dates.checkOut, guests: 2, destination: 'Belize City' });
    assert.deepEqual(offers.map(offer => parseOfferId(offer.id)), [
      { kind: 'hotel', searchResultId: 'srr_0000Alpha', rateId: 'rat_0000Tiered' }, { kind: 'hotel', searchResultId: 'srr_0000Beta', rateId: 'rat_0000Flat' }]);
    const search = posts('/stays/search').at(-1).body.data;
    assert.deepEqual(search.location, { geographic_coordinates: { latitude: 17.539, longitude: -88.308 }, radius: 5 });
    assert.deepEqual(await adapter().search('hotel', { checkIn: server.dates.checkIn, checkOut: server.dates.checkOut, destination: 'Nowhere Known' }), []);
    await assert.rejects(adapter().search('hotel', { checkIn: server.dates.checkIn, checkOut: server.dates.checkOut }), { providerCode: 'LOCATION_REQUIRED' });
    await assert.rejects(adapter().getOffer(stayOfferId('srr_0000Alpha', 'rat_0000Deposit')), { code: 'SOLD_OUT' });
    await assert.rejects(adapter().getOffer('not-a-duffel-offer'), { code: 'INVALID_INPUT' });
    await assert.rejects(adapter().getOffer('off_0000Refundable'), { code: 'INVALID_INPUT' }, 'raw Duffel ids are not public offer ids');
  });

  test('cancellation quotes follow the offer terms at context.now', async () => {
    const offer = await flight();
    const departure = Date.parse(offer.details.departureAt);
    assert.deepEqual(await adapter().quoteCancellation(offer, { now: new Date(departure - 1000) }),
      { feeMinor: 7500, currency: 'GBP', deadline: new Date(departure) });
    await assert.rejects(adapter().quoteCancellation(offer, { now: new Date(departure) }), { code: 'NOT_CANCELLABLE' });
    await assert.rejects(adapter().quoteCancellation(await adapter().getOffer(flightOfferId('off_0000Nonrefund'))), { code: 'NOT_CANCELLABLE' });
    const stay = await hotel();
    const [full, half] = stay.details.cancellationTimeline;
    assert.equal((await adapter().quoteCancellation(stay, { now: new Date(Date.parse(full.before) - 1) })).feeMinor, 0);
    assert.equal((await adapter().quoteCancellation(stay, { now: new Date(full.before) })).feeMinor, stay.totalMinor - half.refundMinor);
    await assert.rejects(adapter().quoteCancellation(stay, { now: new Date(half.before) }), { code: 'NOT_CANCELLABLE' });
  });

  test('webhook headers are matched case-insensitively; health reports reachability', async () => {
    const raw = '{"id":"wev_0000Unit","type":"ping.triggered"}';
    const signed = signDuffelWebhook(webhookSecret, raw);
    assert.equal(adapter().verifyWebhook(raw, { 'x-duffel-signature': signed['X-Duffel-Signature'] }), true);
    assert.equal(adapter({ webhookSecret: undefined }).verifyWebhook(raw, signed), false);
    assert.deepEqual(await adapter().health(), { ok: true });
    server.setAvailable(false);
    assert.deepEqual(await adapter().health(), { ok: false });
    server.setAvailable(true);
  });
});

// ------------------------------------------------------------------------------------------------ webhook events
describe('webhook events (parseWebhook)', () => {
  const bookingId = randomUUID();
  const event = (overrides = {}) => ({ id: 'wev_0000A3tQSmKyqOrcySrGbo', type: 'order.created', live_mode: false,
    created_at: '2027-02-01T12:00:00.000000Z', idempotency_key: 'ord_0000Synthetic', api_version: 'v2',
    data: { object: { id: 'ord_0000Synthetic', metadata: { [BOOKING_METADATA_KEY]: bookingId } } }, ...overrides });
  const parse = (body, mode = 'sandbox') => parseDuffelWebhook(JSON.stringify(body), { mode });

  test('order and stays booking events become booking_updated for the DJL booking in their metadata', () => {
    for (const type of DUFFEL_WEBHOOK_EVENTS) {
      assert.deepEqual(parse(event({ type })), { id: 'wev_0000A3tQSmKyqOrcySrGbo', bookingId, kind: 'booking_updated', occurredAt: '2027-02-01T12:00:00.000Z' }, type);
    }
    assert.ok(DUFFEL_WEBHOOK_EVENTS.includes('stays.booking.cancelled') && DUFFEL_WEBHOOK_EVENTS.includes('air.order.changed'));
    assert.deepEqual(parse(event({ live_mode: true }), 'live')?.kind, 'booking_updated');
    // The envelope meets the inbox rules (id 3-80 of [A-Za-z0-9_-]).
    assert.match(parse(event()).id, /^[\w-]{3,80}$/);
  });

  test('events DJL does not act on, other-mode events and unreadable bodies are dropped (null), never thrown', () => {
    for (const body of [event({ type: 'ping.triggered' }), event({ type: 'order_cancellation.confirmed' }), event({ type: 'air.payment.succeeded' }),
      event({ live_mode: true }), event({ data: { object: { id: 'ord_0000X', metadata: {} } } }), event({ data: { object: { id: 'ord_0000X', metadata: { [BOOKING_METADATA_KEY]: 'not-a-uuid' } } } }),
      event({ id: 'evt_wrong' }), event({ created_at: 'yesterday' }), event({ data: null })]) {
      assert.equal(parse(body), null, JSON.stringify(body).slice(0, 80));
    }
    assert.equal(parse(event(), 'live'), null, 'a test-mode event reaching a live endpoint is dropped');
    for (const raw of ['not json', '', '[]', 'null', Buffer.from('{')]) assert.equal(parseDuffelWebhook(raw, { mode: 'sandbox' }), null);
  });

  test('the adapter verifies first, then parses with its own mode', () => {
    const adapter = createDuffelSupplier({}, { baseUrl: 'https://api.duffel.test', fetch: async () => assert.fail('no network'), accessToken: token, webhookSecret, mode: 'sandbox' });
    const raw = JSON.stringify(event());
    assert.equal(adapter.verifyWebhook(raw, signDuffelWebhook(webhookSecret, raw)), true);
    assert.equal(adapter.parseWebhook(raw).bookingId, bookingId);
  });
});
