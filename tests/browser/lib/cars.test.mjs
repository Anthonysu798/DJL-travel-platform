// Unit tests for the car suite helpers (lib/cars.mjs).
import test from 'node:test';
import assert from 'node:assert/strict';
import { addDays, cancellationPromise, cardTotal, carQuery, carQuoteBody, copyProblems, freeCancellationEnded, isSorted, navigationCommitted, lateWindow, minorFrom, nextDeadlineSlot, personalDataInUrl, refundableChip, refundableFilterProblems, rentalWindow, serializedLeaks, staffLeaks, zoneClock, zoneDate } from './cars.mjs';

test('zone dates and day arithmetic cross months, years and zones', () => {
  const instant = new Date('2027-01-01T03:00:00Z');
  assert.equal(zoneDate(instant, 'America/Toronto'), '2026-12-31');
  assert.equal(zoneDate(instant, 'Europe/London'), '2027-01-01');
  assert.equal(addDays('2026-12-30', 3), '2027-01-02');
  assert.equal(addDays('2027-03-01', -1), '2027-02-28');
  assert.throws(() => addDays('2027/01/01', 1), /YYYY-MM-DD/);
});

test('rental windows start ahead of today in the pick-up zone and refuse unsafe leads', () => {
  const now = new Date('2026-12-07T12:00:00Z');
  assert.deepEqual(rentalWindow(now), { pickupDate: '2027-01-11', pickupTime: '10:00', dropoffDate: '2027-01-14', dropoffTime: '10:00' });
  assert.equal(rentalWindow(new Date('2026-12-08T06:00:00Z'), { zone: 'America/Vancouver' }).pickupDate, '2027-01-11');
  assert.equal(rentalWindow(now, { days: 30 }).dropoffDate, '2027-02-10');
  assert.throws(() => rentalWindow(now, { lead: 1 }), /lead time/);
  assert.throws(() => rentalWindow(now, { lead: 600 }), /lead time/);
  assert.throws(() => rentalWindow(now, { days: 0 }), /at least one day/);
});

test('car queries keep the web key order and drop empty values; quote bodies omit a same-counter drop-off', () => {
  const window = { pickupDate: '2027-01-11', pickupTime: '10:00', dropoffDate: '2027-01-14', dropoffTime: '10:00' };
  assert.equal(carQuery({ pickup: 'YYZ', dropoff: '', ...window, driverAge: '25_69' }),
    'pickup=YYZ&pickupDate=2027-01-11&pickupTime=10%3A00&dropoffDate=2027-01-14&dropoffTime=10%3A00&driverAge=25_69');
  assert.deepEqual(carQuoteBody('car-risk-hold', { pickup: 'YYZ', dropoff: 'YYZ', ...window }),
    { offerId: 'car-risk-hold', pickup: 'YYZ', ...window, driverAge: '25_69' });
  assert.equal(carQuoteBody('car-suv', { pickup: 'YYZ', dropoff: 'YUL', ...window, driverAge: '21_24' }).dropoff, 'YUL');
});

test('money parsing, card totals and sort order', () => {
  assert.equal(minorFrom('Pay USD 1,301.71'), 130171);
  assert.equal(minorFrom('CAD 200.00', 'CAD'), 20000);
  assert.equal(minorFrom('no amount'), null);
  assert.equal(cardTotal('Refundable\n\nUSD 132.21\n\nTotal for 3 days\n\nUSD 39.00 a day before taxes'), 13221);
  assert.equal(cardTotal('USD 39.00 a day'), null);
  assert.ok(isSorted([1, 2, 2, 5]));
  assert.ok(!isSorted([1, 3, 2]));
  assert.ok(isSorted([5, 3, 3], 'desc'));
});

test('personal data is found in URLs decoded, encoded or as a query key', () => {
  const secrets = ['Avery Sample', 'cars-1a2b@example.invalid'];
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/cars?pickup=YYZ&driverAge=21_24', secrets), []);
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/x?n=Avery+Sample', secrets), ['value']);
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/x?n=Avery%20Sample', secrets), ['value']);
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/x?e=cars-1a2b%40example.invalid', secrets), ['value']);
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/x?dateOfBirth=1990-01-01', secrets), ['key:dateOfBirth']);
  assert.deepEqual(personalDataInUrl('http://127.0.0.1:3000/x?driverName=x', []), ['key:driverName']);
});

