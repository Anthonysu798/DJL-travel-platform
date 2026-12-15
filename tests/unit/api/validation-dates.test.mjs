import assert from 'node:assert/strict';
import { test } from 'node:test';
import { assertNotPast, assertTravelWindow, calendarDate, latestZone, maxAheadDays, todayIn } from '../../../services/api/src/validation/dates.mjs';

const now = new Date('2026-12-07T12:00:00Z');

test('todayIn reads the calendar date in a zone', () => {
  assert.equal(todayIn('Asia/Tokyo', new Date('2026-12-07T16:00:00Z')), '2026-12-08');
  assert.equal(todayIn('America/Vancouver', new Date('2026-12-08T03:00:00Z')), '2026-12-07');
  assert.equal(todayIn(latestZone, new Date('2026-12-08T11:00:00Z')), '2026-12-07');
});

test('calendarDate rejects impossible and malformed dates with the field', () => {
  assert.equal(calendarDate('2028-02-29', 'startDate'), '2028-02-29');
  for (const value of ['2027-02-29', '2027-13-01', '27-01-01', '2027-1-01', '', undefined, 20270101]) {
    assert.throws(() => calendarDate(value, 'endDate'), { code: 'INVALID_DATES', details: { field: 'endDate' } }, String(value));
  }
});

test('a date is past only once it has passed in the zone used', () => {
  assertNotPast('2026-12-07', now);
  assertNotPast('2026-12-06', new Date('2026-12-07T11:00:00Z'));
  assert.throws(() => assertNotPast('2026-12-06', now), { code: 'INVALID_DATES', message: 'Choose a date that has not passed.' });
  assert.throws(() => assertNotPast('2026-12-07', new Date('2026-12-07T16:00:00Z'), { zone: 'Asia/Tokyo' }), { code: 'INVALID_DATES' });
});

test('travel windows: past start, more than 550 days ahead, span limits', () => {
  assertTravelWindow({ start: '2026-12-07', end: '2026-12-08', now, maxSpanDays: 30 });
  assert.equal(maxAheadDays, 550);
  assertTravelWindow({ start: '2028-06-09', now });
  assert.throws(() => assertTravelWindow({ start: '2026-12-01', now }), { code: 'INVALID_DATES', details: { field: 'startDate' } });
  assert.throws(() => assertTravelWindow({ start: '2028-06-11', now }), { code: 'INVALID_DATES', message: 'Choose dates within the next 18 months.' });
  assert.throws(() => assertTravelWindow({ start: '2028-06-09', end: '2028-06-10', now }),
    { code: 'INVALID_DATES', message: 'Choose dates within the next 18 months.', details: { field: 'endDate' } });
  assertTravelWindow({ start: '2028-06-09', end: '2028-06-10', now, maxSpanDays: 30 });
  assert.throws(() => assertTravelWindow({ start: '2027-01-01', end: '2027-02-01', now, maxSpanDays: 30, spanMessage: 'Choose a stay of 1 to 30 nights.' }),
    { code: 'INVALID_DATES', message: 'Choose a stay of 1 to 30 nights.', details: { field: 'endDate' } });
  assertTravelWindow({ start: '2027-01-01', end: '2027-01-31', now, maxSpanDays: 30 });
  assert.throws(() => assertTravelWindow({ start: '2027-01-01', end: '2028-01-02', now, maxSpanDays: 365 }), { code: 'INVALID_DATES' });
  assert.throws(() => assertTravelWindow({ start: '2027-01-01', end: '2027-01-32', now }), { code: 'INVALID_DATES', details: { field: 'endDate' } });
  // Order rules belong to the kind builders, which keep their established messages.
  assertTravelWindow({ start: '2027-01-05', end: '2027-01-01', now, maxSpanDays: 30 });
});
