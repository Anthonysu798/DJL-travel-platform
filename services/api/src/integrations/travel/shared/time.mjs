import { ServiceError } from '../../../errors.mjs';

export const dayMs = 86_400_000;
const dateFormat = /^\d{4}-\d{2}-\d{2}$/;

// An omitted supplier limit leaves the application's shorter deadlines in
// force. An explicitly invalid limit never grants a new validity window.
export function offerExpiryMs(value) {
  if (value == null) return Infinity;
  if (typeof value !== 'string' ||
      !/^\d{4}-\d{2}-\d{2}T(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d(?:\.\d+)?(?:Z|[+-]\d\d:\d\d)$/.test(value)) return -Infinity;
  const time = Date.parse(value);
  if (!Number.isFinite(time)) return -Infinity;
  const date = value.slice(0, 10);
  return new Date(date + 'T00:00:00Z').toISOString().startsWith(date) ? time : -Infinity;
}

// Parses a calendar date (YYYY-MM-DD) to UTC midnight milliseconds, rejecting impossible dates.
export function day(value) {
  const time = Date.parse(value + 'T00:00:00Z');
  if (typeof value !== 'string' || !dateFormat.test(value) || !Number.isFinite(time) ||
      new Date(time).toISOString().slice(0, 10) !== value) {
    throw new ServiceError('INVALID_DATES', 400, 'Enter valid local travel dates.');
  }
  return time;
}

export function plusDays(value, count) {
  return new Date(day(value) + count * dayMs).toISOString().slice(0, 10);
}

// Formats an instant as an ISO local date-time (no offset) in the given IANA zone.
export function wallTime(instant, timeZone) {
  return new Intl.DateTimeFormat('sv-SE', { timeZone, dateStyle: 'short', timeStyle: 'medium', hourCycle: 'h23' })
    .format(instant).replace(' ', 'T');
}

// The calendar date (YYYY-MM-DD) in an IANA zone at an instant.
export function localDate(instant, timeZone) {
  return wallTime(instant, timeZone).slice(0, 10);
}

// Browsing without dates shows a sample trip this many days after today (search and quotes never fall back to it).
export const browseLeadDays = 35;

/**
 * The browsing start date: today in `timeZone` (the pick-up counter, property or origin airport) plus
 * browseLeadDays, read from the request clock `now` (config.now, pinned by DJL_FIXED_CLOCK and in tests).
 * The wall clock is never read here, so a caller that needs a default must pass its clock.
 */
export function browseStartDate(now, timeZone) {
  if (!(now instanceof Date) || !Number.isFinite(now.getTime())) {
    throw new TypeError('A browsing default date needs the request clock (now).');
  }
  return plusDays(localDate(now, timeZone), browseLeadDays);
}

// Converts an ISO local date-time in an IANA zone to the corresponding instant.
export function localInstant(localTime, timeZone) {
  const formatter = new Intl.DateTimeFormat('en-CA', {
    timeZone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit',
    second: '2-digit', hourCycle: 'h23',
  });
  const target = Date.parse(localTime + 'Z');
  let guess = target;
  for (let attempt = 0; attempt < 3; attempt++) {
    const parts = Object.fromEntries(formatter.formatToParts(guess).map(part => [part.type, part.value]));
    const observed = Date.parse(`${parts.year}-${parts.month}-${parts.day}T${parts.hour}:${parts.minute}:${parts.second}Z`);
    if (observed === target) return new Date(guess);
    guess += target - observed;
  }
  throw new ServiceError('INVALID_DATES', 400, 'The provider time is unavailable.');
}

export function localDuration(departure, departureZone, arrival, arrivalZone) {
  return (localInstant(arrival, arrivalZone) - localInstant(departure, departureZone)) / 60_000;
}
