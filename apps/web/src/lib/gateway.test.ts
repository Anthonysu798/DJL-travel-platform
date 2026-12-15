import { describe, expect, it } from "vitest";
import {
  bodyTooLarge, cookieOptions, cookieSecure, correlationId, csrfAllowed, validCorrelationId, expectedOrigins, forwardedFor, isJsonRequest,
  maxBodyBytes, originPolicy, readBoundedText, retryAfter, sessionCookieName, upstreamIsJson, type RequestFacts,
} from "./gateway";
import { clearsSessionCookie, gatewayRoutes, isAllowedRoute, opensSession, rewriteRequestBody } from "./gateway-routes";

const facts = (host: string | null, forwardedProto: string | null = null, forwardedHost: string | null = null): RequestFacts =>
  ({ host, forwardedProto, forwardedHost });
const split = (path: string) => path.split("/");

describe("traveler gateway allowlist", () => {
  it("allows every listed method and path, with a concrete id in place of {id}", () => {
    for (const [method, templates] of Object.entries(gatewayRoutes)) {
      for (const template of templates) {
        expect(isAllowedRoute(method, split(template.replace("{domain}", "travel").replace("{type}", "destination").replace("{id}", "hotel-refund_01"))), `${method} ${template}`).toBe(true);
      }
    }
  });

  it("rejects favorites outside Travel destinations", () => {
    expect(isAllowedRoute("PUT", split("v1/favorites/shop/destination/a"))).toBe(false);
    expect(isAllowedRoute("DELETE", split("v1/favorites/travel/account/a"))).toBe(false);
  });

  it("allows car search and car offers, which reuse the generic offer route", () => {
    expect(isAllowedRoute("GET", split("v1/cars"))).toBe(true);
    expect(isAllowedRoute("GET", split("v1/offers/car-refundable"))).toBe(true);
    expect(isAllowedRoute("POST", split("v1/cars"))).toBe(false);
  });

  it.each([
    ["GET", ["v1", "staff", "cases"]],
    ["GET", ["v1", "session", "challenge"]],
    ["POST", ["v1", "session", "enroll"]],
    ["POST", ["v1", "session", "step-up"]],
    ["GET", ["v1", "trips", "abc", "receipt"]],
    ["DELETE", ["v1", "account"]],
    ["PATCH", ["v1", "account"]],
    ["GET", ["internal", "mock-webhooks", "travel"]],
    ["GET", ["v1", "trips", ".."]],
    ["GET", ["v1", "trips", "%2e%2e"]],
    ["GET", ["v1", "trips", "a/b"]],
    ["GET", ["v1", "offers", "a%2Fb"]],
    ["GET", ["v1", "offers", ""]],
    ["GET", ["v1", "offers", "x".repeat(121)]],
    ["GET", ["v1", "hotels", ""]],
    ["GET", []],
    ["constructor", ["v1", "session"]],
    ["toString", ["v1", "session"]],
  ])("refuses %s %j", (method, segments) => {
    expect(isAllowedRoute(method, segments)).toBe(false);
  });
});

describe("origin policy", () => {
  it("defaults to loopback hosts over http for local development", () => {
    const policy = originPolicy({});
    expect(policy).toEqual({ kind: "local" });
    expect(expectedOrigins(policy, facts("127.0.0.1:3000"))).toEqual(["http://127.0.0.1:3000"]);
    expect(expectedOrigins(policy, facts("localhost:3000"))).toEqual(["http://localhost:3000"]);
    expect(expectedOrigins(policy, facts("evil.example.test"))).toEqual([]);
    expect(expectedOrigins(policy, facts(null))).toEqual([]);
    expect(cookieSecure(policy, facts("localhost:3000", "https"))).toBe(false);
  });

  it("uses the configured public origins and ignores the Host header and request protocol", () => {
    const policy = originPolicy({ DJL_PUBLIC_ORIGIN: "https://www.example.test, https://app.example.test" });
    expect(policy).toEqual({ kind: "configured", origins: ["https://www.example.test", "https://app.example.test"], secure: true });
    expect(expectedOrigins(policy, facts("internal:3000", "http"))).toEqual(["https://www.example.test", "https://app.example.test"]);
    expect(cookieSecure(policy, facts("internal:3000", "http"))).toBe(true);
    expect(cookieSecure(originPolicy({ DJL_PUBLIC_ORIGIN: "http://localhost:3000" }), facts("x"))).toBe(false);
  });

  it("fails closed in production without an explicit https public origin", () => {
    expect(originPolicy({ DJL_ENVIRONMENT: "production" })).toEqual({ kind: "unconfigured" });
    expect(originPolicy({ DJL_ENVIRONMENT: "production", DJL_TRUST_PROXY: "1" })).toEqual({ kind: "unconfigured" });
    expect(originPolicy({ DJL_ENVIRONMENT: "production", DJL_PUBLIC_ORIGIN: "http://www.example.test" })).toEqual({ kind: "unconfigured" });
    const production = originPolicy({ DJL_ENVIRONMENT: "production", DJL_PUBLIC_ORIGIN: "https://www.example.test" });
    expect(production).toEqual({ kind: "configured", origins: ["https://www.example.test"], secure: true });
    expect(expectedOrigins({ kind: "unconfigured" }, facts("localhost:3000"))).toEqual([]);
    expect(cookieSecure({ kind: "unconfigured" }, facts("localhost:3000"))).toBe(true);
  });

  it.each(["https://www.example.test/", "https://www.example.test/path", "javascript:alert(1)", "www.example.test", " , "])(
    "treats a malformed public origin %j as unconfigured", (value) => {
      expect(originPolicy({ DJL_PUBLIC_ORIGIN: value }).kind).toBe("unconfigured");
    });

  it("derives the origin from a trusted proxy's forwarded headers only when asked to", () => {
    const policy = originPolicy({ DJL_TRUST_PROXY: "1" });
    expect(policy).toEqual({ kind: "proxy" });
    expect(expectedOrigins(policy, facts("internal:3000", "https", "www.example.test"))).toEqual(["https://www.example.test"]);
    expect(expectedOrigins(policy, facts("www.example.test", "https, http"))).toEqual(["https://www.example.test"]);
    expect(expectedOrigins(policy, facts("internal:3000", "ftp", "www.example.test"))).toEqual([]);
    expect(expectedOrigins(policy, facts("internal:3000", "https", "evil host"))).toEqual([]);
    expect(cookieSecure(policy, facts("internal", "https"))).toBe(true);
    expect(cookieSecure(policy, facts("internal", "http"))).toBe(false);
    expect(originPolicy({ DJL_TRUST_PROXY: "yes" })).toEqual({ kind: "local" });
  });
});

