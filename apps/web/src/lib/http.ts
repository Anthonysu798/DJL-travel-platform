import { DjlClient, type Transport } from "@contract";

/** Upper bound for a Retry-After wait the UI honours (the sign-in lock is at most 900 seconds). */
export const maxRetryAfterSeconds = 900;
// The request field a 4xx validation error names (contract v1.2 Error.error.field). Anything else is ignored.
const fieldPattern = /^[A-Za-z][A-Za-z0-9_.]{0,63}$/;

export class ApiError extends Error {
  /** The request field a 4xx validation error refers to, e.g. "passengerName" or "pickupDate". Map it to an input; never show it. */
  readonly field?: string;
  /** Whole seconds from Retry-After on a 429 or 503, when the server sent one. */
  readonly retryAfter?: number;
  /**
   * The PaymentIntent client secret a 402 PAYMENT_STEP_UP_REQUIRED carries in Stripe mode (contract v1.2.5): only for
   * stripe.handleNextAction. Never shown, stored or logged.
   */
  readonly clientSecret?: string;
  constructor(readonly status: number, readonly code: string, message: string, extra: { field?: string; retryAfter?: number; clientSecret?: string } = {}) {
    super(message);
    if (extra.field) this.field = extra.field;
    if (extra.retryAfter !== undefined) this.retryAfter = extra.retryAfter;
    if (extra.clientSecret) this.clientSecret = extra.clientSecret;
  }
}

const clientSecretPattern = /^pi_[A-Za-z0-9]{1,200}_secret_[A-Za-z0-9]{1,200}$/;

/** Retry-After as whole seconds (1 to maxRetryAfterSeconds), only for 429 and 503. HTTP dates and junk are ignored. */
export function retryAfterSeconds(status: number, value: string | null | undefined): number | undefined {
  if (status !== 429 && status !== 503) return undefined;
  if (!value || !/^\s*\d{1,6}\s*$/.test(value)) return undefined;
  const seconds = Number(value);
  return seconds > 0 ? Math.min(seconds, maxRetryAfterSeconds) : undefined;
}

export async function decodeResponse(response: Response): Promise<unknown> {
  if (response.status === 204) return {};
  const data = await response.json().catch(() => ({}));
  if (!response.ok) {
    const field = data?.error?.field;
    const secret = data?.error?.clientSecret;
    // A 429 that names no code is the throttle, as on mobile (TravelFailure.defaultCodeForStatus).
    throw new ApiError(response.status, data?.error?.code ?? (response.status === 429 ? "RATE_LIMITED" : "UNAVAILABLE"),
      data?.error?.message ?? "This service is temporarily unavailable. Try again.", {
        field: response.status >= 400 && response.status < 500 && typeof field === "string" && fieldPattern.test(field) ? field : undefined,
        retryAfter: retryAfterSeconds(response.status, response.headers.get("Retry-After")),
        clientSecret: response.status === 402 && data?.error?.code === "PAYMENT_STEP_UP_REQUIRED" && typeof secret === "string"
          && clientSecretPattern.test(secret) ? secret : undefined,
      });
  }
  return data;
}

const browserTransport: Transport = async (method, path, body, headers) => {
  const response = await fetch("/backend" + path, {
    method,
    headers: { ...headers, ...(body === undefined ? {} : { "Content-Type": "application/json" }) },
    body: body === undefined ? undefined : JSON.stringify(body),
    credentials: "same-origin",
    cache: "no-store",
    ...(method === "DELETE" && path === "/v1/session" ? { signal: AbortSignal.timeout(12_000) } : {}),
  });
  return decodeResponse(response);
};

export const client = new DjlClient(browserTransport);

/**
 * Traveler sentences for API failures, worded exactly as the mobile app words them (TravelFailure in
 * apps/mobile/lib/core/travel_failure.dart; tests/contract/limits-parity.test.mjs compares the two). PM decisions 53
 * and 62: a 429 RATE_LIMITED or TOO_MANY_ATTEMPTS beside a Retry-After countdown says only "Too many attempts." and the
 * countdown gives the time; without Retry-After RATE_LIMITED asks to wait. PM decision 54: PROVIDER_UNAVAILABLE has its
 * own sentence everywhere. PM decision 129 (17): every surface without a countdown (results, offer detail, checkout and
 * trip pages, the receipt's cancellation, account forms) words RATE_LIMITED as rateLimited too, never the API's own text.
 */
export const failureMessages = {
  rateLimited: "Too many attempts. Wait a few minutes, then try again.",
  rateLimitedWait: "Too many attempts.",
  providerUnavailable: "Our travel partner is not answering. Try again in a moment.",
} as const;

/**
 * What a traveler reads for a failure on a surface that shows no Retry-After countdown. RATE_LIMITED always asks to
 * wait a few minutes (failureMessages.rateLimited, PM decisions 53 and 129 (17)): with no countdown beside it, the
 * short "Too many attempts." would leave out the time, so a Retry-After does not change it here.
 */
export function message(error: unknown) {
  if (error instanceof ApiError && error.code === "PROVIDER_UNAVAILABLE") return failureMessages.providerUnavailable;
  if (error instanceof ApiError && error.code === "RATE_LIMITED") return failureMessages.rateLimited;
  return error instanceof ApiError
    ? error.message
    : "The service could not be reached. Check your connection and try again.";
}

/**
 * Refusals for too many attempts whose notice, beside a Retry-After countdown, leaves the time to the countdown: the
 * RATE_LIMITED throttle (PM decision 53) and the TOO_MANY_ATTEMPTS password lock (PM decision 62). The same codes as
 * the mobile app's TravelFailure._countdownCodes (tests/contract/limits-parity.test.mjs compares them).
 */
export const countdownCodes: readonly string[] = ["RATE_LIMITED", "TOO_MANY_ATTEMPTS"];

/**
 * The notice on a surface that shows a Retry-After countdown (checkout, sign-in, create account). A refusal of a
 * countdownCodes code that carries Retry-After reads "Too many attempts." and RetryNote's countdown alone gives the time
 * ("Try again in 30 seconds."), so the lock's fixed "Wait 15 minutes" never contradicts the seconds left (PM decisions
 * 53 and 62). Anything else is message(error): a RATE_LIMITED refusal without Retry-After asks the traveler to wait a
 * few minutes, and TOO_MANY_ATTEMPTS without Retry-After keeps its sentence (sign-in and create account word that lock
 * in authErrorMessage).
 */
export function countdownMessage(error: unknown) {
  if (error instanceof ApiError && error.retryAfter && countdownCodes.includes(error.code)) return failureMessages.rateLimitedWait;
  return message(error);
}

/** "Try again in 45 seconds" / "Try again in 3 minutes" for a Retry-After countdown. */
export function retryCopy(seconds: number) {
  if (seconds >= 120) {
    const minutes = Math.ceil(seconds / 60);
    return `Try again in ${minutes} minutes.`;
  }
  return `Try again in ${seconds} ${seconds === 1 ? "second" : "seconds"}.`;
}
