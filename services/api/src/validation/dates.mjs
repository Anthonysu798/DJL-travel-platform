import { day, dayMs } from '../integrations/travel/shared/time.mjs';
import { invalid } from './schema.mjs';

// The zone whose calendar runs last (UTC-12). A date before "today" there has passed everywhere.
export const latestZone = 'Etc/GMT+12';
export const maxAheadDays = 550;

const formatters = new Map();

// Today's calendar date (YYYY-MM-DD) in an IANA zone at instant `now`.
export function todayIn(zone, now) {
  if (!formatters.has(zone)) {
    formatters.set(zone, new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' }));
  }
  return formatters.get(zone).format(now);
}

// A real YYYY-MM-DD calendar date, or INVALID_DATES naming the field.
export function calendarDate(value, field) {
  try {
    day(value);
  } catch {
    throw invalid('INVALID_DATES', 'Enter valid local travel dates.', field);
  }
  return value;
}

export function assertNotPast(date, now, { zone = latestZone, field } = {}) {
  if (date < todayIn(zone, now)) throw invalid('INVALID_DATES', 'Choose a date that has not passed.', field);
}

/**
 * Validates a travel window the client chose. Order rules (end after start, minimum length) stay with
 * the kind's offer builder so their established messages are unchanged.
 * @param {{start: string, end?: string, now: Date, zone?: string, maxSpanDays?: number, spanMessage?: string,
 *          startField?: string, endField?: string}} window
 */
export function assertTravelWindow({ start, end, now, zone = latestZone, maxSpanDays, spanMessage, startField = 'startDate', endField = 'endDate' }) {
  calendarDate(start, startField);
  if (end !== undefined) calendarDate(end, endField);
  assertNotPast(start, now, { zone, field: startField });
  const horizon = Date.parse(todayIn(zone, now) + 'T00:00:00Z') + maxAheadDays * dayMs;
  const tooFar = message => invalid('INVALID_DATES', message, startField);
  if (day(start) > horizon) throw tooFar('Choose dates within the next 18 months.');
  if (end !== undefined && day(end) > horizon + (maxSpanDays ?? 0) * dayMs) {
    throw invalid('INVALID_DATES', 'Choose dates within the next 18 months.', endField);
  }
  if (end !== undefined && maxSpanDays !== undefined && (day(end) - day(start)) / dayMs > maxSpanDays) {
    throw invalid('INVALID_DATES', spanMessage ?? `Choose dates at most ${maxSpanDays} days apart.`, endField);
  }
}
