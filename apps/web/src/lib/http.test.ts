import { describe, expect, it } from "vitest";
import { ApiError, countdownCodes, countdownMessage, decodeResponse, failureMessages, maxRetryAfterSeconds, message, retryAfterSeconds, retryCopy } from "./http";

const errorResponse = (status: number, error: Record<string, unknown>, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify({ error }), { status, headers: { "Content-Type": "application/json", ...headers } });

async function refusal(response: Response) {
  try {
    await decodeResponse(response);
  } catch (error) {
    return error as ApiError;
  }
  throw new Error("expected a refusal");
}

describe("decodeResponse: Error.error.field (contract v1.2)", () => {
  it("keeps the field a 4xx validation error names", async () => {
    const error = await refusal(errorResponse(400, { code: "INVALID_DATES", message: "Enter valid local travel dates.", field: "pickupDate" }));
    expect(error).toBeInstanceOf(ApiError);
    expect([error.status, error.code, error.field]).toEqual([400, "INVALID_DATES", "pickupDate"]);
    expect(error.message).toBe("Enter valid local travel dates.");
  });

  it("ignores a field on a 5xx, a non-string field and anything that is not a plain field name", async () => {
    expect((await refusal(errorResponse(503, { code: "UNAVAILABLE", message: "x", field: "pickupDate" }))).field).toBeUndefined();
    expect((await refusal(errorResponse(400, { code: "INVALID_DATES", message: "x", field: 42 }))).field).toBeUndefined();
    expect((await refusal(errorResponse(400, { code: "INVALID_DATES", message: "x", field: "<img src=x>" }))).field).toBeUndefined();
    expect((await refusal(errorResponse(400, { code: "INVALID_DATES", message: "x" }))).field).toBeUndefined();
  });
});

describe("decodeResponse: Retry-After", () => {
  it("reads whole seconds on 429 and 503", async () => {
    expect((await refusal(errorResponse(429, { code: "TOO_MANY_ATTEMPTS", message: "x" }, { "Retry-After": "840" }))).retryAfter).toBe(840);
    expect((await refusal(errorResponse(503, { code: "SERVICE_BUSY", message: "x" }, { "Retry-After": "1" }))).retryAfter).toBe(1);
  });

  it("ignores it on other statuses, when missing, zero, an HTTP date or junk, and caps it", async () => {
    expect((await refusal(errorResponse(409, { code: "SOLD_OUT", message: "x" }, { "Retry-After": "30" }))).retryAfter).toBeUndefined();
    expect((await refusal(errorResponse(429, { code: "RATE_LIMITED", message: "x" }))).retryAfter).toBeUndefined();
    expect(retryAfterSeconds(429, "0")).toBeUndefined();
    expect(retryAfterSeconds(429, "Wed, 21 Oct 2026 07:28:00 GMT")).toBeUndefined();
    expect(retryAfterSeconds(429, "-5")).toBeUndefined();
    expect(retryAfterSeconds(429, "12.5")).toBeUndefined();
    expect(retryAfterSeconds(429, "86400")).toBe(maxRetryAfterSeconds);
  });

  it("words the wait in seconds, then whole minutes rounded up", () => {
    expect(retryCopy(1)).toBe("Try again in 1 second.");
    expect(retryCopy(45)).toBe("Try again in 45 seconds.");
    expect(retryCopy(119)).toBe("Try again in 119 seconds.");
    expect(retryCopy(840)).toBe("Try again in 14 minutes.");
    expect(retryCopy(841)).toBe("Try again in 15 minutes.");
  });
});

describe("ApiError", () => {
  it("stays compatible with the three-argument form", () => {
    const error = new ApiError(409, "SOLD_OUT", "Gone.");
    expect(error.field).toBeUndefined();
    expect(error.retryAfter).toBeUndefined();
  });
});