describe("CSRF decision", () => {
  const expected = ["https://www.example.test"];
  it("lets safe methods through", () => {
    expect(csrfAllowed({ method: "GET", origin: null, fetchSite: "cross-site", expected })).toBe(true);
  });
  it.each(["POST", "PUT", "DELETE"])("checks Origin and Sec-Fetch-Site on %s", (method) => {
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: "same-origin", expected })).toBe(true);
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: null, expected })).toBe(true);
    expect(csrfAllowed({ method, origin: "https://evil.example.test", fetchSite: "same-origin", expected })).toBe(false);
    expect(csrfAllowed({ method, origin: null, fetchSite: "same-origin", expected })).toBe(false);
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: "cross-site", expected })).toBe(false);
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: "same-site", expected })).toBe(false);
    expect(csrfAllowed({ method, origin: "null", fetchSite: null, expected })).toBe(false);
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: null, expected: [] })).toBe(false);
  });
});

describe("session cookie", () => {
  it("is HttpOnly, SameSite=Strict and scoped to the whole origin", () => {
    expect(cookieOptions(true)).toEqual({ httpOnly: true, sameSite: "strict", secure: true, path: "/" });
    expect(cookieOptions(false).secure).toBe(false);
  });
  it("uses the __Host- prefix in production and the plain name locally", () => {
    expect(sessionCookieName("djl_traveler_session", { DJL_ENVIRONMENT: "production" })).toBe("__Host-djl_traveler_session");
    expect(sessionCookieName("djl_traveler_session", {})).toBe("djl_traveler_session");
  });
  it("is cleared on sign-out and on any 401", () => {
    expect(clearsSessionCookie({ path: "v1/session", method: "DELETE", status: 200, hadToken: true })).toBe(true);
    expect(clearsSessionCookie({ path: "v1/trips", method: "GET", status: 401, hadToken: false })).toBe(true);
    expect(clearsSessionCookie({ path: "v1/trips", method: "GET", status: 403, hadToken: true })).toBe(false);
    expect(clearsSessionCookie({ path: "v1/session", method: "GET", status: 200, hadToken: true })).toBe(false);
  });
});

describe("request body rewriting", () => {
  it("keeps only alias and the traveler audience for alias sign-in and strips any proof", () => {
    const result = rewriteRequestBody("v1/session", JSON.stringify({ alias: "traveler_A", audience: "staff", proof: { x: 1 }, role: "admin" }), "traveler");
    expect(result).toEqual({ ok: true, body: JSON.stringify({ alias: "traveler_A", audience: "traveler" }) });
  });
  it("keeps only email and password for sign-up and password sign-in", () => {
    for (const path of ["v1/travelers", "v1/session/password"]) {
      const result = rewriteRequestBody(path, JSON.stringify({ email: "a@example.invalid", password: "p", audience: "staff" }), "traveler");
      expect(result).toEqual({ ok: true, body: JSON.stringify({ email: "a@example.invalid", password: "p" }) });
    }
  });
  it("passes other bodies through unchanged and refuses malformed session JSON", () => {
    expect(rewriteRequestBody("v1/quotes", '{"offerId":"hotel-refund","extra":1}', "traveler")).toEqual({ ok: true, body: '{"offerId":"hotel-refund","extra":1}' });
    expect(rewriteRequestBody("v1/session", "{", "traveler")).toEqual({ ok: false, message: "Choose a local account." });
    expect(rewriteRequestBody("v1/travelers", "not json", "traveler")).toEqual({ ok: false, message: "Enter an email and a password." });
    expect(rewriteRequestBody("v1/session", "[1]", "traveler")).toEqual({ ok: true, body: JSON.stringify({ audience: "traveler" }) });
  });
  it("names the session-opening paths", () => {
    expect(["v1/session", "v1/session/password", "v1/travelers"].every(opensSession)).toBe(true);
    expect(opensSession("v1/account")).toBe(false);
  });
});

