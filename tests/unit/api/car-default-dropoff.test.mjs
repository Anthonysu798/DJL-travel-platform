// PM decision 12: a car browse default (no drop-off date and no drop-off time) drops off 72 elapsed hours after the
// pick-up instant, so the default always prices as exactly 3 days, even across a DST change. The displayed drop-off
// wall time may then differ from the pick-up time by an hour (accepted). Chosen drop-offs are untouched, and the
// per-started-24-hours pricing rule is unchanged.
//
// Zone rules come from the runtime's tzdata (Node 24 ships 2026e): Toronto changes clocks every March and November;
// British Columbia's last change was the spring-forward on 2026-03-08 (permanent UTC-7 since), so its fall-back case
// uses 2025-11-02. Each case first asserts that its rental really spans an offset change, so a tzdata update that
// moves a change fails loudly here instead of silently testing a normal week.
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { getOffer, offerAt } from '../../../services/api/src/integrations/travel/catalog.mjs';
import { carPrice, car, rentalPlan } from '../../../services/api/src/integrations/travel/kinds/car.mjs';
import { localInstant, wallTime } from '../../../services/api/src/integrations/travel/shared/time.mjs';
import { quoteBody } from '../../../services/api/src/validation/requests.mjs';

const hourMs = 3_600_000;
const elapsedHours = plan => (plan.dropoffAt.getTime() - plan.pickupAt.getTime()) / hourMs;
const offsetMinutes = (instant, timeZone) => {
  const local = Date.parse(wallTime(instant, timeZone) + 'Z');
  return Math.round((local - instant.getTime()) / 60_000);
};
const fails = (run, code, field) => assert.throws(run, error => error.code === code && error.status === 400 && error.details?.field === field);

// `now` is chosen so today + 35 days in the pick-up zone is the named pick-up date (default pick-up 10:00).
const dstCases = [
  { label: 'Toronto fall-back (2026-11-01)', pickup: 'YYZ', zone: 'America/Toronto', now: '2026-09-25T15:00:00Z',
    pickupLocal: '2026-10-30T10:00:00', dropoffLocal: '2026-11-02T09:00:00', shift: -60 },
  { label: 'Toronto spring-forward (2027-03-14)', pickup: 'YYZ', zone: 'America/Toronto', now: '2027-02-05T15:00:00Z',
    pickupLocal: '2027-03-12T10:00:00', dropoffLocal: '2027-03-15T11:00:00', shift: 60 },
  { label: 'Toronto fall-back (2027-11-07)', pickup: 'YYZ', zone: 'America/Toronto', now: '2027-10-01T15:00:00Z',
    pickupLocal: '2027-11-05T10:00:00', dropoffLocal: '2027-11-08T09:00:00', shift: -60 },
  { label: 'Vancouver fall-back (2025-11-02)', pickup: 'YVR', zone: 'America/Vancouver', now: '2025-09-26T18:00:00Z',
    pickupLocal: '2025-10-31T10:00:00', dropoffLocal: '2025-11-03T09:00:00', shift: -60 },
  { label: 'Vancouver spring-forward (2026-03-08)', pickup: 'YVR', zone: 'America/Vancouver', now: '2026-01-30T18:00:00Z',
    pickupLocal: '2026-03-06T10:00:00', dropoffLocal: '2026-03-09T11:00:00', shift: 60 },
];

