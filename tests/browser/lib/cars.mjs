// Pure helpers for the car rental browser suites (tests/browser/cars.mjs and staff-cars.mjs).
// Dates are computed from the real clock so the journeys never age out of the 550-day booking horizon,
// and every check of "no personal data in a URL" goes through one function.

const DAY_MS = 86_400_000;

/** The calendar date (YYYY-MM-DD) of `now` in an IANA zone. */
export function zoneDate(now, zone) {
  return new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit' }).format(now);
}

/** A YYYY-MM-DD date plus a number of calendar days. */
export function addDays(date, days) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(String(date))) throw new Error('Expected a YYYY-MM-DD date.');
  return new Date(Date.parse(date + 'T00:00:00Z') + days * DAY_MS).toISOString().slice(0, 10);
}

/**
 * A rental window `lead` days after today in the pick-up zone, `days` long, at 10:00 counter time.
 * The defaults (35 days ahead, 3 days long) sit inside the free cancellation tier and the horizon.
 */
export function rentalWindow(now = new Date(), { zone = 'America/Toronto', lead = 35, days = 3, time = '10:00' } = {}) {
  if (!Number.isInteger(lead) || lead < 2 || lead > 500) throw new Error('Choose a lead time of 2 to 500 days.');
  if (!Number.isInteger(days) || days < 1) throw new Error('Choose a rental of at least one day.');
  const pickupDate = addDays(zoneDate(now, zone), lead);
  return { pickupDate, pickupTime: time, dropoffDate: addDays(pickupDate, days), dropoffTime: time };
}