test('staff leak checks catch the driver, the age band and the contact, and pass car facts', () => {
  const people = { driverName: 'Qa Synthetic Driver', contactEmail: 'qa-abc123@example.invalid' };
  assert.deepEqual(staffLeaks('Pickup YYZ 2027-01-11 10:00 local Vehicle class Midsize Rental company Maple Drive Contact details Masked', people), []);
  assert.deepEqual(staffLeaks('Lead driver Qa Synthetic Driver', people), ['driver name', 'driver field']);
  assert.deepEqual(staffLeaks('Driver age 21–24', people), ['age band']);
  assert.deepEqual(staffLeaks('Contact details qa-abc123@example.invalid', people), ['contact email']);
  assert.deepEqual(serializedLeaks('<script>self.__next_f.push([1,"{\\"pickup\\":\\"YYZ\\",\\"vehicleClass\\":\\"midsize\\"}"])</script> 70+', people), []);
  assert.deepEqual(serializedLeaks('{\\"driverAgeBand\\":\\"21_24\\"}', people), ['driver field', 'age band']);
  assert.deepEqual(serializedLeaks('{"passengerName": "x"}', people), ['driver field']);
  assert.deepEqual(serializedLeaks('qa synthetic driver', people), ['driver name']);
});

test('zone clocks read the wall time in the zone, 24-hour', () => {
  assert.deepEqual(zoneClock(new Date('2026-12-07T04:05:00Z'), 'America/Toronto'), { date: '2026-12-06', time: '23:05' });
  assert.deepEqual(zoneClock(new Date('2026-12-07T05:00:00Z'), 'America/Toronto'), { date: '2026-12-07', time: '00:00' });
});

// Hours from `now` to a Toronto wall-clock pick-up (December: UTC-5, no DST change inside these windows).
const hoursAhead = (now, { pickupDate, pickupTime }) => (Date.parse(`${pickupDate}T${pickupTime}:00-05:00`) - now.getTime()) / 3_600_000;

test('late windows take the next counter slot at least 90 minutes ahead, always under 24 hours away', () => {
  // 09:10 Toronto -> 10:40 -> 11:00 the same day.
  const morning = new Date('2026-12-07T14:10:00Z');
  assert.deepEqual(lateWindow(morning), { pickupDate: '2026-12-07', pickupTime: '11:00', dropoffDate: '2026-12-09', dropoffTime: '11:00' });
  // 02:00 Toronto -> 03:30 -> counters open at 07:00.
  assert.equal(lateWindow(new Date('2026-12-07T07:00:00Z')).pickupTime, '07:00');
  // 21:20 Toronto -> 22:50 -> 23:00, the last slot.
  assert.deepEqual(lateWindow(new Date('2026-12-08T02:20:00Z')), { pickupDate: '2026-12-07', pickupTime: '23:00', dropoffDate: '2026-12-09', dropoffTime: '23:00' });
  // 21:40 Toronto -> 23:10 -> after closing, so 07:00 the next day.
  assert.deepEqual(lateWindow(new Date('2026-12-08T02:40:00Z')), { pickupDate: '2026-12-08', pickupTime: '07:00', dropoffDate: '2026-12-10', dropoffTime: '07:00' });
  for (let minute = 0; minute < 24 * 60; minute += 7) {
    const now = new Date(Date.parse('2026-12-07T05:00:00Z') + minute * 60_000);
    const window = lateWindow(now);
    const hours = hoursAhead(now, window);
    assert.ok(hours >= 1.5 && hours < 24, `pick-up ${hours.toFixed(2)} h ahead at minute ${minute}`);
    assert.match(window.pickupTime, /^(0[7-9]|1\d|2[0-3]):(00|30)$/);
    assert.ok(window.pickupTime <= '23:00');
  }
});

