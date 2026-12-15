// Unit tests for relative travel dates (lib/dates.mjs).
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { addDays, daysBetween, daysFromToday, dstEve, relativeSearches, shiftedDates, shortDate, travelPlan } from './dates.mjs';

const now = new Date('2026-12-07T12:00:00Z');

test('days from today follow the zone and cross months and years', () => {
  assert.equal(daysFromToday(35, { now }), '2027-01-11');
  assert.equal(daysFromToday(0, { now: new Date('2027-01-01T03:00:00Z'), zone: 'America/Toronto' }), '2026-12-31');
  assert.equal(daysFromToday(-1, { now }), '2026-12-06');
  assert.throws(() => daysFromToday(1.5, { now }), /whole number/);
});

test('days between dates, and malformed dates refused', () => {
  assert.equal(daysBetween('2027-02-06', '2027-02-08'), 2);
  assert.equal(daysBetween('2027-03-13', '2027-03-13'), 0);
  assert.throws(() => daysBetween('2027/02/06', '2027-02-08'), /YYYY-MM-DD/);
});

test('sample dates move to the lead time and keep their length; one-way samples stay one-way', () => {
  assert.deepEqual(shiftedDates({ startDate: '2027-02-06', endDate: '2027-02-07' }, { now }), { startDate: '2027-01-11', endDate: '2027-01-12' });
  assert.deepEqual(shiftedDates({ startDate: '2027-03-13', endDate: '2027-03-17' }, { now, lead: 40 }), { startDate: '2027-01-16', endDate: '2027-01-20' });
  assert.deepEqual(shiftedDates({ startDate: '2027-02-07' }, { now }), { startDate: '2027-01-11' });
  assert.deepEqual(shiftedDates(undefined, { now }), { startDate: '2027-01-11' });
});

test('unsafe leads and reversed samples are refused', () => {
  assert.throws(() => shiftedDates({}, { now, lead: 1 }), /lead time/);
  assert.throws(() => shiftedDates({}, { now, lead: 600 }), /lead time/);
  assert.throws(() => shiftedDates({ startDate: '2027-02-07', endDate: '2027-02-07' }, { now }), /must follow/);
});

test('relative search queries never carry a fixed 2027 fixture date', () => {
  const { hotelQuery, flightQuery } = relativeSearches({ now });
  assert.equal(hotelQuery, 'startDate=2027-01-11&endDate=2027-01-13&guests=2');
  assert.equal(flightQuery, 'origin=YYZ&destination=BZE&startDate=2027-01-11&guests=1&journey=one-way&cabin=economy');
  const later = relativeSearches({ now: new Date('2028-06-01T12:00:00Z') });
  assert.match(later.hotelQuery, /startDate=2028-07-06&endDate=2028-07-08/);
});

test('the travel plan keeps its relationships from one base', () => {
  const plan = travelPlan({ now });
  assert.deepEqual(plan, {
    stay: { startDate: '2027-01-11', endDate: '2027-01-13' },
    shortStay: { startDate: '2027-01-11', endDate: '2027-01-12' },
    flight: { startDate: '2027-02-15', endDate: '2027-02-19', returnBeforeDeparture: '2027-02-14' },
    accountStay: { startDate: '2027-02-22', endDate: '2027-02-24' },
  });
  // Across a year end and a leap day.
  const later = travelPlan({ now: new Date('2028-01-20T23:30:00Z') });
  assert.deepEqual(later.stay, { startDate: '2028-02-24', endDate: '2028-02-26' });
  assert.equal(later.flight.returnBeforeDeparture, '2028-03-29');
  assert.throws(() => travelPlan({ now, lead: 1 }), /lead time/);
  assert.throws(() => travelPlan({ now, lead: 451 }), /lead time/);
});

test('the DST eve is the Toronto day before spring-forward, at least the minimum lead ahead', () => {
  assert.equal(dstEve({ now }), '2027-03-13');
  // Too close to this year's change: the next year's.
  assert.equal(dstEve({ now: new Date('2027-03-10T12:00:00Z') }), '2028-03-11');
  assert.equal(dstEve({ now: new Date('2027-03-01T12:00:00Z'), minLead: 7 }), '2027-03-13');
  assert.equal(dstEve({ now: new Date('2027-03-10T12:00:00Z'), zone: 'Europe/Paris' }), '2027-03-27');
  assert.throws(() => dstEve({ now, zone: 'America/Belize' }), /No daylight-saving change/);
  assert.throws(() => dstEve({ now, minLead: 1 }), /minimum lead/);
});

