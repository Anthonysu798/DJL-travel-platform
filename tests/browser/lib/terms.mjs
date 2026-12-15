// Helpers for the wave 2g checks (PM decisions 18, 19 and 23): hotel and flight result-card cancellation wording,
// the flight detail's cancellation policy section, and the purchase replay outcomes. Pure functions over page text
// and API results, with unit tests in terms.test.mjs.
import { refundableChip } from './cars.mjs';

const plain = text => String(text ?? '').replace(/[  ]/g, ' ').replace(/\s+/g, ' ').trim();

// The generic terms sentence of a refundable hotel or flight rate (offer.terms), e.g. "Cancel before the deadline for a
// refund less a USD 25.00 fee."
const GENERIC_FEE_TERMS = /Cancel before the deadline for a refund/;
// The dated ended sentences of the detail and checkout ("The cancellation deadline passed at <date · HH:MM> …",
// "Free cancellation ended at …"). A result card uses the brief, undated line instead (PM decision 19).
const DATED_ENDED = /The cancellation deadline passed at|Free cancellation ended at/;

/**
 * What a hotel or flight result card says about cancellation: the Refundable chip, the generic fee terms, the brief
 * ended lines of PM decision 19 ("The cancellation deadline has passed." for a fee tier, "Free cancellation has ended."
 * for a free tier), and whether the card uses a dated ended sentence of the detail instead (it must not).
 */
export function feeCardTerms(text) {
  const body = plain(text);
  const feeEnded = /The cancellation deadline has passed\./.test(body);
  const freeEnded = /Free cancellation has ended\./.test(body);
  return { chip: refundableChip(body), generic: GENERIC_FEE_TERMS.test(body), feeEnded, freeEnded, datedEnded: DATED_ENDED.test(body) };
}

/**
 * Problems with a fee-tier result card (hotel or flight). `expect: 'open'` (before the deadline): the chip and the
 * generic terms are shown and no ended line. `expect: 'ended'` (shown again after the deadline, PM decisions 18 and 19):
 * "The cancellation deadline has passed." with no date, never "Free cancellation has ended.", no chip and no generic
 * terms. [] when the card follows the rule.
 */
export function feeCardProblems(text, { expect } = {}) {
  if (!['open', 'ended'].includes(expect)) throw new Error('expect is open or ended.');
  const card = feeCardTerms(text);
  const problems = [];
  if (expect === 'open') {
    if (!card.chip) problems.push('no Refundable chip');
    if (!card.generic) problems.push('no generic "Cancel before the deadline for a refund …" terms');
    if (card.feeEnded || card.freeEnded) problems.push('an ended line before the deadline');
    return problems;
  }
  if (!card.feeEnded) problems.push('no "The cancellation deadline has passed."');
  if (card.freeEnded) problems.push('the free-tier "Free cancellation has ended." on a fee tier');
  if (card.datedEnded) problems.push('a dated ended sentence instead of the brief card line');
  if (card.chip) problems.push('Refundable chip');
  if (card.generic) problems.push('generic "Cancel before the deadline for a refund …" terms');
  return problems;
}

/**
 * Problems with the "Cancellation terms" section of a nonrefundable flight's detail (section[aria-labelledby=
 * policy-heading]): it must say "No refund after booking." and promise no refund, fee or deadline. `text` is the
 * section's text, or null when the section is missing.
 */
export function nonrefundablePolicyProblems(text) {
  if (text === null || text === undefined) return ['no section[aria-labelledby=policy-heading]'];
  const body = plain(text);
  const problems = [];
  if (!/No refund after booking\./.test(body)) problems.push('no "No refund after booking."');
  if (/Free cancellation|Cancel before|refund less|Refundable(?![A-Za-z])/.test(body.replace(/No refund after booking\./, ''))) {
    problems.push(`a refund promise: "${body.slice(0, 160)}"`);
  }
  if (!body) problems.push('an empty policy');
  return problems;
}

/**
 * A problem with an API result ({status, data}) that should be `status` with error code `code` (and, when given, the
 * envelope's field: { error: { code, message, field? } }), or null when it is. Never quotes the response body: error
 * codes and fields only.
 */
export function errorProblem(result, status, code, field) {
  const got = `${result?.status} ${result?.data?.error?.code ?? '(no error code)'}`;
  if (result?.status !== status || result?.data?.error?.code !== code) return `expected ${status} ${code}, got ${got}`;
  if (field !== undefined && result.data.error.field !== field) {
    return `expected field ${field}, got ${result.data.error.field ?? '(none)'}`;
  }
  return null;
}

/** A problem with a purchase replay (status 202 and the first booking's id), or null. Ids are never quoted. */
export function replayProblem(result, bookingId) {
  if (result?.status !== 202) return `expected 202, got ${result?.status} ${result?.data?.error?.code ?? ''}`.trim();
  if (!bookingId || result.data?.id !== bookingId) return 'replay returned a different booking id';
  return null;
}

/**
 * Refused passenger names that the server's cleaning refuses (PM decision 23 tests): a NUL, over 90 characters, a JSON
 * number instead of a string and a line separator. Each is INVALID_TRAVELER (field passengerName) on a new key
 * and must be IDEMPOTENCY_CONFLICT on a key that already bought.
 */
export const refusedPassengerNames = Object.freeze([
  ['a NUL character', 'QA Synthetic\u0000Guest'],
  ['91 characters', 'Q'.repeat(91)],
  ['a number instead of a string', 12345],
  ['a line separator', 'QA Synthetic Guest'],
]);

/**
 * Other refused purchase fields for a key that already bought (PM decision 23 names acceptedTotal and paymentToken
 * beside the traveler fields): each is the ordinary 400 on a new key and must be IDEMPOTENCY_CONFLICT on the bought
 * key, never a replay and never a 400. Values are synthetic.
 */
export const refusedPurchaseFields = Object.freeze([
  ['acceptedTotalMinor 0', { acceptedTotalMinor: 0 }],
  ['acceptedTotalMinor as a string', { acceptedTotalMinor: '100' }],
  ['a malformed paymentToken', { paymentToken: 'not a token' }],
  ['no paymentToken', { paymentToken: null }],
]);

/**
 * A problem with concurrent purchases sent under ONE key (results of Promise.all), or null: every answer must be 202
 * with one and the same booking id (one booking, no 409 or 5xx between racing retries). Ids are never quoted.
 */
export function sameBookingProblem(results) {
  if (!Array.isArray(results) || results.length < 2) return 'expected at least two concurrent results';
  const statuses = results.map(result => `${result?.status}${result?.data?.error?.code ? ' ' + result.data.error.code : ''}`);
  if (results.some(result => result?.status !== 202)) return `expected 202 from every request, got ${statuses.join(', ')}`;
  const ids = new Set(results.map(result => result.data?.id));
  if (ids.has(undefined) || ids.size !== 1) return `expected one booking id, got ${ids.size}`;
  return null;
}

// A 12-hour clock time ("3:00 PM", "3 p.m."): the product writes 24-hour times only (DESIGN copy rules).
const TWELVE_HOUR = /\b\d{1,2}(?::\d{2})?\s?(?:AM|PM|a\.m\.|p\.m\.)(?![A-Za-z])/i;

/** The first 12-hour time in `text` with a little context, or null when every time is 24-hour. */
export function twelveHourProblem(text) {
  const body = plain(text);
  const match = TWELVE_HOUR.exec(body);
  return match ? `12-hour time: "${body.slice(Math.max(0, match.index - 30), match.index + match[0].length + 30)}"` : null;
}