test('late windows refuse unsafe leads and lengths', () => {
  assert.throws(() => lateWindow(new Date(), { minLeadMinutes: 10 }), /30 to 600 minutes/);
  assert.throws(() => lateWindow(new Date(), { minLeadMinutes: 700 }), /30 to 600 minutes/);
  assert.throws(() => lateWindow(new Date(), { days: 0 }), /at least one day/);
});

test('copy rules: amounts carry a code, zones are places, dates are human', () => {
  assert.deepEqual(copyProblems('Pay USD 88.14 · Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). Quote valid until 17:50'), []);
  assert.deepEqual(copyProblems('Trip reference 5619e718-6957-4ce8-a8e7-ddb394169936 · CAD\u00a0200.00 deposit'), [], 'A UUID is not an ISO date.');
  assert.match(copyProblems('Cancelling costs $15.00')[0], /^amount without a currency code: /);
  assert.match(copyProblems('Cancelling costs US$ 15.00')[0], /^amount without a currency code: /);
  assert.match(copyProblems('until 10:00 (America/Toronto)')[0], /^IANA zone id: /);
  assert.match(copyProblems('Quote valid until 17:50 (UTC)')[0], /^UTC as a zone label: /);
  assert.match(copyProblems('Pick-up 2027-01-11 10:00')[0], /^ISO date: /);
  assert.equal(copyProblems('$5 · Europe/London · (UTC) · 2027-01-11').length, 4);
});

test('cancellation promises: a dated free deadline, or any tier sentence while pending', () => {
  const generic = 'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.';
  assert.equal(cancellationPromise(generic), null, 'The generic terms are not a dated promise.');
  assert.equal(cancellationPromise(generic + '\nFree cancellation ended Cancelling before pick-up costs USD 15.00'), null);
  assert.equal(cancellationPromise('Free cancellation until\u00a0Mon, Dec 7 · 14:30 (Toronto time)'), 'Free cancellation until Mon, Dec 7 · 14:30 (Toronto time)');
  assert.equal(cancellationPromise('Free cancellation until\nSun, Jan 10, 2027 · 10:00 (Toronto time)\nLast 24 hours'), 'Free cancellation until\nSun, Jan 10, 2027 · 10:00 (Toronto time)',
    'A label and its date in separate elements (innerText puts a line break between them) are still a dated promise.');
  assert.equal(cancellationPromise('Free cancellation until\n24 hours before pick-up. After that'), null);
  assert.equal(cancellationPromise('Free cancellation ended. Cancelling now costs USD 15.00 until pick-up.'), null, 'Only dated promises without anyTier.');
  for (const line of ['Free cancellation ended. Cancelling now costs USD 15.00 until pick-up.', 'Cancelling now costs USD 25.00 until Fri, Feb 5, 2027.',
    'These cancellation terms ended Sun, Jan 10, 2027 · 10:00 (Toronto time).', 'Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time).']) {
    assert.ok(cancellationPromise('Pending supplier confirmation\n' + line, { anyTier: true }), line);
  }
  assert.equal(cancellationPromise('Pending supplier confirmation\nCAD 250.00 deposit hold\n' + generic, { anyTier: true }), null);
});

test('late or none tier pages: ANY "Free cancellation until" text is a promise, the generic sentence included', () => {
  const generic = 'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00.';
  const late = 'Cancellation terms\nFree cancellation ended. Cancelling before pick-up costs USD 15.00.';
  // Denied: PM decision 2 hides the generic offer.terms sentence while details.cancellation is late or none.
  assert.equal(cancellationPromise(late + '\n' + generic, { lateTier: true }), generic);
  assert.equal(cancellationPromise('Free cancellation until\n24 hours before pick-up.', { lateTier: true }), 'Free cancellation until');
  assert.equal(cancellationPromise('Free cancellation until\u00a0Sun, Jan 10, 2027 · 10:00 (Toronto time)', { lateTier: true }),
    'Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time)', 'A dated promise is still caught in this mode.');
  // Allowed: the tier line alone, the ended sentence and the filter label are not promises.
  assert.equal(cancellationPromise(late, { lateTier: true }), null);
  assert.equal(cancellationPromise('Free cancellation only\nFree cancellation ended at Sun, Jan 10, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.', { lateTier: true }), null);
  assert.equal(cancellationPromise('Nonrefundable\nNo refund after booking.', { lateTier: true }), null);
  // The same generic text on a free-tier page stays allowed without lateTier (decision 2 covers late and none only).
  assert.equal(cancellationPromise(generic), null);
  // lateTier with anyTier still reports a tier sentence once no "until" text is left.
  assert.match(cancellationPromise(late, { lateTier: true, anyTier: true }), /^Free cancellation ended\./);
});

