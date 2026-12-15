// Travel dates relative to today, so suites and qa fixtures never rot as the calendar moves past a fixed date
// (the API refuses past dates and anything beyond its 550-day booking horizon).
import { addDays, zoneDate } from './cars.mjs';

export { addDays };

/** Today plus `days` as YYYY-MM-DD in an IANA zone (UTC by default). */
export function daysFromToday(days, { now = new Date(), zone = 'UTC' } = {}) {
  if (!Number.isInteger(days)) throw new Error('Choose a whole number of days.');
  return addDays(zoneDate(now, zone), days);
}

/** Whole days from one YYYY-MM-DD date to another. */
export function daysBetween(from, to) {
  for (const date of [from, to]) if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date))) throw new Error('Expected a YYYY-MM-DD date.');
  return Math.round((Date.parse(to + 'T00:00:00Z') - Date.parse(from + 'T00:00:00Z')) / 86_400_000);
}

/**
 * Move an offer's sample dates ({startDate, endDate?}) to `lead` days from today, keeping the length of the
 * stay or trip. A sample without endDate (a one-way flight) stays without one.
 */
export function shiftedDates(sample = {}, { now = new Date(), lead = 35, zone = 'UTC' } = {}) {
  if (!Number.isInteger(lead) || lead < 2 || lead > 500) throw new Error('Choose a lead time of 2 to 500 days.');
  const startDate = daysFromToday(lead, { now, zone });
  if (!sample.endDate) return { startDate };
  const length = sample.startDate ? daysBetween(sample.startDate, sample.endDate) : 1;
  if (length < 1) throw new Error('The sample end date must follow its start date.');
  return { startDate, endDate: addDays(startDate, length) };
}

/** Hotel and flight search query strings `lead` days ahead (2 nights for a stay, one-way for a flight). */
export function relativeSearches({ now = new Date(), lead = 35 } = {}) {
  const stay = shiftedDates({ startDate: '2000-01-01', endDate: '2000-01-03' }, { now, lead });
  const flight = shiftedDates({}, { now, lead });
  return {
    stay,
    flight,
    hotelQuery: `startDate=${stay.startDate}&endDate=${stay.endDate}&guests=2`,
    flightQuery: `origin=YYZ&destination=BZE&startDate=${flight.startDate}&guests=1&journey=one-way&cabin=economy`,
  };
}

/**
 * Every travel date the traveler browser suites type or expect, derived from one base so the intended
 * relationships survive the calendar moving on:
 *   stay        2 nights, `lead` days ahead (hotel searches and the privacy journey)
 *   shortStay   1 night from the same check-in (the lost-response checkout)
 *   flight      round trip `lead` + 35 days ahead, 4 days long; `returnBeforeDeparture` is the day before
 *               departure, so "return before departure" is always invalid
 *   accountStay 2 nights `lead` + 42 days ahead (sign-up and cross-client bookings, apart from the stay above)
 * All dates are YYYY-MM-DD in UTC and stay between 2 and 550 days ahead (the API refuses past dates and its
 * booking horizon is 550 days).
 */
export function travelPlan({ now = new Date(), lead = 35 } = {}) {
  if (!Number.isInteger(lead) || lead < 2 || lead > 450) throw new Error('Choose a lead time of 2 to 450 days.');
  const stayStart = daysFromToday(lead, { now });
  const flightStart = daysFromToday(lead + 35, { now });
  const accountStart = daysFromToday(lead + 42, { now });
  return {
    stay: { startDate: stayStart, endDate: addDays(stayStart, 2) },
    shortStay: { startDate: stayStart, endDate: addDays(stayStart, 1) },
    flight: { startDate: flightStart, endDate: addDays(flightStart, 4), returnBeforeDeparture: addDays(flightStart, -1) },
    accountStay: { startDate: accountStart, endDate: addDays(accountStart, 2) },
  };
}

/** The UTC offset label of a zone at an instant, e.g. "GMT-05:00". */
function offsetAt(instant, zone) {
  return new Intl.DateTimeFormat('en-US', { timeZone: zone, timeZoneName: 'longOffset' })
    .formatToParts(instant).find(part => part.type === 'timeZoneName').value;
}

/**
 * The local day before the next spring-forward daylight-saving change in `zone` that is at least `minLead`
 * days from today (America/Toronto: the Saturday before the second Sunday in March). An overnight flight on
 * this date lands after the change. Throws for a zone without one in the next 400 days.
 */
export function dstEve({ now = new Date(), zone = 'America/Toronto', minLead = 7 } = {}) {
  if (!Number.isInteger(minLead) || minLead < 2 || minLead > 150) throw new Error('Choose a minimum lead of 2 to 150 days.');
  const minutes = label => {
    const match = /GMT([+-])(\d{2}):(\d{2})/.exec(label);
    return match ? (match[1] === '-' ? -1 : 1) * (Number(match[2]) * 60 + Number(match[3])) : 0;
  };
  for (let days = minLead; days <= minLead + 400; days++) {
    const date = daysFromToday(days, { now, zone });
    const noon = Date.parse(date + 'T12:00:00Z');
    if (minutes(offsetAt(new Date(noon + 86_400_000), zone)) > minutes(offsetAt(new Date(noon), zone))) return date;
  }
  throw new Error('No daylight-saving change ahead in ' + zone + '.');
}

/** A YYYY-MM-DD date as the web shows it inside longer dates: "Mar 13, 2027". */
export function shortDate(date) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date))) throw new Error('Expected a YYYY-MM-DD date.');
  return new Intl.DateTimeFormat('en-US', { month: 'short', day: 'numeric', year: 'numeric', timeZone: 'UTC' })
    .format(new Date(date + 'T00:00:00Z'));
}
