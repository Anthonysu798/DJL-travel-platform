// Purchase replay before traveler-field validation (PM decision 23), over HTTP against the RUNNING local API (:4300).
//
// Two fresh synthetic travelers (POST /v1/travelers, qa-replay-<hex>@example.invalid, generated passwords, never
// printed). Traveler A quotes and buys one refundable hotel stay (hotel-refund, 35 days ahead) under purchase key K:
//   - the first purchase is sent as 4 concurrent requests under K: every answer is 202 with one booking id (reviewer)
//   - the same key and the same fields replays: 202 and the same booking
//   - the same key with a refused passengerName (a NUL, 91 characters, a JSON number, a line separator), a refused
//     contactEmail, a refused acceptedTotalMinor or paymentToken, or a valid but different passengerName:
//     409 IDEMPOTENCY_CONFLICT, never 400 (reviewer: the total and token rows)
//   - a NEW key with each refused passengerName: the ordinary 400 INVALID_TRAVELER (field passengerName); with
//     a refused email: 400 INVALID_TRAVELER (contactEmail); with a refused total or token: 400 INVALID_PRICE or
//     INVALID_PAYMENT_TOKEN
//   - a malformed key with a refused name: 400 INVALID_IDEMPOTENCY_KEY (the key is checked first)
//   - traveler B sending A's key with a refused name gets the ordinary 400 (the lookup is per owner)
//   - afterwards A has exactly one trip and B none: no refused or conflicting request booked anything
// Cleanup: A's stay is cancelled through the cancellation quote (fee tier, refund less USD 25.00), and both sessions
// are closed. Request bodies and booking ids are never printed.
//
//   node tests/browser/purchase-replay.mjs
import { randomBytes, randomUUID } from 'node:crypto';
import { writeFileSync } from 'node:fs';
import { output } from './lib/output.mjs';
import { apiOrigin } from './lib/origins.mjs';
import { shiftedDates } from './lib/dates.mjs';
import { errorProblem, refusedPassengerNames, refusedPurchaseFields, replayProblem, sameBookingProblem } from './lib/terms.mjs';

const out = output();
const summaryDir = out.dir('purchase-replay');
const origin = apiOrigin();
const results = [];
const row = (name, problem) => {
  results.push({ name, result: problem ? 'fail' : 'pass', ...(problem ? { detail: String(problem).slice(0, 240) } : {}) });
  console.log(`${problem ? 'FAIL' : 'PASS'} ${name}${problem ? ' — ' + String(problem).slice(0, 240) : ''}`);
};

async function request(method, path, { token, body, headers = {} } = {}) {
  const response = await fetch(origin + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token ? { Authorization: 'Bearer ' + token } : {}), ...headers },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(15_000),
  });
  const text = await response.text();
  let data = null;
  try { data = text ? JSON.parse(text) : null; } catch { data = null; }
  return { status: response.status, data };
}
const expect = (result, status, step) => {
  if (result.status !== status) throw new Error(`${step} returned ${result.status} ${result.data?.error?.code ?? ''}`.trim());
  return result.data;
};

async function signUp(label) {
  const email = `qa-replay-${label}-${randomBytes(4).toString('hex')}@example.invalid`;
  const password = `${randomBytes(6).toString('hex')} lantern harbour quay`;
  return expect(await request('POST', '/v1/travelers', { body: { email, password } }), 201, 'Sign-up ' + label).token;
}

async function trips(token) {
  return expect(await request('GET', '/v1/trips', { token }), 200, 'Trips').items ?? [];
}