test('the ended sentence of an open page past its free deadline, in counter time with the zone as a place', () => {
  const sentence = 'Free cancellation ended at Sun, Jan 10, 2027 · 10:00 (Toronto time). Get a fresh quote to see the current terms.';
  assert.equal(freeCancellationEnded('Cancellation terms\n' + sentence + '\nLast 24 hours', 'Toronto'), sentence);
  assert.equal(freeCancellationEnded(sentence.replace(/ /g, '\u00a0'), 'Toronto'), sentence, 'No-break spaces are read as spaces.');
  assert.equal(freeCancellationEnded(sentence, 'Vancouver'), null, 'The place must be the counter zone.');
  assert.equal(freeCancellationEnded(sentence), sentence, 'Any place when none is named.');
  // DST: the spring-forward day still reads a 24-hour wall time.
  assert.ok(freeCancellationEnded('Free cancellation ended at Sun, Mar 14, 2027 · 03:00 (Toronto time). Get a fresh quote to see the current terms.', 'Toronto'));
  for (const wrong of ['Free cancellation ended at 2027-01-10 10:00 (Toronto time). Get a fresh quote to see the current terms.',
    'Free cancellation ended at Sun, Jan 10, 2027 · 10:00 AM (Toronto time). Get a fresh quote to see the current terms.',
    'Free cancellation ended at Sun, Jan 10, 2027 · 10:00 (America/Toronto time). Get a fresh quote to see the current terms.',
    'Free cancellation ended. Cancelling before pick-up costs USD 15.00.',
    'Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time).']) {
    assert.equal(freeCancellationEnded(wrong, 'Toronto'), null, wrong);
  }
});

test('the Refundable chip is a whole, capitalised word; Nonrefundable and the filter label are not it', () => {
  for (const text of ['Refundable', 'Kia Rio or similar\nRefundable\nUSD 132.21', 'Economy · Refundable · Free cancellation']) assert.equal(refundableChip(text), true, text);
  for (const text of ['Nonrefundable', 'Free cancellation only', 'refundable=true', 'Refundables', '', null]) assert.equal(refundableChip(text), false, String(text));
});

test('refundable filters follow the current tier: cars keep free only, hotels and flights keep free or fee', () => {
  const offer = (id, tier) => ({ id, details: tier === undefined ? {} : { cancellation: { tier } } });
  const mixed = [offer('a', 'free'), offer('b', 'fee'), offer('c', 'late'), offer('d', 'none'), offer('e')];
  assert.deepEqual(refundableFilterProblems(mixed), ['b: fee', 'c: late', 'd: none'], 'Free cancellation only: free alone.');
  assert.deepEqual(refundableFilterProblems(mixed, { kind: 'hotels' }), ['c: late', 'd: none']);
  assert.deepEqual(refundableFilterProblems(mixed, { kind: 'flights' }), ['c: late', 'd: none']);
  assert.deepEqual(refundableFilterProblems([offer('a', 'free'), offer('e')]), [], 'An offer with no status follows the capability rule.');
  assert.deepEqual(refundableFilterProblems([]), []);
  assert.throws(() => refundableFilterProblems(undefined), /items array/);
});

