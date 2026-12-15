import assert from 'node:assert/strict';
import { test } from 'node:test';
import { catalogPage, sortKeys } from '../../../services/api/src/modules/catalog/page.mjs';

const ids = page => page.items.map(offer => offer.id);
// The request clock: browsing defaults are dated from it (today + 35 days in the property or origin zone).
const now = new Date('2026-12-07T12:00:00Z');

test('price sort ascends with an id tiebreak; rating descends; duration ascends', () => {
  const byPrice = catalogPage('hotel', { sort: 'price', limit: '50' }, { now }).items;
  for (let index = 1; index < byPrice.length; index++) {
    const [previous, current] = [byPrice[index - 1], byPrice[index]];
    assert.ok(previous.totalMinor < current.totalMinor ||
      (previous.totalMinor === current.totalMinor && previous.id.localeCompare(current.id) < 0));
  }
  const byRating = catalogPage('hotel', { sort: 'rating', limit: '50' }, { now }).items.map(offer => offer.details.rating);
  assert.deepEqual(byRating, [...byRating].sort((first, second) => second - first));
  const byDuration = catalogPage('flight', { sort: 'duration' }, { now }).items.map(offer => offer.details.durationMinutes);
  assert.deepEqual(byDuration, [...byDuration].sort((first, second) => first - second));
  assert.deepEqual(sortKeys, ['recommended', 'price', 'price_desc', 'rating', 'duration']);
  const highest = catalogPage('hotel', { sort: 'price_desc', limit: '50' }, { now }).items.map(offer => offer.totalMinor);
  assert.deepEqual(highest, [...highest].sort((first, second) => second - first));
});

test('recommended keeps fixture order; refundable, cabin and stops filters apply', () => {
  assert.equal(ids(catalogPage('hotel', { sort: 'recommended' }, { now }))[0], 'hotel-refund');
  assert.ok(catalogPage('hotel', { refundable: 'true', limit: '50' }, { now }).items.every(offer => offer.capabilities.includes('cancel')));
  assert.deepEqual(ids(catalogPage('flight', { cabin: 'business' }, { now })), ['flight-business']);
  assert.deepEqual(ids(catalogPage('flight', { cabin: 'economy' }, { now })),
    ['flight-overnight', 'flight-direct', 'flight-risk-decline', 'flight-return-unavailable', 'flight-risk']);
  assert.equal(catalogPage('flight', { cabin: 'any' }, { now }).items.length, 7);
  assert.ok(!ids(catalogPage('flight', { stops: '0' }, { now })).includes('flight-overnight'));
  assert.ok(ids(catalogPage('flight', { stops: '1' }, { now })).includes('flight-overnight'));
});

test('limits outside 1..50 are INVALID_PAGE', () => {
  for (const limit of ['0', '51', 'x', '1.5', '']) {
    assert.throws(() => catalogPage('hotel', { limit }, { now }), { code: 'INVALID_PAGE', status: 400 }, limit);
  }
  assert.equal(catalogPage('hotel', { limit: '50' }, { now }).items.length, 20);
});

test('cursor paging returns the next page and an unknown cursor is unavailable', () => {
  const first = catalogPage('hotel', { limit: '8' }, { now });
  assert.equal(first.items.length, 8);
  assert.equal(first.nextCursor, first.items.at(-1).id);
  const second = catalogPage('hotel', { limit: '8', cursor: first.nextCursor }, { now });
  const third = catalogPage('hotel', { limit: '8', cursor: second.nextCursor }, { now });
  assert.equal(third.nextCursor, null);
  assert.equal(new Set([...ids(first), ...ids(second), ...ids(third)]).size, 20);
  assert.throws(() => catalogPage('hotel', { cursor: 'missing' }, { now }), { code: 'NOT_FOUND', status: 404 });
});

test('an unregistered kind fails closed', () => {
  assert.throws(() => catalogPage('boat', {}, { now }), { code: 'UNSUPPORTED_KIND' });
});
