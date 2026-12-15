// JSON responses and the single error envelope: { error: { code, message, field?, clientSecret? } }.
import { isStepUpClientSecret } from '../modules/bookings/payment-methods.mjs';

// Validation errors also carry details.field. The request handler renders it (includeField) as Error.error.field,
// which the published contract (packages/contracts/openapi.json Error, v1.1.0) documents as optional.

export const securityHeaders = Object.freeze({
  'Content-Type': 'application/json; charset=utf-8',
  'Cache-Control': 'private, no-store',
  'Content-Security-Policy': "default-src 'none'; frame-ancestors 'none'",
  'X-Content-Type-Options': 'nosniff',
  'Referrer-Policy': 'no-referrer',
});

/** Writes a JSON body with the security headers. `extraHeaders` must come from retryAfterHeaders(). */
export function sendJson(response, status, body, correlationId, extraHeaders = {}) {
  // Serialize before writing headers: a body that cannot be serialized then still reaches the error
  // envelope instead of failing a second writeHead (an unhandled rejection in the request handler).
  const payload = JSON.stringify(body);
  response.writeHead(status, { ...securityHeaders, ...extraHeaders, 'X-Correlation-ID': correlationId });
  response.end(payload);
}

const retryAfterValue = /^[0-9]{1,5}$/;
const retryStatuses = new Set([429, 503]);
const maxRetryAfterSeconds = 86_400;
// Codes the contract says always carry Retry-After, with the hint used when the error brings none (or an
// unusable one): RATE_LIMITED and SERVICE_BUSY are short waits; TOO_MANY_ATTEMPTS is the 15-minute lockout.
export const retryAfterDefaults = Object.freeze({ RATE_LIMITED: 60, SERVICE_BUSY: 1, TOO_MANY_ATTEMPTS: 900 });

/**
 * The Retry-After header for a thrown error. Only 429 and 503 responses carry it. The hint comes from the
 * error's own Retry-After header (a whole number of seconds, 1-5 digits, as security/throttle.mjs and
 * work-queue.mjs produce), else its integer retryAfterSeconds (provider errors), else the documented default
 * for RATE_LIMITED, SERVICE_BUSY and TOO_MANY_ATTEMPTS. No other header and no caller-controlled text can
 * reach the response.
 * @param {unknown} error
 * @param {number} status the status errorResponse() chose
 * @param {string} [code] the code errorResponse() chose (defaults to the error's own code)
 * @returns {{'Retry-After'?: string}}
 */
export function retryAfterHeaders(error, status, code = error?.code) {
  if (!retryStatuses.has(status)) return {};
  const value = error?.headers?.['Retry-After'];
  if (typeof value === 'string' && retryAfterValue.test(value) && Number(value) > 0 && Number(value) <= maxRetryAfterSeconds) {
    return { 'Retry-After': String(Number(value)) };
  }
  const seconds = error?.retryAfterSeconds;
  if (Number.isSafeInteger(seconds) && seconds > 0 && seconds <= maxRetryAfterSeconds) return { 'Retry-After': String(seconds) };
  const fallback = typeof code === 'string' && Object.hasOwn(retryAfterDefaults, code) ? retryAfterDefaults[code] : undefined;
  return fallback ? { 'Retry-After': String(fallback) } : {};
}

const codePattern = /^[A-Z_]{3,64}$/;
const fieldPattern = /^[A-Za-z][A-Za-z0-9_]{0,40}$/;

/**
 * Maps any thrown value to a status and envelope. Only ServiceError-shaped errors with a 4xx/5xx status and
 * an upper-case code are "expected"; everything else is a generic 500 with no internal detail.
 * @param {unknown} error
 * @param {{includeField?: boolean}} [options]
 * @returns {{status: number, body: {error: {code: string, message: string, field?: string, clientSecret?: string}}, logCode: string | null}}
 */
export function errorResponse(error, { includeField = false } = {}) {
  const expected = Number.isInteger(error?.status) && error.status >= 400 && error.status < 600 &&
    typeof error.code === 'string' && codePattern.test(error.code);
  const status = expected ? error.status : 500;
  const code = expected ? error.code : 'REQUEST_FAILED';
  const message = expected && error.status < 500 && error.message !== error.code
    ? error.message
    : status >= 500 ? 'The service is temporarily unavailable.' : 'This action is unavailable.';
  const field = includeField && expected && status < 500 && typeof error.details?.field === 'string' && fieldPattern.test(error.details.field)
    ? error.details.field
    : undefined;
  // A 3-D Secure step-up the payer's client completes itself (Stripe handleNextAction) carries the PaymentIntent client
  // secret to that client, and only there: never in a log line (logCode) or a message.
  const clientSecret = expected && status === 402 && code === 'PAYMENT_STEP_UP_REQUIRED' && isStepUpClientSecret(error.details?.clientSecret)
    ? error.details.clientSecret
    : undefined;
  return {
    status,
    body: { error: { code, message, ...(field ? { field } : {}), ...(clientSecret ? { clientSecret } : {}) } },
    logCode: status >= 500 ? code : null,
  };
}