test('a car navigation commits against the URL read before the action', () => {
  const filtered = 'http://127.0.0.1:3000/cars?pickup=YVR&pickupDate=2027-01-11&seats=7';
  const cleared = 'http://127.0.0.1:3000/cars?pickup=YVR&pickupDate=2027-01-11';
  assert.equal(navigationCommitted(filtered, new URL(cleared)), true, 'Cleared filters from the pre-click URL: committed.');
  // Regression: with the URL read after a click whose navigation had already committed, before === current, so no
  // later URL could ever count and the suite reported a hang that never happened.
  assert.equal(navigationCommitted(cleared, new URL(cleared)), false);
  assert.equal(navigationCommitted(filtered, filtered), false, 'No change: not committed.');
  assert.equal(navigationCommitted(filtered, 'http://127.0.0.1:3000/cars'), false, 'The counter prompt is not a search.');
  assert.equal(navigationCommitted(filtered, 'http://127.0.0.1:3000/checkout?pickup=YVR'), false, 'Only /cars counts.');
});

test('the next slot whose free deadline is a few minutes away: boundary, counter hours, DST and refusals', () => {
  const at = iso => new Date(iso);
  // 14:00 Toronto: the 14:30 slot tomorrow, whose free deadline is today 14:30 (19:30Z), 30 minutes away.
  assert.deepEqual(nextDeadlineSlot(at('2026-12-07T19:00:00Z')),
    { deadline: Date.parse('2026-12-07T19:30:00Z'), pickupDate: '2026-12-08', pickupTime: '14:30', dropoffDate: '2026-12-10', dropoffTime: '14:30' });
  // Exactly the minimum lead is allowed; one millisecond less moves to the next slot.
  assert.equal(nextDeadlineSlot(at('2026-12-07T19:26:00Z')).deadline, Date.parse('2026-12-07T19:30:00Z'));
  assert.equal(nextDeadlineSlot(at('2026-12-07T19:26:00.001Z')).deadline, Date.parse('2026-12-07T20:00:00Z'));
  // The deadline is always at least the lead ahead and at most 30 minutes more (within counter hours).
  for (let minute = 0; minute < 60; minute += 7) {
    const now = at('2026-12-07T19:00:00Z').getTime() + minute * 60_000;
    const { deadline } = nextDeadlineSlot(new Date(now));
    assert.ok(deadline - now >= 4 * 60_000 && deadline - now <= 34 * 60_000, `lead at +${minute} min: ${(deadline - now) / 60_000}`);
  }
  // Counter hours: 23:00 is the last slot; after it, 07:00 the next day (Toronto).
  assert.equal(nextDeadlineSlot(at('2026-12-08T03:50:00Z')).pickupTime, '23:00');
  const night = nextDeadlineSlot(at('2026-12-08T04:00:00Z'));
  assert.deepEqual([night.pickupDate, night.pickupTime], ['2026-12-09', '07:00']);
  // Another zone: the pick-up is the deadline plus 24 hours on that zone's wall clock (whatever its current offset).
  const west = nextDeadlineSlot(at('2026-12-07T19:00:00Z'), { zone: 'America/Vancouver' });
  assert.equal(west.deadline, Date.parse('2026-12-07T19:30:00Z'));
  assert.deepEqual(zoneClock(new Date(west.deadline + 86_400_000), 'America/Vancouver'), { date: west.pickupDate, time: west.pickupTime });
  // DST: the deadline is 24 elapsed hours before pick-up across Toronto spring-forward (07:30 EST -> 08:30 EDT).
  const spring = nextDeadlineSlot(at('2027-03-13T12:00:00Z'));
  assert.deepEqual([spring.pickupDate, spring.pickupTime, spring.deadline], ['2027-03-14', '08:30', Date.parse('2027-03-13T12:30:00Z')]);
  assert.equal(zoneClock(new Date(spring.deadline), 'America/Toronto').time, '07:30');
  assert.throws(() => nextDeadlineSlot(at('2026-12-07T19:00:00Z'), { minLeadMs: -1 }), /lead/);
  assert.throws(() => nextDeadlineSlot(at('2026-12-07T19:00:00Z'), { days: 0 }), /at least one day/);
});

// ---- Wave 2f helpers (PM decisions 8, 12 and 13) ----
import { cardCancellation, endedCardProblems, genericCarTerms, quoteExpiry, zonedInstant, zoneOffsetMinutes, zoneShifts } from './cars.mjs';

