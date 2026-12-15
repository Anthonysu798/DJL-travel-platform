import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import {
  assertOfferNotStarted, cancelBody, cancellationQuoteBody, catalogQuery, offerQuery, purchaseBody, purchaseFields, quoteBody, tripsQuery, webhookBody,
} from '../../../services/api/src/validation/requests.mjs';
import { acceptedTotal, cleanEmail, cleanName, travelerName } from '../../../services/api/src/modules/bookings/validation.mjs';
import { kindModule } from '../../../services/api/src/integrations/travel/kinds/index.mjs';
import { isSafeName } from '../../../services/api/src/security/core.mjs';

const now = new Date('2026-12-07T12:00:00Z');
const uuid = '6f1c1b0e-3d55-4a0e-9a59-2d3c4b5a6f70';

test('catalog queries the clients send today stay valid', () => {
  const requests = [
    ['hotel', {}],
    ['hotel', { startDate: '2027-02-06', endDate: '2027-02-08', guests: '2', limit: '50' }],
    ['hotel', { destination: 'Toronto', startDate: '2027-03-01', endDate: '2027-03-04', guests: '2', rooms: '1', category: 'Waterfront', refundable: 'true', sort: 'rating' }],
    ['hotel', { q: 'london', sort: '', cursor: 'hotel-refund' }],
    ['flight', { origin: 'YYZ', destination: 'YVR', startDate: '2027-02-06', journey: 'one-way', guests: '1', cabin: 'economy' }],
    ['flight', { origin: 'YYZ', destination: 'BZE', startDate: '2027-03-13', endDate: '2027-03-17', guests: '2', cabin: 'Premium Economy', stops: '0', sort: 'duration' }],
    ['flight', { origin: 'XXX', destination: 'BZE', cabin: 'any', stops: '1', sort: 'price' }],
    ['flight', { departureDate: '2027-02-07', returnDate: '2027-02-10', passengers: '3' }],
  ];
  for (const [kind, query] of requests) assert.equal(catalogQuery(kind, query, now), query, JSON.stringify(query));
});

test('catalog queries reject past or far dates, bad counts, bad filters and oversized values', () => {
  const cases = [
    ['hotel', { startDate: '2026-12-01', endDate: '2026-12-03' }, 'INVALID_DATES', 'startDate'],
    ['hotel', { checkIn: '2026-12-01' }, 'INVALID_DATES', 'checkIn'],
    ['hotel', { startDate: '2028-07-01', endDate: '2028-07-02' }, 'INVALID_DATES', 'startDate'],
    ['hotel', { startDate: '2027-03-01', endDate: '2027-04-01' }, 'INVALID_DATES', 'endDate'],
    ['hotel', { endDate: '2026-11-01' }, 'INVALID_DATES', 'endDate'],
    ['flight', { startDate: '2027-01-01', endDate: '2028-01-02' }, 'INVALID_DATES', 'endDate'],
    ['flight', { startDate: '2027-02-30' }, 'INVALID_DATES', 'startDate'],
    ['hotel', { guests: '2.0' }, 'INVALID_QUANTITY', 'guests'],
    ['hotel', { guests: '0' }, 'INVALID_QUANTITY', 'guests'],
    ['flight', { passengers: '10' }, 'INVALID_QUANTITY', 'passengers'],
    ['flight', { stops: '2' }, 'INVALID_QUERY', 'stops'],
    ['flight', { cabin: 'first' }, 'INVALID_QUERY', 'cabin'],
    ['flight', { origin: 'TORONTO-PEARSON' }, 'INVALID_QUERY', 'origin'],
    ['hotel', { sort: 'cheapest' }, 'INVALID_QUERY', 'sort'],
    ['hotel', { category: 'castle' }, 'INVALID_QUERY', 'category'],
    ['hotel', { destination: 'x'.repeat(101) }, 'INVALID_QUERY', 'destination'],
    ['hotel', { refundable: 'yes' }, 'INVALID_QUERY', 'refundable'],
    ['hotel', { limit: '51' }, 'INVALID_PAGE', 'limit'],
    ['hotel', { limit: '1e1' }, 'INVALID_PAGE', 'limit'],
  ];
  for (const [kind, query, code, field] of cases) {
    assert.throws(() => catalogQuery(kind, query, now), { code, status: 400, details: { field } }, JSON.stringify(query));
  }
  assert.throws(() => catalogQuery('hotel', { cursor: 'Bad Cursor' }, now), { code: 'NOT_FOUND' });
  assert.throws(() => catalogQuery('hotel', { q: 'x'.repeat(201) }, now), { code: 'INVALID_QUERY' });
  assert.throws(() => catalogQuery('hotel', Object.fromEntries(Array.from({ length: 33 }, (_, index) => ['k' + index, 'v'])), now), { code: 'INVALID_QUERY' });
  assert.throws(() => catalogQuery('boat', {}, now), { code: 'UNSUPPORTED_KIND', status: 400 });
});