test('short dates read like the web shows them', () => {
  assert.equal(shortDate('2027-03-13'), 'Mar 13, 2027');
  assert.equal(shortDate(addDays('2027-12-31', 1)), 'Jan 1, 2028');
  assert.throws(() => shortDate('13/03/2027'), /YYYY-MM-DD/);
});

// These run on the real clock (or a shifted one, see the module notes), never a fixed `now`.
test('on today\'s clock every suite date is ahead, inside the booking horizon, and keeps its order', () => {
  const today = daysFromToday(0);
  const ahead = date => daysBetween(today, date);
  const plan = travelPlan();
  const dates = [...Object.values(plan).flatMap(Object.values), dstEve(), ...Object.values(relativeSearches().stay)];
  for (const date of dates) {
    assert.ok(ahead(date) >= 2, date + ' is not at least 2 days ahead of ' + today);
    assert.ok(ahead(date) <= 550, date + ' is beyond the 550-day horizon from ' + today);
  }
  assert.ok(plan.flight.returnBeforeDeparture < plan.flight.startDate);
  assert.equal(daysBetween(plan.stay.startDate, plan.stay.endDate), 2);
  assert.equal(daysBetween(plan.shortStay.startDate, plan.shortStay.endDate), 1);
  assert.equal(daysBetween(plan.flight.startDate, plan.flight.endDate), 4);
  assert.ok(ahead(dstEve()) >= 7);
});

// A fixed calendar date in suite source: an ISO date (2027-02-06), a slash date (2027/02/06), a human date
// (Feb 6, 2027) or a Date built from literal numbers (new Date(2027, 1, 6), Date.UTC(2027, 1, 6)).
const FIXED_DATE = new RegExp([
  String.raw`\b20\d\d-\d\d-\d\d\b`,
  String.raw`\b20\d\d\/\d{1,2}\/\d{1,2}\b`,
  String.raw`\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]* \d{1,2}, 20\d\d\b`,
  String.raw`\b(?:new\s+Date|Date\.UTC)\(\s*(?:19|20)\d\d\s*,\s*\d{1,2}\b`,
].join('|'));

test('the fixed-date detector catches ISO, slash, human and numeric Date literals and passes relative code', () => {
  for (const line of ["const day = '2027-02-06';", "fill('2027/02/06')", "fill('2027/2/6')", 'expect(Feb 6, 2027)', 'Sunday, February 7, 2027',
    'const d = new Date(2027, 1, 6);', 'new Date(2027,1,6,10)', 'new Date( 2027 , 0 , 31 )', 'Date.UTC(2027, 1, 6)', 'new Date(1999, 11, 31)']) {
    assert.match(line, FIXED_DATE, line);
  }
  for (const line of ['const plan = travelPlan();', 'new Date()', 'new Date(Date.now() + 86_400_000)', 'new Date(now.getTime())',
    'new Date(2_000)', 'new Date(year, month, day)', "daysFromToday(35, { now })", 'timeout: 2027', '3/4 of the page', 'ratio 1/2/3']) {
    assert.doesNotMatch(line, FIXED_DATE, line);
  }
});

test('the traveler browser suites carry no fixed calendar date', () => {
  const suites = ['traveler.mjs', 'focus-after-filter.mjs', 'sign-up.mjs', 'privacy.mjs', 'flight-and-retry.mjs', 'cross-client.mjs',
    'cancellation-cards.mjs', 'purchase-replay.mjs',
    '../reviewer/responsive-browser.mjs', '../reviewer/browser-loading.mjs'];
  const fixed = FIXED_DATE;
  for (const name of suites) {
    const text = readFileSync(fileURLToPath(new URL('../' + name, import.meta.url)), 'utf8');
    const line = text.split('\n').findIndex(row => fixed.test(row));
    assert.equal(line, -1, `${name}:${line + 1} still has a fixed date`);
    // browser-loading.mjs opens the hotel list without dates; every other suite types travel dates.
    if (!name.endsWith('browser-loading.mjs')) assert.match(text, /lib\/dates\.mjs/, name + ' should take its dates from lib/dates.mjs');
  }
});
