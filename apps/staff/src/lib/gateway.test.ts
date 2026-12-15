// @vitest-environment node
import { describe, expect, it } from "vitest";
import {
  cookieOptions, cookieSecure, correlationId, csrfAllowed, expectedOrigins, maxBodyBytes, originPolicy, readBoundedText, sessionCookieName,
  upstreamIsJson, validCorrelationId, type RequestFacts,
} from "./gateway";
import { clearsSessionCookie, gatewayRoutes, isAllowedRoute, opensSession, rewriteRequestBody } from "./gateway-routes";

const facts = (host: string | null, forwardedProto: string | null = null, forwardedHost: string | null = null): RequestFacts =>
  ({ host, forwardedProto, forwardedHost });
const split = (path: string) => path.split("/");

describe("staff gateway allowlist", () => {
  it("allows every listed method and path, with a concrete id in place of {id}", () => {
    for (const [method, templates] of Object.entries(gatewayRoutes)) {
      for (const template of templates) {
        expect(isAllowedRoute(method, split(template.replace("{id}", "0b6f1d0e-1c2d-4e5f-8a9b-0c1d2e3f4a5b"))), `${method} ${template}`).toBe(true);
      }
    }
  });

  it.each([
    ["GET", ["v1", "hotels"]],
    ["GET", ["v1", "cars"]],
    ["GET", ["v1", "account"]],
    ["POST", ["v1", "travelers"]],
    ["POST", ["v1", "session", "password"]],
    ["POST", ["v1", "quotes"]],
    ["POST", ["v1", "staff", "audit", "abc"]],
    ["POST", ["v1", "staff", "cases"]],
    ["PUT", ["v1", "account"]],
    ["GET", ["v1", "staff", "cases", "a", "b"]],
    ["GET", ["v1", "staff", "cases", ".."]],
    ["GET", ["v1", "staff", "cases", "a/b"]],
    ["GET", ["v1", "staff", "cases", "a%2Fb"]],
    ["GET", ["v1", "staff", "cases", ""]],
    ["GET", ["internal", "mock-webhooks", "payment"]],
    ["hasOwnProperty", ["v1", "session"]],
  ])("refuses %s %j", (method, segments) => {
    expect(isAllowedRoute(method, segments)).toBe(false);
  });
});

describe("staff origin and cookie decisions", () => {
  it("keeps the local default for http://localhost:3001 and refuses other hosts", () => {
    const policy = originPolicy({});
    expect(expectedOrigins(policy, facts("localhost:3001"))).toEqual(["http://localhost:3001"]);
    expect(expectedOrigins(policy, facts("staff.example.test"))).toEqual([]);
    expect(cookieSecure(policy, facts("localhost:3001"))).toBe(false);
  });

  it("uses the dedicated staff origin from configuration in production", () => {
    const env = { DJL_ENVIRONMENT: "production", DJL_PUBLIC_ORIGIN: "https://staff.example.test" };
    const policy = originPolicy(env);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "http"))).toEqual(["https://staff.example.test"]);
    expect(cookieSecure(policy, facts("10.0.0.5:3001", "http"))).toBe(true);
    expect(sessionCookieName("djl_staff_session", env)).toBe("__Host-djl_staff_session");
    expect(cookieOptions(true)).toEqual({ httpOnly: true, sameSite: "strict", secure: true, path: "/" });
    expect(originPolicy({ DJL_ENVIRONMENT: "production" }).kind).toBe("unconfigured");
  });

  // PM decision 37: the forwarded-header proxy mode, as the web copy proves it (apps/web/src/lib/gateway.test.ts).
  it("derives the staff origin and the Secure flag from a trusted proxy's forwarded headers only when asked to", () => {
    const policy = originPolicy({ DJL_TRUST_PROXY: "1" });
    expect(policy).toEqual({ kind: "proxy" });
    expect(originPolicy({ DJL_TRUST_PROXY: "true" })).toEqual({ kind: "proxy" });
    // X-Forwarded-Host wins over the internal Host; the first X-Forwarded-Proto value is the client's.
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "https", "staff.example.test"))).toEqual(["https://staff.example.test"]);
    expect(expectedOrigins(policy, facts("staff.example.test", "https, http"))).toEqual(["https://staff.example.test"]);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "HTTPS", "Staff.Example.Test"))).toEqual(["https://staff.example.test"]);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "http", "staff.example.test:8443"))).toEqual(["http://staff.example.test:8443"]);
    // Refused: no or an unknown protocol, a malformed host, no host at all.
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", null, "staff.example.test"))).toEqual([]);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "ftp", "staff.example.test"))).toEqual([]);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "https", "evil host"))).toEqual([]);
    expect(expectedOrigins(policy, facts("10.0.0.5:3001", "https", "staff.example.test/path"))).toEqual([]);
    expect(expectedOrigins(policy, facts(null, "https"))).toEqual([]);
    // Secure follows the client's protocol as the proxy reports it.
    expect(cookieSecure(policy, facts("10.0.0.5:3001", "https"))).toBe(true);
    expect(cookieSecure(policy, facts("10.0.0.5:3001", "https, http"))).toBe(true);
    expect(cookieSecure(policy, facts("10.0.0.5:3001", "http"))).toBe(false);
    expect(cookieSecure(policy, facts("10.0.0.5:3001", null))).toBe(false);
    // Only "1" or "true" turns proxy mode on; production never derives the origin from headers.
    expect(originPolicy({ DJL_TRUST_PROXY: "yes" })).toEqual({ kind: "local" });
    expect(originPolicy({ DJL_TRUST_PROXY: "1", DJL_ENVIRONMENT: "production" })).toEqual({ kind: "unconfigured" });
    // A configured public origin wins over forwarded headers.
    const configured = originPolicy({ DJL_TRUST_PROXY: "1", DJL_PUBLIC_ORIGIN: "https://staff.example.test" });
    expect(expectedOrigins(configured, facts("10.0.0.5:3001", "http", "evil.example.test"))).toEqual(["https://staff.example.test"]);
    expect(cookieSecure(configured, facts("10.0.0.5:3001", "http"))).toBe(true);
  });

  it("checks a proxied staff request against the forwarded origin (CSRF)", () => {
    const expected = expectedOrigins(originPolicy({ DJL_TRUST_PROXY: "1" }), facts("10.0.0.5:3001", "https", "staff.example.test"));
    expect(csrfAllowed({ method: "POST", origin: "https://staff.example.test", fetchSite: "same-origin", expected })).toBe(true);
    expect(csrfAllowed({ method: "POST", origin: "http://staff.example.test", fetchSite: "same-origin", expected })).toBe(false);
    expect(csrfAllowed({ method: "POST", origin: "https://www.example.test", fetchSite: "same-site", expected })).toBe(false);
  });

  it.each(["POST", "DELETE"])("refuses cross-site, missing-origin and cross-site fetch %s requests", (method) => {
    const expected = ["https://staff.example.test"];
    expect(csrfAllowed({ method, origin: "https://staff.example.test", fetchSite: "same-origin", expected })).toBe(true);
    expect(csrfAllowed({ method, origin: "https://www.example.test", fetchSite: "same-origin", expected })).toBe(false);
    expect(csrfAllowed({ method, origin: null, fetchSite: null, expected })).toBe(false);
    expect(csrfAllowed({ method, origin: "https://staff.example.test", fetchSite: "cross-site", expected })).toBe(false);
  });
});