/** The wall clock of an instant in an IANA zone: { date: YYYY-MM-DD, time: HH:MM } (24-hour). */
export function zoneClock(now, zone) {
  const parts = Object.fromEntries(new Intl.DateTimeFormat('en-CA', { timeZone: zone, year: 'numeric', month: '2-digit', day: '2-digit',
    hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(now).map(part => [part.type, part.value]));
  return { date: `${parts.year}-${parts.month}-${parts.day}`, time: `${parts.hour}:${parts.minute}` };
}

// Pick-up counters take half-hour slots from 07:00 to 23:00 local time (services/api car kind, web time select).
const COUNTER_OPEN = 7 * 60;
const COUNTER_CLOSE = 23 * 60;

/**
 * A late-tier rental: the first counter slot at least `minLeadMinutes` after `now` in the pick-up zone, `days`
 * long. However late in the day the run starts, that slot is always under 24 hours away (at most about 9.5 hours
 * with the 90-minute default), so the booking is inside the late cancellation tier from the moment it is made.
 */
export function lateWindow(now = new Date(), { zone = 'America/Toronto', minLeadMinutes = 90, days = 2 } = {}) {
  if (!Number.isInteger(minLeadMinutes) || minLeadMinutes < 30 || minLeadMinutes > 600) throw new Error('Choose a lead of 30 to 600 minutes.');
  if (!Number.isInteger(days) || days < 1) throw new Error('Choose a rental of at least one day.');
  const { date, time } = zoneClock(new Date(now.getTime() + minLeadMinutes * 60_000), zone);
  const [hours, minutes] = time.split(':').map(Number);
  let slot = Math.ceil((hours * 60 + minutes) / 30) * 30;
  let pickupDate = date;
  if (slot < COUNTER_OPEN) slot = COUNTER_OPEN;
  if (slot > COUNTER_CLOSE) { pickupDate = addDays(date, 1); slot = COUNTER_OPEN; }
  const pickupTime = `${String(Math.floor(slot / 60)).padStart(2, '0')}:${String(slot % 60).padStart(2, '0')}`;
  return { pickupDate, pickupTime, dropoffDate: addDays(pickupDate, days), dropoffTime: pickupTime };
}

/**
 * The next pick-up counter slot whose free deadline (pick-up less 24 hours) is at least `minLeadMs` after `now`:
 * a rental whose free cancellation ends a few minutes from now, so a page left open crosses the deadline in real
 * time and the server's next quote is in the late tier (tests/browser/cars-deadline.mjs). Slots are on the half hour
 * (every pick-up zone here has a whole-hour offset), 07:00 to 23:00 counter time. Returns the rental window and
 * `deadline` (epoch ms, the instant the server's free tier ends).
 */
export function nextDeadlineSlot(now = new Date(), { zone = 'America/Toronto', minLeadMs = 4 * 60_000, days = 2 } = {}) {
  if (!Number.isFinite(minLeadMs) || minLeadMs < 0 || minLeadMs > 6 * 3_600_000) throw new Error('Choose a lead of 0 to 6 hours.');
  if (!Number.isInteger(days) || days < 1) throw new Error('Choose a rental of at least one day.');
  const HALF_HOUR = 1_800_000;
  let slot = Math.ceil((now.getTime() + DAY_MS + minLeadMs) / HALF_HOUR) * HALF_HOUR;
  for (let step = 0; step < 48; step++, slot += HALF_HOUR) {
    const { date, time } = zoneClock(new Date(slot), zone);
    const minutes = Number(time.slice(0, 2)) * 60 + Number(time.slice(3));
    if (minutes >= COUNTER_OPEN && minutes <= COUNTER_CLOSE) {
      return { deadline: slot - DAY_MS, pickupDate: date, pickupTime: time, dropoffDate: addDays(date, days), dropoffTime: time };
    }
  }
  throw new Error('No counter slot in the next day.');
}

/**
 * Has a car search navigation committed? `before` is the href read before the action (click, Enter): any later
 * /cars URL with a pick-up that differs from it counts. Reading `before` after the action instead races a
 * prefetched navigation that commits before click() returns.
 */
export function navigationCommitted(before, current) {
  const url = current instanceof URL ? current : new URL(String(current));
  return url.href !== String(before) && url.pathname === '/cars' && url.searchParams.has('pickup');
}

/** The query string the web app uses for a car search, in its own key order. */
export function carQuery({ pickup, dropoff, pickupDate, pickupTime, dropoffDate, dropoffTime, driverAge }) {
  const query = new URLSearchParams();
  for (const [key, value] of Object.entries({ pickup, dropoff, pickupDate, pickupTime, dropoffDate, dropoffTime, driverAge })) {
    if (value) query.set(key, value);
  }
  return query.toString();
}

/** The body of POST /v1/quotes for a car offer and window (the server rebuilds the price from these). */
export function carQuoteBody(offerId, { pickup = 'YYZ', dropoff, driverAge = '25_69', ...window }) {
  return { offerId, pickup, ...(dropoff && dropoff !== pickup ? { dropoff } : {}), pickupDate: window.pickupDate,
    pickupTime: window.pickupTime, dropoffDate: window.dropoffDate, dropoffTime: window.dropoffTime, driverAge };
}

/** "USD 1,234.56" -> 123456 minor units; null when the text holds no amount. */
export function minorFrom(text, currency = 'USD') {
  const match = new RegExp(currency + '\\s?([\\d,]+)\\.(\\d{2})').exec(String(text ?? ''));
  return match ? Number(match[1].replace(/,/g, '')) * 100 + Number(match[2]) : null;
}

/** The online total on a car result card: the amount just before "Total for N days". */
export function cardTotal(text) {
  const match = /USD\s?([\d,]+\.\d{2})\s*Total for/.exec(String(text ?? '').replace(/\s+/g, ' '));
  return match ? minorFrom('USD ' + match[1]) : null;
}

export function isSorted(values, direction = 'asc') {
  return values.every((value, index) => index === 0 || (direction === 'asc' ? values[index - 1] <= value : values[index - 1] >= value));
}

/**
 * Personal values that appear in a URL, decoded or encoded. `secrets` are the synthetic name and email
 * typed during a run; the field names catch a date of birth or a name sent as a query key.
 */
export function personalDataInUrl(url, secrets = []) {
  const raw = String(url);
  let decoded = raw;
  try { decoded = decodeURIComponent(raw.replace(/\+/g, ' ')); } catch { /* keep raw */ }
  const found = [];
  for (const secret of secrets.filter(Boolean)) {
    const lower = secret.toLowerCase();
    if (decoded.toLowerCase().includes(lower) || raw.toLowerCase().includes(encodeURIComponent(secret).toLowerCase())) found.push('value');
  }
  let keys = [];
  try { keys = [...new URL(raw).searchParams.keys()]; } catch { /* not absolute */ }
  for (const key of keys) {
    if (/birth|dob|name|email|phone|licen[cs]e/i.test(key)) found.push('key:' + key);
  }
  return [...new Set(found)];
}

/**
 * Traveler copy rules (PM decisions, contract v1.2.2 wave): every amount carries an ISO currency code ("USD 15.00",
 * never "$15.00"), a zone is named as a place ("Toronto time", never an IANA id or "(UTC)"), and dates are human,
 * never ISO. Returns one "rule: excerpt" string per broken rule; [] when the text follows them all.
 */
export function copyProblems(text) {
  const body = String(text ?? '').replace(/[  ]/g, ' ');
  const rules = [
    ['amount without a currency code', /\$\s?\d/],
    ['IANA zone id', /\b(?:Africa|America|Antarctica|Asia|Atlantic|Australia|Europe|Indian|Pacific|Etc)\/[A-Za-z_]+/],
    ['UTC as a zone label', /\(UTC\)|\bUTC\b|\bGMT[+-]\d/],
    ['ISO date', /\b\d{4}-\d{2}-\d{2}\b/],
  ];
  const found = [];
  for (const [rule, pattern] of rules) {
    const match = pattern.exec(body);
    if (match) found.push(`${rule}: "${body.slice(Math.max(0, match.index - 30), match.index + match[0].length + 30).replace(/\s+/g, ' ').trim()}"`);
  }
  return found;
}

/**
 * A cancellation promise on a page before purchase or while a trip is pending: a dated "Free cancellation until …"
 * (the rental's generic "Free cancellation until 24 hours before pick-up." is not a dated promise), or, with
 * `anyTier`, any tier sentence at all. Returns the first one found, or null.
 *
 * `lateTier`: the page shows an offer or quote whose current tier is late or none. PM decision 2 (contract v1.2.2
 * wave) hides the generic offer.terms sentence there, so ANY "Free cancellation until" text is a promise,
 * the generic "… 24 hours before pick-up." included.
 */
export function cancellationPromise(text, { anyTier = false, lateTier = false } = {}) {
  const body = String(text ?? '').replace(/[\u00a0\u202f]/g, ' ');
  const dated = (lateTier ? /Free cancellation until[^\n]*/ : /Free cancellation until\s+(?!24 hours before pick-up\.)[^.\n]*/).exec(body);
  if (dated) return lateTier ? dated[0].trim() : dated[0];
  if (!anyTier) return null;
  return /Free cancellation ended[^\n]*|Cancelling now costs[^\n]*|These cancellation terms ended[^\n]*/.exec(body)?.[0] ?? null;
}

/**
 * The sentence an open page shows once its free deadline has passed (PM decision 1): "Free cancellation ended at
 * <Sun, Jan 10, 2027 · 10:00> (<place> time). Get a fresh quote to see the current terms." Returns it, or null.
 */
export function freeCancellationEnded(text, place) {
  const body = String(text ?? '').replace(/[\u00a0\u202f]/g, ' ').replace(/\s+/g, ' ');
  const zone = place ? place.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') : '[^)]+';
  return new RegExp(`Free cancellation ended at [A-Z][a-z]{2}, [A-Z][a-z]{2} \\d{1,2}, \\d{4} · (?:[01]\\d|2[0-3]):[0-5]\\d \\(${zone} time\\)\\. Get a fresh quote to see the current terms\\.`).exec(body)?.[0] ?? null;
}

/**
 * Does this text carry the "Refundable" rate chip? Case-sensitive on a whole word, so "Nonrefundable" (its own chip)
 * and "Free cancellation only" do not count. PM decision 2 hides the chip while the current tier is late or none.
 */
export function refundableChip(text) {
  return /(?:^|[^A-Za-z])Refundable(?![A-Za-z])/.test(String(text ?? ''));
}

/**
 * PM decision 3: offers a refundable=true search returned whose CURRENT tier (details.cancellation.tier) is not
 * allowed. Cars ("Free cancellation only") allow free; hotels and flights ("Refundable only") allow free and fee.
 * An offer with no computable status is the server's capability rule and is not judged here. Returns
 * "<id>: <tier>" for each offending offer; [] when the filter followed the rule.
 */
export function refundableFilterProblems(items, { kind = 'cars' } = {}) {
  if (!Array.isArray(items)) throw new Error('Expected the items array of a search response.');
  const allowed = kind === 'cars' ? ['free'] : ['free', 'fee'];
  return items.filter(item => {
    const tier = item?.details?.cancellation?.tier;
    return tier !== undefined && tier !== null && !allowed.includes(tier);
  }).map(item => `${item?.id ?? 'unknown'}: ${item.details.cancellation.tier}`);
}

/** Text a staff page must never show for a car booking: the driver, the age band and the contact. */
export function staffLeaks(text, { driverName, contactEmail } = {}) {
  const leaks = [];
  const body = String(text ?? '');
  if (driverName && body.toLowerCase().includes(driverName.toLowerCase())) leaks.push('driver name');
  if (contactEmail && body.toLowerCase().includes(contactEmail.toLowerCase())) leaks.push('contact email');
  if (/\b(21_24|25_69|70_plus)\b|driverAgeBand|\bDriver age\b|\bAge band\b|21–24|25–69|70\+/i.test(body)) leaks.push('age band');
  if (/\bLead driver\b|driverName|passengerName/i.test(body)) leaks.push('driver field');
  return leaks;
}

/**
 * The same check on serialized page data (HTML plus the React Server Components payload), so a field the
 * API sent but the page did not render still fails. Only machine shapes are matched here: page scripts
 * legitimately contain strings such as "70+".
 */
export function serializedLeaks(html, { driverName, contactEmail } = {}) {
  const leaks = [];
  const body = String(html ?? '');
  if (driverName && body.toLowerCase().includes(driverName.toLowerCase())) leaks.push('driver name');
  if (contactEmail && body.toLowerCase().includes(contactEmail.toLowerCase())) leaks.push('contact email');
  if (/\\?"(driverAgeBand|driverAge|passengerName|driverName|contactEmail)\\?"\s*:/.test(body)) leaks.push('driver field');
  if (/\b(21_24|25_69|70_plus)\b/.test(body)) leaks.push('age band');
  return leaks;
}

// ---- Contract v1.2.2 wave 2f (PM decisions 8, 12 and 13) ----

/**
 * The rental's generic offer.terms sentence ("Free cancellation until 24 hours before pick-up. …"). PM decisions 2
 * and 8 hide it while the tier is late or none and once a free deadline has passed (ended counts as late). Returns
 * the matched lead, or null.
 */
export function genericCarTerms(text) {
  return /Free cancellation until 24 hours before pick-up\./.exec(String(text ?? '').replace(/[  ]/g, ' '))?.[0] ?? null;
}

/**
 * What a car result card says about cancellation (PM decision 8): the Refundable chip, the generic terms, the brief
 * ended line ("Free cancellation has ended.", no date and no fee), the server's late line, and any dated promise.
 */
export function cardCancellation(text) {
  const body = String(text ?? '').replace(/[  ]/g, ' ').replace(/\s+/g, ' ');
  return {
    chip: refundableChip(body),
    generic: genericCarTerms(body) !== null,
    ended: /Free cancellation has ended\./.test(body),
    late: /Free cancellation ended\. Cancelling before pick-up costs USD \d[\d,]*\.\d{2}\./.test(body),
    dated: /Free cancellation until\s+(?!24 hours before pick-up\.)[A-Z]/.test(body),
  };
}

/**
 * Problems with a result card shown after its free deadline (PM decision 8): no Refundable chip, no generic free
 * promise, no dated promise, and either the brief ended line (data read before the deadline) or the server's late
 * line (fresh data). `fresh` requires the late line; `stale` requires the brief ended line. [] when it follows them.
 */
export function endedCardProblems(text, { expect = 'either' } = {}) {
  if (!['either', 'stale', 'fresh'].includes(expect)) throw new Error('expect is either, stale or fresh.');
  const card = cardCancellation(text);
  const problems = [];
  if (card.chip) problems.push('Refundable chip');
  if (card.generic) problems.push('generic "Free cancellation until 24 hours before pick-up."');
  if (card.dated) problems.push('a dated "Free cancellation until …"');
  if (expect === 'stale' && !card.ended) problems.push('no "Free cancellation has ended."');
  if (expect === 'fresh' && !card.late) problems.push('no late line "Free cancellation ended. Cancelling before pick-up costs USD …"');
  if (expect === 'either' && !card.ended && !card.late) problems.push('neither "Free cancellation has ended." nor the late line');
  return problems;
}

/**
 * The checkout's quote expiry (PM decision 13): "Quote expires <Sun, Jan 10, 2027 · 15:15> (<place> time)", 24-hour,
 * with the offer's place label ("(local time)" only as the fallback, never "(UTC)"). `place` pins the label; without
 * it any "<label> time" other than UTC passes. Returns the sentence, or null.
 */
export function quoteExpiry(text, place) {
  const body = String(text ?? '').replace(/[  ]/g, ' ').replace(/\s+/g, ' ');
  const label = place ? place.replace(/[.*+?^${}()|[\]\\]/g, '\\$&') : '(?!UTC\\b)[^)]+';
  return new RegExp(`Quote expires [A-Z][a-z]{2}, [A-Z][a-z]{2} \\d{1,2}, \\d{4} · (?:[01]\\d|2[0-3]):[0-5]\\d \\(${label} time\\)`).exec(body)?.[0] ?? null;
}

/** The UTC offset of an IANA zone at an instant, in minutes (Toronto in winter: -300). */
export function zoneOffsetMinutes(at, zone) {
  const name = new Intl.DateTimeFormat('en-US', { timeZone: zone, timeZoneName: 'longOffset' })
    .formatToParts(new Date(at)).find(part => part.type === 'timeZoneName')?.value ?? '';
  if (name === 'GMT') return 0;
  const match = /^GMT([+-])(\d{2}):(\d{2})$/.exec(name);
  if (!match) throw new Error(`No offset for ${zone}.`);
  return (match[1] === '-' ? -1 : 1) * (Number(match[2]) * 60 + Number(match[3]));
}

/**
 * Every change of a zone's UTC offset between two instants (a DST change, or a zone moving to a new standard time),
 * to the minute, read from this runtime's tzdata: [{ at (epoch ms of the first instant on the new offset), from, to
 * (offsets in minutes), localDate (YYYY-MM-DD of the change in the zone) }]. A span longer than 800 days is refused.
 */
export function zoneShifts(fromMs, toMs, zone) {
  if (!Number.isFinite(fromMs) || !Number.isFinite(toMs) || toMs < fromMs) throw new Error('Expected an increasing span.');
  if (toMs - fromMs > 800 * DAY_MS) throw new Error('Choose a span of at most 800 days.');
  const shifts = [];
  const HOUR = 3_600_000;
  let start = fromMs;
  let offset = zoneOffsetMinutes(start, zone);
  for (let probe = start + 6 * HOUR; start < toMs; probe = Math.min(probe + 6 * HOUR, toMs)) {
    const next = zoneOffsetMinutes(probe, zone);
    if (next !== offset) {
      let low = start;
      let high = probe;
      while (high - low > 60_000) {
        const mid = Math.floor((low + high) / 2 / 60_000) * 60_000;
        if (mid <= low) break;
        if (zoneOffsetMinutes(mid, zone) === offset) low = mid; else high = mid;
      }
      shifts.push({ at: high, from: offset, to: next, localDate: zoneDate(new Date(high), zone) });
      offset = next;
    }
    start = probe;
    if (probe >= toMs) break;
  }
  return shifts;
}

/**
 * The instant of a wall time ("YYYY-MM-DDTHH:MM[:SS]") in an IANA zone, in epoch ms. A wall time in a spring-forward
 * gap does not exist and is refused; a repeated fall-back wall time resolves to its first (earlier) instant.
 */
export function zonedInstant(local, zone) {
  const match = /^(\d{4}-\d{2}-\d{2})T(\d{2}):(\d{2})(?::(\d{2}))?$/.exec(String(local));
  if (!match) throw new Error('Expected a local YYYY-MM-DDTHH:MM wall time.');
  const wall = Date.parse(`${match[1]}T${match[2]}:${match[3]}:${match[4] ?? '00'}Z`);
  const candidates = [...new Set([wall - zoneOffsetMinutes(wall - 86_400_000 / 2, zone) * 60_000,
    wall - zoneOffsetMinutes(wall + 86_400_000 / 2, zone) * 60_000])]
    .filter(at => at + zoneOffsetMinutes(at, zone) * 60_000 === wall).sort((a, b) => a - b);
  if (!candidates.length) throw new Error(`${local} does not exist in ${zone} (a clock change skips it).`);
  return candidates[0];
}

/**
 * PM decision 42 (V11-CAR-API.1): what is still missing from a cancelled car trip's refund settlement, read from the
 * API trip (GET /v1/trips/{id}) and the receipt text. Empty when the trip is cancelled, its refund settled, the
 * refunded amount is exactly the cancellation quote's refund, the payment status is the one the API's refund rule
 * gives (`expectedPayment`, "refunded" for a full refund) and the receipt shows both. `receipt` is the page text with
 * plain spaces; pass null to judge the API trip alone.
 */
export function refundSettlementProblems(trip, { refundMinor, expectedPayment, paymentLabel, currency = 'USD' }, receipt = null) {
  const problems = [];
  if (!trip || typeof trip !== 'object') return ['no trip'];
  if (!Number.isSafeInteger(refundMinor) || refundMinor <= 0) return ['the cancellation quote showed no refund amount'];
  if (trip.status !== 'cancelled') problems.push(`status ${trip.status}, expected cancelled`);
  if (trip.details?.refundStatus !== 'settled') problems.push(`refundStatus ${trip.details?.refundStatus ?? 'none'}, expected settled`);
  if (trip.refundedMinor !== refundMinor) problems.push(`refundedMinor ${trip.refundedMinor}, expected the quote's ${refundMinor}`);
  if (trip.paymentStatus !== expectedPayment) problems.push(`paymentStatus ${trip.paymentStatus}, expected ${expectedPayment}`);
  if (trip.currency !== currency) problems.push(`currency ${trip.currency}, expected ${currency}`);
  if (receipt !== null) {
    const text = String(receipt);
    const shownRefund = minorFrom(/Refunded\s*([A-Z]{3} [\d,]+\.\d{2})/.exec(text)?.[1], currency);
    if (shownRefund !== refundMinor) problems.push(`receipt "Refunded" shows ${shownRefund ?? 'no amount'}, expected ${refundMinor}`);
    const shownPayment = /Payment status\s*([^\n]+)/.exec(text)?.[1]?.trim();
    if (paymentLabel && shownPayment !== paymentLabel) problems.push(`receipt "Payment status" reads ${shownPayment ?? 'nothing'}, expected ${paymentLabel}`);
  }
  return problems;
}
