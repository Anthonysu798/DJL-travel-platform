import assert from 'node:assert/strict';
import { test } from 'node:test';
import { cancellationTerms, getOffer } from '../../../services/api/src/integrations/travel/mock.mjs';
import { flight } from '../../../services/api/src/integrations/travel/kinds/flight.mjs';
import { hotel } from '../../../services/api/src/integrations/travel/kinds/hotel.mjs';
import { localInstant, wallTime } from '../../../services/api/src/integrations/travel/shared/time.mjs';

test('hotel deadline is 15:00 hotel-local time on the day before check-in', () => {
  const offer = getOffer('hotel-toronto-harbourfront', { startDate: '2027-07-10', endDate: '2027-07-12' });
  const terms = cancellationTerms(offer);
  assert.equal(terms.feeMinor, 2500);
  assert.equal(terms.deadline.toISOString(), '2027-07-09T19:00:00.000Z');
  assert.equal(offer.details.cancellationDeadline, '2027-07-09T15:00:00');
  assert.equal(offer.details.cancellationTimeZone, 'America/Toronto');
  assert.equal(offer.details.cancellationDeadlineAt, terms.deadline.toISOString());
});

test('hotel deadline follows the zone across a DST change and month boundary', () => {
  // Toronto switches to daylight time on 2027-03-14; the deadline day is in standard time.
  const offer = getOffer('hotel-toronto-harbourfront', { startDate: '2027-03-15', endDate: '2027-03-16' });
  assert.equal(cancellationTerms(offer).deadline.toISOString(), '2027-03-14T19:00:00.000Z');
  const tokyo = getOffer('hotel-tokyo-garden', { startDate: '2027-04-01', endDate: '2027-04-02' });
  assert.equal(cancellationTerms(tokyo).deadline.toISOString(), '2027-03-31T06:00:00.000Z');
});

test('flight deadline is 24 hours before the first local departure', () => {
  const offer = getOffer('flight-overnight', { origin: 'YYZ', destination: 'BZE', startDate: '2027-02-07' });
  const terms = cancellationTerms(offer);
  assert.equal(terms.feeMinor, 7500);
  assert.equal(offer.details.segments[0].departureLocal, '2027-02-07T22:30:00');
  assert.equal(terms.deadline.toISOString(), '2027-02-07T03:30:00.000Z');
  assert.equal(offer.details.cancellationDeadline, '2027-02-06T22:30:00');
  assert.equal(offer.details.cancellationTimeZone, 'America/Toronto');
});

test('kind modules compute terms from details alone', () => {
  assert.equal(hotel.cancellationTerms({ checkIn: '2027-01-01', timeZone: 'Europe/London' }).deadline.toISOString(), '2026-12-31T15:00:00.000Z');
  const segments = [{ departureLocal: '2027-06-01T08:00:00', departureTimeZone: 'Asia/Tokyo' }];
  assert.equal(flight.cancellationTerms({ segments }).deadline.toISOString(), '2027-05-30T23:00:00.000Z');
});

test('local time helpers round-trip through zones and reject impossible local times', () => {
  const instant = localInstant('2027-11-07T01:30:00', 'America/Vancouver');
  assert.equal(wallTime(instant, 'America/Vancouver'), '2027-11-07T01:30:00');
  assert.throws(() => localInstant('2027-03-14T02:30:00', 'America/Toronto'), { code: 'INVALID_DATES' });
});