const sessions = [];
let bookingId;
let ownerToken;
try {
  const tokenA = await signUp('a');
  sessions.push(tokenA);
  ownerToken = tokenA;
  const tokenB = await signUp('b');
  sessions.push(tokenB);

  const offer = expect(await request('GET', '/v1/offers/hotel-refund', { token: tokenA }), 200, 'Offer');
  const dates = shiftedDates(offer.details ?? {}, { lead: 35 });
  const quote = expect(await request('POST', '/v1/quotes', { token: tokenA, body: { offerId: 'hotel-refund', ...dates } }), 201, 'Quote');
  const contact = { passengerName: 'QA Synthetic Replay Guest', contactEmail: 'qa-replay-contact@example.invalid' };
  const purchase = (token, key, fields = {}) => request('POST', '/v1/bookings', {
    token, headers: { 'Idempotency-Key': key },
    body: { quoteId: quote.id, acceptedTotalMinor: quote.totalMinor, paymentToken: 'tok_mock_success', ...contact, ...fields },
  });

  const key = randomUUID();
  // The first purchase races itself: 4 concurrent requests under one fresh key (a double tap or a client retry).
  const burst = await Promise.all(Array.from({ length: 4 }, () => purchase(tokenA, key)));
  row('4 concurrent purchases under one fresh key are all accepted (202) with one booking', sameBookingProblem(burst));
  bookingId = burst.find(result => result.status === 202 && result.data?.id)?.data?.id;
  if (!bookingId) throw new Error('No booking to replay.');

  row('the same key with the same fields replays the same booking (202)', replayProblem(await purchase(tokenA, key), bookingId));
  row('the same key with surrounding spaces in the name (cleaned to the same value) replays',
    replayProblem(await purchase(tokenA, key, { passengerName: '  ' + contact.passengerName + ' ' }), bookingId));

  for (const [label, passengerName] of refusedPassengerNames) {
    row(`the same key with a refused passengerName (${label}) is 409 IDEMPOTENCY_CONFLICT, not 400`,
      errorProblem(await purchase(tokenA, key, { passengerName }), 409, 'IDEMPOTENCY_CONFLICT'));
  }
  row('the same key with a refused contactEmail is 409 IDEMPOTENCY_CONFLICT',
    errorProblem(await purchase(tokenA, key, { contactEmail: 'not-an-email' }), 409, 'IDEMPOTENCY_CONFLICT'));
  for (const [label, fields] of refusedPurchaseFields) {
    row(`the same key with ${label} is 409 IDEMPOTENCY_CONFLICT, not 400`,
      errorProblem(await purchase(tokenA, key, fields), 409, 'IDEMPOTENCY_CONFLICT'));
  }
  row('the same key with a valid but different passengerName is 409 IDEMPOTENCY_CONFLICT',
    errorProblem(await purchase(tokenA, key, { passengerName: 'QA Synthetic Other Guest' }), 409, 'IDEMPOTENCY_CONFLICT'));

  for (const [label, passengerName] of refusedPassengerNames) {
    row(`a new key with a refused passengerName (${label}) keeps 400 INVALID_TRAVELER (field passengerName)`,
      errorProblem(await purchase(tokenA, randomUUID(), { passengerName }), 400, 'INVALID_TRAVELER', 'passengerName'));
  }
  row('a new key with a refused contactEmail keeps 400 INVALID_TRAVELER (field contactEmail)',
    errorProblem(await purchase(tokenA, randomUUID(), { contactEmail: 'not-an-email' }), 400, 'INVALID_TRAVELER', 'contactEmail'));
  row('a new key with acceptedTotalMinor 0 keeps 400 INVALID_PRICE (field acceptedTotalMinor)',
    errorProblem(await purchase(tokenA, randomUUID(), { acceptedTotalMinor: 0 }), 400, 'INVALID_PRICE', 'acceptedTotalMinor'));
  row('a new key with a malformed paymentToken keeps 400 INVALID_PAYMENT_TOKEN',
    errorProblem(await purchase(tokenA, randomUUID(), { paymentToken: 'not a token' }), 400, 'INVALID_PAYMENT_TOKEN'));
  row('a malformed key with a refused name is refused for the key first (400 INVALID_IDEMPOTENCY_KEY)',
    errorProblem(await purchase(tokenA, 'not a valid key!', { passengerName: refusedPassengerNames[0][1] }), 400, 'INVALID_IDEMPOTENCY_KEY'));
  row('another traveler sending the bought key with a refused name gets the ordinary 400 INVALID_TRAVELER',
    errorProblem(await purchase(tokenB, key, { passengerName: refusedPassengerNames[0][1] }), 400, 'INVALID_TRAVELER', 'passengerName'));

  const ownTrips = await trips(tokenA);
  row('the buyer has exactly one trip after every replay, conflict and refusal', ownTrips.length === 1 && ownTrips[0].id === bookingId ? null : `${ownTrips.length} trips`);
  const otherTrips = await trips(tokenB);
  row('the other traveler has no trip', otherTrips.length === 0 ? null : `${otherTrips.length} trips`);
} catch (error) {
  row('unexpected', String(error?.message ?? error).split('\n')[0]);
} finally {
  // Cancel the stay so the shared queues stay bounded (fee tier: refund less the fee), then close both sessions.
  if (bookingId && ownerToken) {
    try {
      const path = '/v1/trips/' + bookingId;
      for (let attempt = 0; attempt < 40; attempt++) {
        const trip = await request('GET', path, { token: ownerToken });
        if (trip.data?.status === 'confirmed') break;
        await new Promise(done => setTimeout(done, 300));
      }
      const cancellation = expect(await request('POST', path + '/cancellation-quote', { token: ownerToken, body: {} }), 201, 'Cancellation quote');
      const cancelled = await request('POST', path + '/cancel', { token: ownerToken, body: { quoteId: cancellation.id } });
      row('cleanup: the stay is cancelled (cancellation pending or cancelled)',
        cancelled.status === 202 && ['cancellation_pending', 'cancelled'].includes(cancelled.data?.status) ? null : `got ${cancelled.status} ${cancelled.data?.status ?? cancelled.data?.error?.code ?? ''}`);
    } catch (error) {
      row('cleanup: the stay is cancelled', String(error?.message ?? error).split('\n')[0]);
    }
  }
  for (const token of sessions) await request('DELETE', '/v1/session', { token }).catch(() => {});
  const failed = results.filter(r => r.result === 'fail');
  writeFileSync(out.file(summaryDir, 'summary.json'), JSON.stringify({ suite: 'purchase-replay', passed: results.length - failed.length,
    failed: failed.length, steps: results }, null, 2) + '\n', { mode: 0o600 });
  console.log(`${failed.length ? 'FAIL' : 'PASS'} purchase-replay: ${results.length - failed.length}/${results.length} checks passed. Output: ${out.root}`);
  process.exitCode = failed.length ? 1 : 0;
}