test('a default rental that spans a fall-back or spring-forward change in Toronto or Vancouver is exactly 72 hours, 3 days', () => {
  for (const { label, pickup, zone, now, pickupLocal, dropoffLocal, shift } of dstCases) {
    const clock = new Date(now);
    const plan = rentalPlan({ pickup }, { now: clock });
    // Precondition: the rental really spans an offset change of `shift` minutes in this runtime's tzdata.
    assert.equal(offsetMinutes(plan.dropoffAt, zone) - offsetMinutes(plan.pickupAt, zone), shift, label + ' spans a change');
    assert.equal(plan.pickupLocal, pickupLocal, label);
    assert.equal(elapsedHours(plan), 72, label);
    assert.equal(plan.rentalDays, 3, label);
    // Shown as the drop-off counter's wall time, one hour off the pick-up time (accepted by decision 12).
    assert.equal(plan.dropoffLocal, dropoffLocal, label);
    assert.deepEqual([plan.dropoffDate, plan.dropoffTime], [dropoffLocal.slice(0, 10), dropoffLocal.slice(11, 16)], label);
    assert.equal(localInstant(plan.dropoffLocal, zone).getTime(), plan.dropoffAt.getTime(), label + ' wall time round-trips');
    // The offer prices 3 days (it was 4 across a fall-back when the default kept the wall time), and its details agree.
    const offer = getOffer('car-refundable', { pickup }, { now: clock });
    assert.deepEqual([offer.details.rentalDays, offer.details.pickupLocal, offer.details.dropoffLocal, offer.details.endDate],
      [3, pickupLocal, dropoffLocal, dropoffLocal.slice(0, 10)], label);
    assert.equal(offer.details.baseMinor, 3 * 3900, label);
    assert.equal(offer.unitMinor, 3900, label);
    // Quoting the displayed values (as the clients do) keeps 72 hours and 3 days: the price does not change at quote.
    const quoted = rentalPlan(quoteBody({ offerId: 'car-refundable', startDate: plan.pickupDate, pickup, pickupDate: plan.pickupDate,
      pickupTime: plan.pickupTime, dropoffDate: plan.dropoffDate, dropoffTime: plan.dropoffTime }, clock), { required: true });
    assert.deepEqual([elapsedHours(quoted), quoted.rentalDays], [72, 3], label + ' quote');
    assert.equal(getOffer('car-refundable', quoted, { now: clock }).totalMinor, offer.totalMinor, label + ' quoted total');
  }
});

test('a normal week (no clock change) is unchanged: 10:00 to 10:00 three days later, 72 hours, 3 days', () => {
  for (const [pickup, zone, now, pickupLocal, dropoffLocal] of [
    ['YYZ', 'America/Toronto', '2026-12-07T12:00:00Z', '2027-01-11T10:00:00', '2027-01-14T10:00:00'],
    ['YVR', 'America/Vancouver', '2026-12-07T20:00:00Z', '2027-01-11T10:00:00', '2027-01-14T10:00:00'],
    ['YVR', 'America/Vancouver', '2027-03-01T20:00:00Z', '2027-04-05T10:00:00', '2027-04-08T10:00:00'],
    ['LHR', 'Europe/London', '2027-06-01T12:00:00Z', '2027-07-06T10:00:00', '2027-07-09T10:00:00'],
    ['BZE', 'America/Belize', '2027-06-01T12:00:00Z', '2027-07-06T10:00:00', '2027-07-09T10:00:00'],
  ]) {
    const plan = rentalPlan({ pickup }, { now: new Date(now) });
    assert.equal(offsetMinutes(plan.dropoffAt, zone), offsetMinutes(plan.pickupAt, zone), pickup + ' no change');
    assert.deepEqual([plan.pickupLocal, plan.dropoffLocal, plan.dropoffTime, elapsedHours(plan), plan.rentalDays],
      [pickupLocal, dropoffLocal, '10:00', 72, 3], pickup + ' ' + now);
  }
  // Every fixture prices 3 days by default.
  const now = new Date('2026-12-07T12:00:00Z');
  for (const record of car.fixtures) {
    const offer = getOffer(record.id, {}, { now });
    assert.deepEqual([offer.details.rentalDays, offer.details.baseMinor - offer.details.feeMinor], [3, 3 * record.dailyRate], record.id);
  }
});