// PM decision 55: control and format characters in the hotel destination (or its alias q) get their own sentence,
// before the length; a long destination without them keeps the length sentence; a clean one at the limit passes.
test('hotel destination: hidden characters are refused with their own sentence (allowed and denied)', () => {
  const hidden = { code: 'INVALID_QUERY', status: 400, message: 'Remove hidden characters from the destination.' };
  const long = { code: 'INVALID_QUERY', status: 400, message: 'Enter a destination of up to 100 characters.' };
  // Allowed: ordinary text, accents, inner spaces and the 100-character limit; surrounding spaces are trimmed.
  for (const destination of ['Belize City', 'Québec City', ' Toronto ', 'B'.repeat(100), 'São Paulo · Brasil']) {
    assert.equal(catalogQuery('hotel', { destination }, now).destination, destination, JSON.stringify(destination));
  }
  // Denied: Cc (NUL, tab, line feed, DEL, C1) and Cf (zero-width space, joiner, bidi override, soft hyphen, BOM), in
  // destination and in q, each naming its own field.
  for (const character of ['\u0000', '\t', '\n', '\u007f', '\u0085', '​', '‍', '‮', '­', '﻿']) {
    for (const field of ['destination', 'q']) {
      assert.throws(() => catalogQuery('hotel', { [field]: `Belize${character}City` }, now), { ...hidden, details: { field } },
        `${field} U+${character.codePointAt(0).toString(16).padStart(4, '0')}`);
    }
  }
  // Hidden characters win over the length, and the offer detail query applies the same rule.
  assert.throws(() => catalogQuery('hotel', { destination: 'B'.repeat(150) + '​' }, now), { ...hidden, details: { field: 'destination' } });
  assert.throws(() => catalogQuery('hotel', { destination: 'B'.repeat(101) }, now), { ...long, details: { field: 'destination' } });
  assert.throws(() => offerQuery('hotel-refund', { destination: 'Belize⁦City' }, now), { ...hidden, details: { field: 'destination' } });
  // Flights keep their airport-code rule: no hidden-character sentence there.
  assert.throws(() => catalogQuery('flight', { origin: 'YY​Z' }, now), error => error.code === 'INVALID_QUERY' && error.message !== hidden.message);
});

test('offer queries resolve the kind from the id; unknown ids are unavailable', () => {
  assert.equal(offerQuery('flight-direct', { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07', guests: '1', cabin: 'economy' }, now).kind, 'flight');
  assert.equal(offerQuery('hotel-refund', {}, now).kind, 'hotel');
  assert.throws(() => offerQuery('missing', {}, now), { code: 'NOT_FOUND' });
  assert.throws(() => offerQuery('hotel-refund', { startDate: '2026-12-01' }, now), { code: 'INVALID_DATES' });
});

test('a chosen start date must not have passed in the offer zone', () => {
  const tokyoMorning = new Date('2026-12-07T16:00:00Z');
  const offer = getOffer('hotel-tokyo-garden', { startDate: '2026-12-07', endDate: '2026-12-09' });
  assert.throws(() => assertOfferNotStarted(offer, tokyoMorning), { code: 'INVALID_DATES', details: { field: 'startDate' } });
  assertOfferNotStarted(getOffer('hotel-toronto-harbourfront', { startDate: '2026-12-07', endDate: '2026-12-09' }), tokyoMorning);
});

test('quote bodies require dates and keep every field current clients send', () => {
  const web = { offerId: 'flight-direct', startDate: '2027-02-07', quantity: 1, origin: 'YYZ', destination: 'BZE', cabin: 'economy' };
  assert.deepEqual(quoteBody(web, now), web);
  const stay = { offerId: 'hotel-refund', startDate: '2027-02-06', endDate: '2027-02-09', quantity: 2 };
  assert.deepEqual(quoteBody(stay, now), stay);
  assert.deepEqual(quoteBody({ offerId: 'flight-overnight', startDate: '2027-02-07', endDate: '2027-02-12', quantity: '2', cabin: '' }, now),
    { offerId: 'flight-overnight', startDate: '2027-02-07', endDate: '2027-02-12', quantity: 2 });
  // The mobile client sends a hotel's area as `destination`; hotels ignore route fields, so it stays valid and is dropped.
  const mobileStay = { ...stay, destination: 'Québec City' };
  assert.deepEqual(quoteBody(mobileStay, now), stay);
  assert.deepEqual(quoteBody({ ...stay, origin: 'Toronto', cabin: 'Business' }, now), stay);
  assert.throws(() => quoteBody({ ...stay, destination: 'x'.repeat(121) }, now), { code: 'INVALID_REQUEST', details: { field: 'destination' } });
  assert.throws(() => quoteBody({ ...stay, destination: 42 }, now), { code: 'INVALID_REQUEST' });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund' }, now),
    { code: 'INVALID_DATES', message: 'Choose travel dates before requesting a quote.', details: { field: 'startDate' } });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', startDate: '2027-02-06' }, now), { code: 'INVALID_DATES', details: { field: 'endDate' } });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', startDate: '2026-12-01', endDate: '2026-12-02' }, now), { code: 'INVALID_DATES' });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', startDate: '2027-01-01', endDate: '2027-02-01' }, now), { code: 'INVALID_DATES' });
  assert.throws(() => quoteBody({ offerId: 'hotel-refund', startDate: 20270101, endDate: '2027-01-02' }, now), { code: 'INVALID_DATES' });
  assert.throws(() => quoteBody({ ...stay, quantity: [3] }, now), { code: 'INVALID_QUANTITY' });
  assert.throws(() => quoteBody({ ...stay, quantity: 0 }, now), { code: 'INVALID_QUANTITY' });
  assert.throws(() => quoteBody({ ...web, origin: 'Toronto' }, now), { code: 'INVALID_ROUTE' });
  assert.throws(() => quoteBody({ ...web, cabin: 'x'.repeat(41) }, now), { code: 'INVALID_REQUEST' });
  assert.throws(() => quoteBody({ ...web, acceptedCurrency: 'USD' }, now), { code: 'INVALID_REQUEST' });
  assert.throws(() => quoteBody({ offerId: 'missing', startDate: '2027-02-07' }, now), { code: 'NOT_FOUND' });
  assert.throws(() => quoteBody({ offerId: ['hotel-refund'], startDate: '2027-02-07' }, now), { code: 'NOT_FOUND' });
});