const freeCard = 'Kia Rio or similar 3 days Refundable Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 15.00. USD 132.21 Total for 3 days';
const staleEndedCard = 'Kia Rio or similar 3 days Free cancellation has ended. USD 132.21 Total for 3 days';
const freshLateCard = 'Kia Rio or similar 1 day Free cancellation ended. Cancelling before pick-up costs USD 15.00. USD 44.07 Total for 1 day';

test('generic car terms: the offer.terms lead is found, the dated step and the ended lines are not it', () => {
  assert.equal(genericCarTerms(freeCard), 'Free cancellation until 24 hours before pick-up.');
  assert.equal(genericCarTerms('Free cancellation until 24 hours before pick-up.'), 'Free cancellation until 24 hours before pick-up.');
  assert.equal(genericCarTerms('Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time).'), null);
  assert.equal(genericCarTerms(staleEndedCard), null);
  assert.equal(genericCarTerms(''), null);
  assert.equal(genericCarTerms(undefined), null);
});

test('result cards after the deadline (decision 8): allowed stale and fresh cards, denied free fallbacks', () => {
  assert.deepEqual(cardCancellation(freeCard), { chip: true, generic: true, ended: false, late: false, dated: false });
  assert.deepEqual(cardCancellation(staleEndedCard), { chip: false, generic: false, ended: true, late: false, dated: false });
  assert.deepEqual(cardCancellation(freshLateCard), { chip: false, generic: false, ended: false, late: true, dated: false });
  // Allowed: a stale card says the window ended (no date, no fee); a fresh card carries the server's late line.
  assert.deepEqual(endedCardProblems(staleEndedCard, { expect: 'stale' }), []);
  assert.deepEqual(endedCardProblems(freshLateCard, { expect: 'fresh' }), []);
  assert.deepEqual(endedCardProblems(staleEndedCard), []);
  assert.deepEqual(endedCardProblems(freshLateCard), []);
  // Denied: the generic free promise, the chip, a dated promise, or a card that says nothing.
  assert.deepEqual(endedCardProblems(freeCard, { expect: 'stale' }), ['Refundable chip', 'generic "Free cancellation until 24 hours before pick-up."', 'no "Free cancellation has ended."']);
  assert.deepEqual(endedCardProblems('Kia Rio Free cancellation until 24 hours before pick-up. USD 1.00'),
    ['generic "Free cancellation until 24 hours before pick-up."', 'neither "Free cancellation has ended." nor the late line']);
  assert.deepEqual(endedCardProblems('Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time).', { expect: 'fresh' }),
    ['a dated "Free cancellation until …"', 'no late line "Free cancellation ended. Cancelling before pick-up costs USD …"']);
  assert.deepEqual(endedCardProblems(staleEndedCard, { expect: 'fresh' }), ['no late line "Free cancellation ended. Cancelling before pick-up costs USD …"']);
  assert.deepEqual(endedCardProblems(freshLateCard, { expect: 'stale' }), ['no "Free cancellation has ended."']);
  // Nonrefundable is its own chip, not "Refundable".
  assert.deepEqual(endedCardProblems('Nonrefundable Free cancellation has ended.'), []);
  assert.throws(() => endedCardProblems(freeCard, { expect: 'later' }), /either, stale or fresh/);
});

