import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { test } from 'node:test';
import { cancellationTerms, getOffer, reprice, searchOffers } from '../../../services/api/src/integrations/travel/mock.mjs';
import { catalogPage } from '../../../services/api/src/modules/catalog/page.mjs';
import { capture } from './fixtures/offer-parity-cases.mjs';

const snapshot = JSON.parse(readFileSync(new URL('./fixtures/offer-parity.json', import.meta.url)));
// Browsing defaults are today + 35 days in the property or origin zone (PM decision 4). The snapshot was captured
// with fixed sample dates (stays from 2027-02-06, departures 2027-02-07); these pinned request clocks reproduce them,
// so every hash still pins the same pricing and shape.
const hotelClock = new Date('2027-01-02T12:00:00Z'); // 2027-01-02 in every hotel zone (UTC-8 to UTC+9) -> 2027-02-06
const flightClock = new Date('2027-01-03T12:00:00Z'); // 2027-01-03 in Toronto -> 2027-02-07
const clockFor = kindOrId => ({ now: String(kindOrId).startsWith('flight') ? flightClock : hotelClock });
const pinned = {
  searchOffers: (kind, input) => searchOffers(kind, input, clockFor(kind)),
  getOffer: (id, input) => getOffer(id, input, clockFor(id)),
  reprice, cancellationTerms,
  catalogPage: (kind, query) => catalogPage(kind, query, clockFor(kind)),
};
const hash = value => createHash('sha256').update(JSON.stringify(value)).digest('hex');

test('every catalog, offer, reprice, terms and paging case matches the recorded pricing snapshot', () => {
  const results = capture(pinned);
  assert.deepEqual(Object.keys(results).sort(), Object.keys(snapshot.cases).sort());
  const changed = Object.keys(results).filter(label => hash(results[label]) !== snapshot.cases[label]);
  assert.deepEqual(changed, [], 'Pricing or offer shape changed for: ' + changed.join('; '));
});

test('the documented deviations from the pre-registry adapter are only the unreachable flight paths and the page message', () => {
  for (const label of snapshot.intentionalChanges) {
    assert.match(label, /^reprice flight-[a-z-]+ (sold_out|rate_changes_then_expires)$|^page hotel \{"limit":"0"\}$/);
  }
});

test('hotel pricing is per night per stay with property fees paid separately', () => {
  const offer = getOffer('hotel-banff-pines', { startDate: '2027-03-10', endDate: '2027-03-13', guests: '2' });
  assert.equal(offer.kind, 'hotel');
  assert.equal(offer.baseMinor, 3 * 26500);
  assert.equal(offer.taxMinor, 3 * 3400);
  assert.equal(offer.totalMinor, 3 * (26500 + 3400));
  assert.equal(offer.propertyFeeMinor, 3 * 1500);
  assert.equal(offer.details.stayTotalMinor, offer.totalMinor + offer.propertyFeeMinor);
  assert.equal(offer.details.nights, 3);
  assert.equal(offer.details.guests, 2);
  assert.match(offer.terms, /less a USD 25\.00 fee\. Pay USD 45\.00 separately at the property\.$/);
});

test('flight pricing multiplies fare by legs and passengers; non-BZE routes scale with distance', () => {
  const fixture = getOffer('flight-premium', { origin: 'YYZ', destination: 'BZE', startDate: '2027-03-10', endDate: '2027-03-15', quantity: 2 });
  assert.equal(fixture.totalMinor, 4 * (53500 + 7950));
  assert.equal(fixture.details.segments.length, 2);
  const scheduled = getOffer('flight-premium', { origin: 'YVR', destination: 'HND', startDate: '2027-03-10' });
  assert.equal(scheduled.details.segments.length, 1);
  assert.equal(scheduled.unitMinor % 50, 0);
  assert.ok(scheduled.totalMinor > 53500 + 7950, 'a long-haul route prices above the base fare');
  assert.equal(scheduled.propertyFeeMinor, 0);
  assert.match(scheduled.terms, /less a USD 75\.00 fee\.$/);
});

test('nonrefundable offers expose no cancellation capability or deadline', () => {
  const offer = getOffer('flight-direct', {}, { now: flightClock });
  assert.deepEqual(offer.capabilities, ['book', 'receipt']);
  assert.equal(offer.details.cancellationDeadlineAt, undefined);
  assert.throws(() => cancellationTerms(offer), { code: 'NOT_CANCELLABLE', status: 409 });
});