test('purchase, trips, cancel and webhook bodies keep their field contracts', () => {
  // contactPhone and travelers: contract v1.2.6 (the supplier's traveler details).
  const purchase = { quoteId: uuid, acceptedTotalMinor: 100, paymentToken: 'tok_mock_success', passengerName: 'Ana Li', contactEmail: 'a@b.co',
    contactPhone: '+14165550100', travelers: [{ givenName: 'Ana', familyName: 'Li' }] };
  assert.equal(purchaseBody(purchase), purchase);
  assert.deepEqual(purchaseFields, Object.keys(purchase));
  assert.throws(() => purchaseBody({ ...purchase, cardNumber: '4111' }), { code: 'INVALID_REQUEST' });
  assert.deepEqual(tripsQuery({}), { cursor: undefined, limit: undefined });
  assert.deepEqual(tripsQuery({ cursor: uuid, limit: '10' }), { cursor: uuid, limit: 10 });
  assert.throws(() => tripsQuery({ limit: '0' }), { code: 'INVALID_PAGE' });
  assert.throws(() => tripsQuery({ cursor: 'abc' }), { code: 'NOT_FOUND' });
  assert.deepEqual(cancellationQuoteBody({}), {});
  assert.throws(() => cancellationQuoteBody({ fee: 0 }), { code: 'INVALID_REQUEST' });
  assert.deepEqual(cancelBody({ quoteId: uuid }), { quoteId: uuid });
  assert.throws(() => cancelBody({}), { code: 'NOT_FOUND' });
  assert.throws(() => cancelBody({ quoteId: uuid, refund: 1 }), { code: 'INVALID_REQUEST' });
  const event = { id: 'evt-1', bookingId: uuid, kind: 'booking_updated', occurredAt: now.toISOString() };
  assert.equal(webhookBody(event), event);
  assert.throws(() => webhookBody({ ...event, extra: true }), { code: 'INVALID_REQUEST' });
});

test('traveler details and accepted totals', () => {
  assert.equal(cleanName(undefined), undefined);
  assert.equal(cleanName(''), undefined);
  assert.equal(cleanName('  Ana Li '), 'Ana Li');
  assert.equal(cleanName('x'.repeat(90)), 'x'.repeat(90));
  for (const value of ['A', ' A ', 'x'.repeat(91), 'Ana\u0007', 'Ana‍', 7]) {
    assert.throws(() => cleanName(value), { code: 'INVALID_TRAVELER', details: { field: 'passengerName' } }, JSON.stringify(value));
  }
  assert.equal(cleanEmail('a@b.co'), 'a@b.co');
  for (const value of ['a@b', 'a b@c.d', '@b.co', 'x'.repeat(250) + '@b.co', 5]) {
    assert.throws(() => cleanEmail(value), { code: 'INVALID_TRAVELER', details: { field: 'contactEmail' } }, String(value));
  }
  assert.equal(acceptedTotal(1), 1);
  for (const value of [0, -1, 1.5, '100', 2 ** 53]) assert.throws(() => acceptedTotal(value), { code: 'INVALID_PRICE' });
});