test('a default one-way rental across zones is 72 hours too, shown in the drop-off counter zone', () => {
  // Vancouver 10:00 (UTC-7, two hours behind Toronto's EST in January 2027) + 72 hours is 12:00 in Toronto.
  const now = new Date('2026-12-07T20:00:00Z');
  const west = rentalPlan({ pickup: 'YVR', dropoff: 'YYZ' }, { now });
  assert.equal(offsetMinutes(west.pickupAt, 'America/Vancouver') - offsetMinutes(west.pickupAt, 'America/Toronto'), -120, 'zone gap');
  assert.deepEqual([west.pickupLocal, west.dropoffLocal, elapsedHours(west), west.rentalDays],
    ['2027-01-11T10:00:00', '2027-01-14T12:00:00', 72, 3]);
  const east = rentalPlan({ pickup: 'YYZ', dropoff: 'YVR' }, { now });
  assert.deepEqual([east.dropoffLocal, elapsedHours(east), east.rentalDays], ['2027-01-14T08:00:00', 72, 3]);
  // The old same-wall-time default priced Toronto to Vancouver as 74 hours, 4 days; a chosen 10:00 drop-off still does
  // (untouched), and the reverse chosen trip is 70 hours, 3 days.
  const chosenEast = rentalPlan({ pickup: 'YYZ', dropoff: 'YVR', dropoffDate: '2027-01-14', dropoffTime: '10:00' }, { now });
  assert.deepEqual([elapsedHours(chosenEast), chosenEast.rentalDays], [74, 4]);
  const chosenWest = rentalPlan({ pickup: 'YVR', dropoff: 'YYZ', dropoffDate: '2027-01-14', dropoffTime: '10:00' }, { now });
  assert.deepEqual([elapsedHours(chosenWest), chosenWest.rentalDays], [70, 3]);
  // The one-way fee still applies; the base is 3 days.
  const price = carPrice({ dailyRate: 3900 }, west);
  assert.deepEqual([price.baseMinor, price.oneWayFeeMinor], [11700, 7500]);
});

test('a late-evening pick-up dropped off by default in a zone ahead lands after midnight at the drop-off counter', () => {
  // A chosen 23:00 pick-up in Vancouver, default drop-off in Toronto: 01:00 four calendar days later, still 72 hours.
  const now = new Date('2026-12-07T20:00:00Z');
  const plan = rentalPlan({ pickup: 'YVR', dropoff: 'YYZ', pickupDate: '2027-01-11', pickupTime: '23:00' }, { now });
  assert.deepEqual([plan.dropoffLocal, elapsedHours(plan), plan.rentalDays], ['2027-01-15T01:00:00', 72, 3]);
  // A pick-up whose default drop-off is the repeated hour of a Toronto fall-back resolves to the exact instant.
  const repeated = rentalPlan({ pickup: 'YVR', dropoff: 'YYZ', pickupDate: '2027-11-03', pickupTime: '23:00' }, { now });
  assert.equal(elapsedHours(repeated), 72);
  assert.equal(repeated.rentalDays, 3);
  assert.equal(repeated.dropoffAt.toISOString(), '2027-11-07T06:00:00.000Z');
  assert.equal(repeated.dropoffLocal, '2027-11-07T01:00:00');
  // That wall time occurs twice; quoting it reads the first occurrence (71 hours), which still prices 3 started days.
  const requoted = rentalPlan({ pickup: 'YVR', dropoff: 'YYZ', pickupDate: '2027-11-03', pickupTime: '23:00',
    dropoffDate: repeated.dropoffDate, dropoffTime: repeated.dropoffTime }, { required: true });
  assert.deepEqual([elapsedHours(requoted), requoted.rentalDays], [71, 3]);
});