test('quote expiry (decision 13): human date · 24-hour time with the place label; UTC, ISO and 12-hour are refused', () => {
  const line = 'Quote expires Sun, Jan 10, 2027 · 15:15 (Toronto time)';
  assert.equal(quoteExpiry(`Pay now USD 132.21 ${line} Pay USD 132.21`, 'Toronto'), line);
  assert.equal(quoteExpiry(line.replace(/ /g, ' '), 'Toronto'), line);
  assert.equal(quoteExpiry('Quote expires Thu, Jan 7, 2027 · 09:05 (local time)'), 'Quote expires Thu, Jan 7, 2027 · 09:05 (local time)');
  assert.equal(quoteExpiry(line), line);
  assert.equal(quoteExpiry(line, 'Vancouver'), null, 'Another place is refused when one is pinned.');
  assert.equal(quoteExpiry('Quote expires Sun, Jan 10, 2027 · 15:15 (UTC time)'), null);
  assert.equal(quoteExpiry('Quote expires Sun, Jan 10, 2027 · 15:15 (UTC)'), null);
  assert.equal(quoteExpiry('Quote expires 2027-01-10T15:15:00Z'), null);
  assert.equal(quoteExpiry('Quote expires Sun, Jan 10, 2027 · 3:15 PM (Toronto time)', 'Toronto'), null);
  assert.equal(quoteExpiry('Quote expires Sun, Jan 10, 2027 · 24:15 (Toronto time)', 'Toronto'), null);
  assert.equal(quoteExpiry('Quote valid until Sun, Jan 10, 2027 · 15:15 (Toronto time)', 'Toronto'), null, 'The old wording is refused.');
  assert.equal(quoteExpiry('', 'Toronto'), null);
});

test('zone offsets and shifts (decision 12): Toronto spring-forward and fall-back to the minute; no shift where none', () => {
  assert.equal(zoneOffsetMinutes(Date.parse('2027-01-11T15:00:00Z'), 'America/Toronto'), -300);
  assert.equal(zoneOffsetMinutes(Date.parse('2027-07-11T15:00:00Z'), 'America/Toronto'), -240);
  assert.equal(zoneOffsetMinutes(Date.parse('2027-07-11T15:00:00Z'), 'Europe/London'), 60);
  assert.equal(zoneOffsetMinutes(Date.parse('2027-01-11T15:00:00Z'), 'Etc/UTC'), 0);
  assert.throws(() => zoneOffsetMinutes(0, 'Mars/Olympus'));
  const toronto = zoneShifts(Date.parse('2026-12-07T00:00:00Z'), Date.parse('2028-01-01T00:00:00Z'), 'America/Toronto');
  assert.deepEqual(toronto, [
    { at: Date.parse('2027-03-14T07:00:00Z'), from: -300, to: -240, localDate: '2027-03-14' },
    { at: Date.parse('2027-11-07T06:00:00Z'), from: -240, to: -300, localDate: '2027-11-07' },
  ]);
  // The boundary is exact: one minute before the change is still on the old offset.
  assert.equal(zoneOffsetMinutes(toronto[0].at - 60_000, 'America/Toronto'), -300);
  assert.equal(zoneOffsetMinutes(toronto[0].at, 'America/Toronto'), -240);
  assert.deepEqual(zoneShifts(Date.parse('2027-01-01T00:00:00Z'), Date.parse('2027-12-31T00:00:00Z'), 'America/Regina'), []);
  assert.deepEqual(zoneShifts(Date.parse('2027-01-01T00:00:00Z'), Date.parse('2027-12-31T00:00:00Z'), 'Asia/Tokyo'), []);
  assert.deepEqual(zoneShifts(Date.parse('2027-04-01T00:00:00Z'), Date.parse('2027-04-01T00:00:00Z'), 'America/Toronto'), []);
  assert.throws(() => zoneShifts(10, 0, 'America/Toronto'), /increasing/);
  assert.throws(() => zoneShifts(0, 801 * 86_400_000, 'America/Toronto'), /800 days/);
});