// PM decisions 53 and 54: the traveler sentences the web shares with mobile (tests/contract/limits-parity.test.mjs pins
// both apps' copies against each other).
describe("failure sentences (PM decisions 53 and 54)", () => {
  it("words the three shared sentences exactly", () => {
    expect(failureMessages).toEqual({
      rateLimited: "Too many attempts. Wait a few minutes, then try again.",
      rateLimitedWait: "Too many attempts.",
      providerUnavailable: "Our travel partner is not answering. Try again in a moment.",
    });
  });

  it("PROVIDER_UNAVAILABLE gets its own sentence wherever message() is shown, with or without Retry-After (allowed)", () => {
    expect(message(new ApiError(503, "PROVIDER_UNAVAILABLE", "The provider is temporarily unavailable."))).toBe(failureMessages.providerUnavailable);
    expect(message(new ApiError(503, "PROVIDER_UNAVAILABLE", "x", { retryAfter: 5 }))).toBe(failureMessages.providerUnavailable);
    expect(countdownMessage(new ApiError(503, "PROVIDER_UNAVAILABLE", "x", { retryAfter: 5 }))).toBe(failureMessages.providerUnavailable);
  });

  it("other codes keep the server's sentence, 503s included (denied)", () => {
    for (const [status, code] of [[503, "MOCK_PROVIDER_OUTAGE"], [503, "PROVIDER_MISCONFIGURED"], [503, "SERVICE_BUSY"], [409, "QUOTE_USED"], [503, "SUPPLIER_UNAVAILABLE"]] as const) {
      expect(message(new ApiError(status, code, "Server words."))).toBe("Server words.");
      expect(countdownMessage(new ApiError(status, code, "Server words.", { retryAfter: 4 }))).toBe("Server words.");
    }
    expect(message(new TypeError("Failed to fetch"))).toBe("The service could not be reached. Check your connection and try again.");
  });

  it("beside a countdown, RATE_LIMITED with Retry-After reads \"Too many attempts.\" and leaves the time to the countdown (allowed)", () => {
    expect(countdownMessage(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again in 30 seconds.", { retryAfter: 30 }))).toBe("Too many attempts.");
    // An upstream throttle answers RATE_LIMITED at 503; the code decides, as on mobile.
    expect(countdownMessage(new ApiError(503, "RATE_LIMITED", "x", { retryAfter: 2 }))).toBe("Too many attempts.");
  });

  it("without Retry-After RATE_LIMITED keeps the sentence that asks to wait; other refusals are not reworded (denied)", () => {
    expect(countdownMessage(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later."))).toBe(failureMessages.rateLimited);
    // A lock without Retry-After is not reworded here (sign-in and create account word it in authErrorMessage).
    expect(countdownMessage(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.")))
      .toBe("Too many attempts. Wait 15 minutes, then try again.");
    // PM decision 129 (17): message() alone (surfaces without a countdown) asks to wait, never the server's own wording.
    expect(message(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again in 30 seconds.", { retryAfter: 30 }))).toBe(failureMessages.rateLimited);
  });

  // PM decision 129 (17): every surface without a countdown words RATE_LIMITED as mobile does (decision 53).
  it("without a countdown, RATE_LIMITED reads the wait sentence, with or without Retry-After (allowed)", () => {
    expect(message(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later."))).toBe("Too many attempts. Wait a few minutes, then try again.");
    expect(message(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later.", { retryAfter: 45 }))).toBe(failureMessages.rateLimited);
    // An upstream throttle at 503: the code decides, as on mobile.
    expect(message(new ApiError(503, "RATE_LIMITED", "x"))).toBe(failureMessages.rateLimited);
    // The countdown surfaces are unchanged: with Retry-After the countdown gives the time, without it the same sentence.
    expect(countdownMessage(new ApiError(429, "RATE_LIMITED", "x", { retryAfter: 45 }))).toBe(failureMessages.rateLimitedWait);
    expect(countdownMessage(new ApiError(429, "RATE_LIMITED", "x"))).toBe(failureMessages.rateLimited);
  });

  it("without a countdown, other 429s and other codes are not reworded (denied)", () => {
    for (const [status, code] of [[429, "TOO_MANY_ATTEMPTS"], [429, "TOO_MANY_REQUESTS"], [429, "rate_limited"], [503, "SERVICE_BUSY"], [409, "QUOTE_EXPIRED"]] as const) {
      expect(message(new ApiError(status, code, "Server words."))).toBe("Server words.");
      expect(message(new ApiError(status, code, "Server words.", { retryAfter: 30 }))).toBe("Server words.");
    }
  });

  it("a 429 whose body names no code is the throttle, as on mobile (TravelFailure.defaultCodeForStatus); other statuses stay UNAVAILABLE", async () => {
    const bare = await refusal(new Response("{}", { status: 429 }));
    expect([bare.status, bare.code, bare.retryAfter]).toEqual([429, "RATE_LIMITED", undefined]);
    expect(message(bare)).toBe(failureMessages.rateLimited);
    const timed = await refusal(new Response("not json", { status: 429, headers: { "Retry-After": "20" } }));
    expect([timed.code, timed.retryAfter, countdownMessage(timed), message(timed)]).toEqual(["RATE_LIMITED", 20, failureMessages.rateLimitedWait, failureMessages.rateLimited]);
    // A named code is kept, and a code-less 503 is still UNAVAILABLE with the generic sentence.
    expect((await refusal(errorResponse(429, { code: "TOO_MANY_ATTEMPTS", message: "x" }))).code).toBe("TOO_MANY_ATTEMPTS");
    const down = await refusal(new Response("{}", { status: 503 }));
    expect([down.code, message(down)]).toEqual(["UNAVAILABLE", "This service is temporarily unavailable. Try again."]);
  });

  // PM decision 62: the password lock beside its countdown reads like the throttle, as on mobile.
  it("beside a countdown, TOO_MANY_ATTEMPTS with Retry-After reads \"Too many attempts.\" instead of the fixed 15 minutes (allowed)", () => {
    expect(countdownCodes).toEqual(["RATE_LIMITED", "TOO_MANY_ATTEMPTS"]);
    for (const seconds of [1, 125, 900]) {
      expect(countdownMessage(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.", { retryAfter: seconds })))
        .toBe("Too many attempts.");
    }
    // message() alone keeps the server's sentence: only a countdown surface may drop the time from the notice.
    expect(message(new ApiError(429, "TOO_MANY_ATTEMPTS", "Too many attempts. Wait 15 minutes, then try again.", { retryAfter: 900 })))
      .toBe("Too many attempts. Wait 15 minutes, then try again.");
  });

  it("no other code reads \"Too many attempts.\" beside a countdown, 429s and Retry-After included (denied)", () => {
    for (const [status, code] of [[429, "TOO_MANY_REQUESTS"], [429, "too_many_attempts"], [503, "SERVICE_BUSY"], [401, "INVALID_CREDENTIALS"], [429, "UNAVAILABLE"]] as const) {
      expect(countdownMessage(new ApiError(status, code, "Server words.", { retryAfter: 30 }))).toBe("Server words.");
    }
  });
});

describe("decodeResponse: Error.error.clientSecret (contract v1.2.5)", () => {
  it("keeps a PaymentIntent client secret only on a 402 PAYMENT_STEP_UP_REQUIRED, never in the message", async () => {
    const error = await refusal(errorResponse(402, { code: "PAYMENT_STEP_UP_REQUIRED", message: "Complete the card verification and retry.", clientSecret: "pi_1_secret_2" }));
    expect(error.clientSecret).toBe("pi_1_secret_2");
    expect(error.message).not.toContain("pi_1");
    expect((await refusal(errorResponse(402, { code: "PAYMENT_DECLINED", message: "x", clientSecret: "pi_1_secret_2" }))).clientSecret).toBeUndefined();
    expect((await refusal(errorResponse(402, { code: "PAYMENT_STEP_UP_REQUIRED", message: "x", clientSecret: "<script>" }))).clientSecret).toBeUndefined();
    expect((await refusal(errorResponse(400, { code: "PAYMENT_STEP_UP_REQUIRED", message: "x", clientSecret: "pi_1_secret_2" }))).clientSecret).toBeUndefined();
  });
});
