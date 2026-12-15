// PM decision 130 (7), with decisions 53 and 129 (17): the staff app words a 429 RATE_LIMITED refusal as the web does,
// "Too many attempts. Wait a few minutes, then try again.", wherever it shows one (a queue or record that cannot load,
// a refused decision, a passkey step), never the API's own "Too many requests…" text. The staff app shows no
// Retry-After countdown, so a Retry-After does not change the sentence.
import { describe, expect, it } from "vitest";
import { ApiError, decodeResponse, message, rateLimitedMessage } from "./http";
import { passkeyError } from "./passkey";

const refusal = async (response: Response) => {
  try {
    await decodeResponse(response);
  } catch (error) {
    return error as ApiError;
  }
  throw new Error("expected a refusal");
};

const json = (status: number, body: unknown, headers: Record<string, string> = {}) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", ...headers } });

describe("RATE_LIMITED in the staff app (PM decision 130 (7))", () => {
  it("reads the web's wait sentence, with or without Retry-After (allowed)", async () => {
    expect(rateLimitedMessage).toBe("Too many attempts. Wait a few minutes, then try again.");
    const named = await refusal(json(429, { error: { code: "RATE_LIMITED", message: "Too many requests. Try again later." } }));
    expect(message(named)).toBe(rateLimitedMessage);
    const timed = await refusal(json(429, { error: { code: "RATE_LIMITED", message: "Too many requests. Try again in 30 seconds." } },
      { "Retry-After": "30" }));
    expect(message(timed)).toBe(rateLimitedMessage);
    // An upstream throttle at 503: the code decides, as on the web and mobile.
    expect(message(new ApiError(503, "RATE_LIMITED", "Server words."))).toBe(rateLimitedMessage);
  });

  it("reads a 429 that names no code as the throttle, as the web does; other statuses stay UNAVAILABLE", async () => {
    const bare = await refusal(new Response("{}", { status: 429 }));
    expect([bare.status, bare.code]).toEqual([429, "RATE_LIMITED"]);
    expect(message(bare)).toBe(rateLimitedMessage);
    const text = await refusal(new Response("not json", { status: 429 }));
    expect(message(text)).toBe(rateLimitedMessage);
    const down = await refusal(new Response("{}", { status: 503 }));
    expect([down.code, message(down)]).toEqual(["UNAVAILABLE", "This service is temporarily unavailable. Try again."]);
  });

  it("words a passkey step refused with RATE_LIMITED the same way", () => {
    expect(passkeyError(new ApiError(429, "RATE_LIMITED", "Too many requests. Try again later."))).toBe(rateLimitedMessage);
  });

  it("keeps every other refusal's own words (denied)", () => {
    for (const [status, code] of [[429, "TOO_MANY_ATTEMPTS"], [429, "rate_limited"], [409, "VERSION_CONFLICT"], [403, "FORBIDDEN"]] as const) {
      expect(message(new ApiError(status, code, "Server words."))).toBe("Server words.");
      expect(passkeyError(new ApiError(status, code, "Server words."))).toBe("Server words.");
    }
    expect(passkeyError(new Error("Use a modern browser and passkey provider to enroll this account.")))
      .toBe("Use a modern browser and passkey provider to enroll this account.");
    expect(message(new TypeError("fetch failed"))).toBe("The service could not be reached. Check your connection and try again.");
  });
});