describe("staff session rules", () => {
  it("keeps the passkey proof and forces the staff audience on sign-in", () => {
    const proof = { challengeId: "c", signature: "s" };
    const result = rewriteRequestBody("v1/session", JSON.stringify({ alias: "support", audience: "traveler", proof, role: "admin" }), "staff");
    expect(result).toEqual({ ok: true, body: JSON.stringify({ alias: "support", audience: "staff", proof }) });
    expect(rewriteRequestBody("v1/session", "{", "staff")).toEqual({ ok: false, message: "Choose a local account." });
    expect(rewriteRequestBody("v1/session/step-up", '{"challengeId":"c"}', "staff")).toEqual({ ok: true, body: '{"challengeId":"c"}' });
    expect(opensSession("v1/session")).toBe(true);
    expect(opensSession("v1/session/step-up")).toBe(false);
  });

  it("clears the cookie on sign-out and on 401 with a session, except on challenge and enrol", () => {
    expect(clearsSessionCookie({ path: "v1/session", method: "DELETE", status: 200, hadToken: true })).toBe(true);
    expect(clearsSessionCookie({ path: "v1/staff/cases", method: "GET", status: 401, hadToken: true })).toBe(true);
    expect(clearsSessionCookie({ path: "v1/staff/cases", method: "GET", status: 401, hadToken: false })).toBe(false);
    expect(clearsSessionCookie({ path: "v1/session/challenge", method: "POST", status: 401, hadToken: true })).toBe(false);
    expect(clearsSessionCookie({ path: "v1/session/enroll", method: "POST", status: 401, hadToken: true })).toBe(false);
    expect(clearsSessionCookie({ path: "v1/session/step-up", method: "POST", status: 403, hadToken: true })).toBe(false);
  });

  it("maps non-JSON upstream responses to 502", () => {
    expect(upstreamIsJson(502, "text/html")).toBe(false);
    expect(upstreamIsJson(200, "application/json")).toBe(true);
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
  const mint = () => "minted-0000-0000";

  it.each(["0b6f1d0e-1c2d-4e5f-8a9b-0c1d2e3f4a5b", "edge.req_12345678", "A1234567"])("accepts the well-formed id %j", (value) => {
    expect(validCorrelationId(value)).toBe(value);
  });

  it.each([null, undefined, "", "short", "-leading-dash-123", "has space 12345", "a".repeat(65), "line\nbreak123", "x=1;drop12345", "ünicode-12345"])(
    "refuses %j", (value) => { expect(validCorrelationId(value)).toBeNull(); },
  );

  it("reuses a valid inbound id only behind a trusted proxy", () => {
    expect(correlationId({ DJL_TRUST_PROXY: "1" }, "edge.req_12345678", mint)).toBe("edge.req_12345678");
    expect(correlationId({ DJL_TRUST_PROXY: "true", DJL_ENVIRONMENT: "production" }, "edge.req_12345678", mint)).toBe("edge.req_12345678");
  });

  it("mints a fresh id for a browser-supplied, missing or malformed id", () => {
    expect(correlationId({}, "edge.req_12345678", mint)).toBe("minted-0000-0000");
    expect(correlationId({ DJL_ENVIRONMENT: "production" }, "edge.req_12345678", mint)).toBe("minted-0000-0000");
    expect(correlationId({ DJL_TRUST_PROXY: "1" }, null, mint)).toBe("minted-0000-0000");
    expect(correlationId({ DJL_TRUST_PROXY: "1" }, "bad id with spaces", mint)).toBe("minted-0000-0000");
  });

  it("mints a valid UUID by default", () => {
    const id = correlationId({}, null);
    expect(id).toMatch(/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/);
    expect(validCorrelationId(id)).toBe(id);
    expect(correlationId({}, null)).not.toBe(id);
  });
});