describe("upstream handling and limits", () => {
  it("maps non-JSON upstream responses to 502 except 204", () => {
    expect(upstreamIsJson(200, "application/json; charset=utf-8")).toBe(true);
    expect(upstreamIsJson(204, "")).toBe(true);
    expect(upstreamIsJson(200, "text/html")).toBe(false);
    expect(upstreamIsJson(500, "")).toBe(false);
  });
  it("passes on only a numeric Retry-After", () => {
    expect(retryAfter("30")).toBe("30");
    expect(retryAfter("Wed, 21 Oct 2026 07:28:00 GMT")).toBeNull();
    expect(retryAfter(null)).toBeNull();
  });
  it("forwards the client address chain only behind a trusted proxy", () => {
    expect(forwardedFor({}, "198.51.100.1")).toBeNull();
    expect(forwardedFor({ DJL_TRUST_PROXY: "1" }, "198.51.100.1, 203.0.113.9")).toBe("198.51.100.1, 203.0.113.9");
    expect(forwardedFor({ DJL_TRUST_PROXY: "1" }, "198.51.100.1\r\nX-Evil: 1")).toBeNull();
  });
  it("bounds request bodies and requires JSON", () => {
    expect(bodyTooLarge("16385")).toBe(true);
    expect(bodyTooLarge("100", 16_385)).toBe(true);
    expect(bodyTooLarge(null, 16_384)).toBe(false);
    expect(bodyTooLarge(null)).toBe(false);
    expect(isJsonRequest("application/json")).toBe(true);
    expect(isJsonRequest("application/json; charset=utf-8")).toBe(true);
    expect(isJsonRequest("application/jsonp")).toBe(false);
    expect(isJsonRequest("text/plain")).toBe(false);
    expect(isJsonRequest(null)).toBe(false);
  });
});

describe("bounded body reading", () => {
  const streamOf = (chunks: Uint8Array[], onCancel?: () => void) => new ReadableStream<Uint8Array>({
    start(controller) {
      for (const chunk of chunks) controller.enqueue(chunk);
      if (!onCancel) controller.close();
    },
    cancel() { onCancel?.(); },
  });

  it("reads a body made of several chunks, including multi-byte characters split across them", async () => {
    const bytes = new TextEncoder().encode('{"alias":"café"}');
    await expect(readBoundedText(streamOf([bytes.slice(0, 14), bytes.slice(14)]))).resolves.toBe('{"alias":"café"}');
    await expect(readBoundedText(null)).resolves.toBe("");
  });

  it("accepts exactly the limit and refuses one byte more", async () => {
    await expect(readBoundedText(streamOf([new Uint8Array(10)]), 10)).resolves.toHaveLength(10);
    await expect(readBoundedText(streamOf([new Uint8Array(6), new Uint8Array(5)]), 10)).resolves.toBeNull();
  });

  it("stops reading and cancels a chunked body without Content-Length once it passes the limit", async () => {
    let cancelled = false;
    // The stream never closes, so only an early stop lets this resolve.
    const endless = streamOf([new Uint8Array(maxBodyBytes), new Uint8Array(1)], () => { cancelled = true; });
    await expect(readBoundedText(endless)).resolves.toBeNull();
    expect(cancelled).toBe(true);
  });
});

describe("correlation id", () => {
  const trusted = { DJL_TRUST_PROXY: "1" };
  it.each(["abcdefgh", "edge-req.0042_abc", "0f8e2c1a-5b3d-4e6f-8a9b-0c1d2e3f4a5b", "A" + "b".repeat(63)])("keeps the well-formed id %s from a trusted proxy", (value) => {
    expect(validCorrelationId(value)).toBe(value);
    expect(correlationId(trusted, value, () => "minted")).toBe(value);
  });

  it.each([null, "", "short", "-leading", ".leading", "has space", "a".repeat(65), "line\nbreak", "x".repeat(8) + "\u0000"])(
    "replaces %j with a minted id", (value) => {
      expect(validCorrelationId(value)).toBeNull();
      expect(correlationId(trusted, value, () => "minted-id-1")).toBe("minted-id-1");
    });

  it("never reuses an id a browser sent directly (no trusted proxy)", () => {
    expect(correlationId({}, "edge-req.0042_abc", () => "minted-id-2")).toBe("minted-id-2");
    expect(correlationId({ DJL_ENVIRONMENT: "production" }, "edge-req.0042_abc", () => "minted-id-3")).toBe("minted-id-3");
  });

  it("mints a UUID by default", () => {
    expect(correlationId({}, null)).toMatch(/^[0-9a-f-]{36}$/);
  });
});