test('chosen drop-offs are untouched: an explicit date, time or both keep their wall time and price by started 24 hours', () => {
  const now = new Date('2026-12-07T12:00:00Z');
  // Across the 2027-11-07 Toronto fall-back, 10:00 to 10:00 three days later is 73 hours: 4 started days, as before.
  const span = { pickup: 'YYZ', pickupDate: '2027-11-05', pickupTime: '10:00' };
  const both = rentalPlan({ ...span, dropoffDate: '2027-11-08', dropoffTime: '10:00' }, { now });
  assert.deepEqual([both.dropoffLocal, elapsedHours(both), both.rentalDays], ['2027-11-08T10:00:00', 73, 4]);
  // Only the date chosen: the time defaults to the pick-up time (unchanged rule), still 73 hours.
  const dateOnly = rentalPlan({ ...span, dropoffDate: '2027-11-08' }, { now });
  assert.deepEqual([dateOnly.dropoffLocal, elapsedHours(dateOnly), dateOnly.rentalDays], ['2027-11-08T10:00:00', 73, 4]);
  // The legacy endDate alias counts as a chosen date.
  const legacy = rentalPlan({ ...span, endDate: '2027-11-08' }, { now });
  assert.deepEqual([legacy.dropoffLocal, legacy.rentalDays], ['2027-11-08T10:00:00', 4]);
  // Only the time chosen: the date defaults to pick-up + 3 calendar days (unchanged rule).
  const timeOnly = rentalPlan({ ...span, dropoffTime: '09:00' }, { now });
  assert.deepEqual([timeOnly.dropoffLocal, elapsedHours(timeOnly), timeOnly.rentalDays], ['2027-11-08T09:00:00', 72, 3]);
  const timeOnlyLater = rentalPlan({ ...span, dropoffTime: '12:00' }, { now });
  assert.deepEqual([timeOnlyLater.dropoffLocal, timeOnlyLater.rentalDays], ['2027-11-08T12:00:00', 4]);
  // Spring-forward with a chosen drop-off: 71 hours, 3 started days.
  const spring = rentalPlan({ pickup: 'YYZ', pickupDate: '2027-03-12', pickupTime: '10:00', dropoffDate: '2027-03-15', dropoffTime: '10:00' }, { now });
  assert.deepEqual([elapsedHours(spring), spring.rentalDays], [71, 3]);
  // Search (required) never takes the default: a missing drop-off is still refused.
  fails(() => rentalPlan({ pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffTime: '10:00' }, { required: true }),
    'INVALID_DATES', 'dropoffDate');
  fails(() => rentalPlan({ pickup: 'YYZ', pickupDate: '2027-02-06', pickupTime: '10:00', dropoffDate: '2027-02-09' }, { required: true }),
    'INVALID_DATES', 'dropoffTime');
  // Chosen values are still validated, and in the same order as before (a bad drop-off before counter hours).
  fails(() => rentalPlan({ ...span, dropoffDate: '2027-02-30' }, { now }), 'INVALID_DATES', 'dropoffDate');
  fails(() => rentalPlan({ ...span, pickupTime: '06:00', dropoffDate: 'soon' }, { now }), 'INVALID_DATES', 'dropoffDate');
  fails(() => rentalPlan({ ...span, dropoffTime: '9am' }, { now }), 'INVALID_DATES', 'dropoffTime');
  fails(() => rentalPlan({ pickup: 'YYZ', pickupDate: '2027-03-11', pickupTime: '10:00', dropoffDate: '2027-03-14', dropoffTime: '02:30' }, { now }),
    'INVALID_DATES', 'dropoffTime');
  // An empty drop-off value is absent (the default applies), as for every other browse field.
  const empty = rentalPlan({ ...span, dropoffDate: '', dropoffTime: '' }, { now });
  assert.deepEqual([elapsedHours(empty), empty.rentalDays, empty.dropoffLocal], [72, 3, '2027-11-08T09:00:00']);
  // A default pick-up outside counter hours is still refused before any drop-off is derived.
  fails(() => rentalPlan({ pickup: 'YYZ', pickupTime: '06:59' }, { now }), 'OUTSIDE_COUNTER_HOURS', 'pickupTime');
});

test('the default offer stays in the free tier and its deadline is 24 hours before the pick-up instant', () => {
  for (const { label, pickup, now } of dstCases) {
    const clock = new Date(now);
    const offer = offerAt(getOffer('car-refundable', { pickup }, { now: clock }), clock);
    const pickupAt = localInstant(offer.details.pickupLocal, offer.details.pickupZone);
    assert.deepEqual(offer.details.cancellation,
      { tier: 'free', feeMinor: 0, deadlineAt: new Date(pickupAt.getTime() - 24 * hourMs).toISOString(), lateFeeMinor: 1500 }, label);
  }
});