test('wall times to instants (decision 12): 72 elapsed hours across DST; gaps refused, repeated hours resolve early', () => {
  const hours = (a, b) => (zonedInstant(b, 'America/Toronto') - zonedInstant(a, 'America/Toronto')) / 3_600_000;
  assert.equal(new Date(zonedInstant('2027-01-11T10:00', 'America/Toronto')).toISOString(), '2027-01-11T15:00:00.000Z');
  assert.equal(hours('2027-03-12T10:00', '2027-03-15T11:00'), 72, 'Spring-forward: the 72-hour default lands at 11:00.');
  assert.equal(hours('2027-03-12T10:00', '2027-03-15T10:00'), 71, 'Same wall time 3 days later is 71 h.');
  assert.equal(hours('2027-11-05T10:00', '2027-11-08T09:00'), 72, 'Fall-back: the 72-hour default lands at 09:00.');
  assert.equal(hours('2027-11-05T10:00', '2027-11-08T10:00'), 73, 'Same wall time 3 days later is 73 h.');
  assert.equal(new Date(zonedInstant('2027-11-07T01:30', 'America/Toronto')).toISOString(), '2027-11-07T05:30:00.000Z', 'A repeated hour resolves to its first instant.');
  assert.equal(new Date(zonedInstant('2027-11-07T01:30:00', 'America/Toronto')).toISOString(), '2027-11-07T05:30:00.000Z');
  assert.throws(() => zonedInstant('2027-03-14T02:30', 'America/Toronto'), /does not exist/);
  assert.throws(() => zonedInstant('2027-03-14 10:00', 'America/Toronto'), /wall time/);
  assert.throws(() => zonedInstant('', 'America/Toronto'), /wall time/);
});

import { refundSettlementProblems } from './cars.mjs';

test('refund settlement (decision 42): allowed settled full and partial refunds; denied pending, short, wrong status and receipt', () => {
  const settled = { status: 'cancelled', paymentStatus: 'refunded', refundedMinor: 21_480, currency: 'USD', details: { refundStatus: 'settled' } };
  const full = { refundMinor: 21_480, expectedPayment: 'refunded', paymentLabel: 'Refunded' };
  const receipt = 'Receipt\nPayment status\nRefunded\nOnline payment\nUSD 214.80\nRefunded\nUSD 214.80\n';
  // Allowed: the API trip alone, and with the receipt.
  assert.deepEqual(refundSettlementProblems(settled, full), []);
  assert.deepEqual(refundSettlementProblems(settled, full, receipt), []);
  // Allowed: a late-tier partial refund keeps the payment captured (the API's paymentStateAfterRefund rule).
  const partial = { ...settled, paymentStatus: 'captured', refundedMinor: 19_980 };
  assert.deepEqual(refundSettlementProblems(partial, { refundMinor: 19_980, expectedPayment: 'captured', paymentLabel: 'Payment captured' },
    'Payment status\nPayment captured\nOnline payment\nUSD 214.80\nRefunded\nUSD 199.80'), []);
  // Denied: still pending (the status alone is not settlement), or no refund posted yet.
  assert.deepEqual(refundSettlementProblems({ ...settled, paymentStatus: 'captured', refundedMinor: 0, details: { refundStatus: 'pending' } }, full),
    ['refundStatus pending, expected settled', `refundedMinor 0, expected the quote's 21480`, 'paymentStatus captured, expected refunded']);
  assert.deepEqual(refundSettlementProblems({ ...settled, details: {} }, full), ['refundStatus none, expected settled']);
  // Denied: an amount other than the quote's refund, a trip that is not cancelled, another currency.
  assert.deepEqual(refundSettlementProblems({ ...settled, refundedMinor: 21_479 }, full), [`refundedMinor 21479, expected the quote's 21480`]);
  assert.deepEqual(refundSettlementProblems({ ...settled, status: 'confirmed' }, full), ['status confirmed, expected cancelled']);
  assert.deepEqual(refundSettlementProblems({ ...settled, currency: 'CAD' }, full), ['currency CAD, expected USD']);
  // Denied: the receipt lags the API (no amount, a different amount, another payment label).
  assert.deepEqual(refundSettlementProblems(settled, full, 'Payment status\nPayment captured\nRefunded\nUSD 0.00'),
    ['receipt "Refunded" shows 0, expected 21480', 'receipt "Payment status" reads Payment captured, expected Refunded']);
  assert.deepEqual(refundSettlementProblems(settled, full, 'Payment status\nRefunded\n'), ['receipt "Refunded" shows no amount, expected 21480']);
  // Denied: no trip, or a quote that showed no refund (a free cancel must refund something).
  assert.deepEqual(refundSettlementProblems(null, full), ['no trip']);
  assert.deepEqual(refundSettlementProblems(settled, { ...full, refundMinor: null }), ['the cancellation quote showed no refund amount']);
});