test('booking contactEmail uses the account email rule: bidi, control and format characters and ill-formed strings are refused', () => {
  const refused = {
    'right-to-left override (U+202E)': 'support\u202Emoc.elpmaxe@evil.test',
    'bell control (U+0007)': 'support@example.test\u0007',
    'null control (U+0000)': 'sup\u0000port@example.test',
    'zero-width joiner (U+200D)': 'sup\u200Dport@example.test',
    'left-to-right embedding (U+202A)': '\u202Asupport@example.test',
    'byte order mark (U+FEFF)': 'support@exa\uFEFFmple.test',
    'delete control (U+007F)': 'support@example.test\u007F',
    'C1 control (U+0085)': 'support\u0085@example.test',
    'line separator (U+2028)': 'support@example\u2028.test',
    'lone high surrogate': 'support\uD800@example.test',
    'lone low surrogate': 'support@example.test\uDC00',
    'inner whitespace': 'sup port@example.test',
    'tab': 'support\t@example.test',
    'two at signs': 'a@@example.test',
    'no dot in the domain': 'support@example',
    'trailing dot': 'support@example.test.',
    'over 254 characters': 'x'.repeat(250) + '@b.co',
    'over 320 raw characters': ' '.repeat(300) + 'a@example.test' + ' '.repeat(10),
    'not a string': 42,
  };
  for (const [label, value] of Object.entries(refused)) {
    assert.throws(() => cleanEmail(value), { status: 400, code: 'INVALID_TRAVELER', message: 'Enter a valid contact email.', details: { field: 'contactEmail' } }, label);
  }
  // Allowed: a plain address, unchanged (so the purchase fingerprint for valid input is the same), and an absent one.
  for (const value of ['a@b.co', 'ada@example.test', 'Ada.Driver+trips@Example.test', 'synthetic.guest@sub.example.invalid']) {
    assert.equal(cleanEmail(value), value);
  }
  assert.equal(cleanEmail('  ada@example.test '), 'ada@example.test', 'surrounding spaces are trimmed as before');
  assert.equal(cleanEmail(undefined), undefined);
  assert.equal(cleanEmail(null), undefined);
  assert.equal(cleanEmail(''), undefined);
});

test('the published contract booking example matches the adapter and passes the request validators', () => {
  const example = JSON.parse(readFileSync(new URL('../../../packages/contracts/examples/booking.json', import.meta.url)));
  // Every field the example publishes matches the adapter (the adapter may add newer fields).
  const live = getOffer(example.offer.id, { startDate: example.offer.details.startDate, endDate: example.offer.details.endDate });
  const { details, ...top } = example.offer;
  for (const [key, value] of Object.entries(top)) assert.deepEqual(live[key], value, key);
  for (const [key, value] of Object.entries(details)) assert.deepEqual(live.details[key], value, 'details.' + key);
  // Quotes now require dates; an example without them is completed from its offer (contract update handed off).
  const { startDate, endDate } = example.offer.details;
  const quote = { startDate, endDate, ...example.quoteRequest };
  assert.equal(quoteBody(quote, now).offerId, example.offer.id);
  assert.equal(purchaseBody(example.purchase), example.purchase);
});

// Handoff: passenger and lead-driver names follow the account-name rule (security/core.mjs isSafeName), so line and
// paragraph separators and lone surrogates are refused as well as controls and format characters.
test('passenger and lead-driver names refuse the same characters as saved account names', () => {
  const unsafe = {
    'line separator': 'Synthetic\u2028Guest', 'paragraph separator': 'Synthetic\u2029Guest',
    'lone high surrogate': 'Synthetic \uD800Guest', 'lone low surrogate': 'Synthetic \uDC00', 'zero-width joiner': 'Synthetic\u200DGuest',
    'zero-width non-joiner': 'Synthetic\u200CGuest', 'right-to-left override': 'Guest \u202Eelbat', 'C1 control': 'Synthetic\u0085Guest',
    'tab control': 'Synthetic\tGuest',
  };
  const car = kindModule('car');
  for (const [label, value] of Object.entries(unsafe)) {
    assert.equal(isSafeName(value), false, 'account rule: ' + label);
    assert.throws(() => cleanName(value), { code: 'INVALID_TRAVELER', status: 400, details: { field: 'passengerName' } }, label);
  }
  // Allowed: letters from any script, marks, apostrophes, hyphens and spaces, as the account rule allows them.
  for (const value of ['Zoë Ångström', "Seán O'Brien-Ní", '李 小龍', 'Nguyễn Văn An', 'Ana\u0301 Li', 'Ölçü Şahin']) {
    assert.equal(isSafeName(value), true, value);
    assert.equal(cleanName(value), value);
    assert.equal(travelerName(cleanName(value), car), value, 'lead driver: ' + value);
  }
});
