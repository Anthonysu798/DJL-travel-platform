import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";

vi.mock("next/headers", () => ({ cookies: async () => ({ get: () => undefined }) }));

import { DELETE, GET, POST } from "./route";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
let fetchMock: ReturnType<typeof vi.fn>;

beforeEach(() => {
  vi.stubEnv("DJL_ENVIRONMENT", "development");
  vi.stubEnv("DJL_PUBLIC_ORIGIN", "");
  vi.stubEnv("DJL_TRUST_PROXY", "");
  vi.stubEnv("API_ORIGIN", "http://api.test:4300");
  fetchMock = vi.fn(async () => new Response(JSON.stringify({ items: [] }), { status: 200, headers: { "Content-Type": "application/json" } }));
  vi.stubGlobal("fetch", fetchMock);
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

function call(method: "GET" | "POST", path: string, headers: Record<string, string> = {}) {
  const request = new NextRequest("http://127.0.0.1:3000/backend/" + path, {
    method, headers: { host: "127.0.0.1:3000", ...headers }, ...(method === "POST" ? { body: "{}" } : {}),
  });
  const context = { params: Promise.resolve({ path: path.split("?")[0].split("/") }) };
  return (method === "GET" ? GET : POST)(request, context);
}

const sentCorrelation = () => new Headers((fetchMock.mock.calls[0][1] as RequestInit).headers).get("X-Correlation-ID");

describe("gateway correlation id", () => {
  it("forwards a well-formed inbound X-Correlation-ID from a trusted proxy to the API and echoes it", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const response = await call("GET", "v1/trips", { "X-Correlation-ID": "edge-req.0042_abc", "x-forwarded-proto": "https" });
    expect(response.status).toBe(200);
    expect(fetchMock.mock.calls[0][0]).toBe("http://api.test:4300/v1/trips");
    expect(sentCorrelation()).toBe("edge-req.0042_abc");
    expect(response.headers.get("X-Correlation-ID")).toBe("edge-req.0042_abc");
  });

  it.each([
    ["too short", "abc"],
    ["leading punctuation", "-abcdefgh"],
    ["spaces", "abc defgh ijk"],
    ["log-forging characters", "abcdefgh\"}{\"level\":\"error"],
    ["over 64 characters", "a".repeat(65)],
  ])("replaces a malformed inbound id (%s) with a fresh UUID", async (_label, inbound) => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const response = await call("GET", "v1/trips", { "X-Correlation-ID": inbound, "x-forwarded-proto": "https" });
    const sent = sentCorrelation();
    expect(sent).toMatch(uuid);
    expect(sent).not.toBe(inbound);
    expect(response.headers.get("X-Correlation-ID")).toBe(sent);
  });

  it("mints a different id for each request without one", async () => {
    const first = await call("GET", "v1/trips");
    const second = await call("GET", "v1/trips");
    const a = first.headers.get("X-Correlation-ID");
    const b = second.headers.get("X-Correlation-ID");
    expect(a).toMatch(uuid);
    expect(b).toMatch(uuid);
    expect(a).not.toBe(b);
    expect(new Headers((fetchMock.mock.calls[1][1] as RequestInit).headers).get("X-Correlation-ID")).toBe(b);
  });

  it("still tags the gateway's own refusals, which never reach the API", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const refused = await call("GET", "v1/staff/cases", { "X-Correlation-ID": "trace-12345678" });
    expect(refused.status).toBe(404);
    expect(refused.headers.get("X-Correlation-ID")).toBe("trace-12345678");
    const crossSite = await call("POST", "v1/quotes", { "Content-Type": "application/json", Origin: "https://evil.example" });
    expect(crossSite.status).toBe(403);
    expect(crossSite.headers.get("X-Correlation-ID")).toMatch(uuid);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("tags the response when the API cannot be reached", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockRejectedValueOnce(new TypeError("fetch failed"));
    const response = await call("GET", "v1/trips", { "X-Correlation-ID": "trace-unreachable", "x-forwarded-proto": "https" });
    expect(response.status).toBe(503);
    expect(response.headers.get("X-Correlation-ID")).toBe("trace-unreachable");
  });
});

// PM decision 37 (V11-SEC.2), through the real route handler: behind a TLS-terminating proxy the session cookie the
// gateway sets (and clears) carries Secure, and a cross-origin state-changing request is refused with 403 before it
// reaches the API. Two proxy set-ups: forwarded headers (DJL_TRUST_PROXY=1 with X-Forwarded-Proto/Host) and a
// configured https public origin in production (the internal hop is plain http).
describe("gateway behind a TLS proxy (PM decision 37)", () => {
  const token = "a".repeat(64);
  const opened = () => new Response(JSON.stringify({ alias: "qa_traveler", role: "traveler", audience: "traveler", token }),
    { status: 201, headers: { "Content-Type": "application/json" } });
  const proxied = { host: "10.0.0.5:3000", "x-forwarded-proto": "https", "x-forwarded-host": "www.example.test" };

  function send(method: "GET" | "POST" | "DELETE", path: string, headers: Record<string, string>, body?: string) {
    const request = new NextRequest("http://10.0.0.5:3000/backend/" + path, {
      method, headers: { "content-type": "application/json", ...headers }, ...(body !== undefined ? { body } : {}),
    });
    const handler = { GET, POST, DELETE }[method];
    return handler(request, { params: Promise.resolve({ path: path.split("/") }) });
  }

  /** The Set-Cookie attributes for the named cookie, lower-cased, e.g. ["httponly", "secure", "path=/", ...]. */
  function cookieAttributes(response: Response, name: string) {
    const header = response.headers.get("set-cookie") ?? "";
    expect(header.startsWith(name + "=")).toBe(true);
    return header.split(";").slice(1).map((part) => part.trim().toLowerCase());
  }


  it.each([{ role:"finance" }, { alias:"" }, { role:"unassigned" }])("rejects inconsistent account data %o before storing a session", async (fields) => {
    vi.stubEnv("DJL_TRUST_PROXY","1");
    fetchMock.mockResolvedValueOnce(Response.json({ audience:"traveler", role:"traveler", token, alias:"fixture", ...fields }));
    const response = await send("POST","v1/session",{...proxied,origin:"https://www.example.test"}, JSON.stringify({ alias:"qa_traveler" }));
    expect(response.status).toBe(502);
    expect(response.headers.get("set-cookie")).toBeNull();
  });

  it("refuses a nonlocal Host even for reads through the local gateway", async () => {
    const response = await send("GET", "v1/session", { host: "unrelated.example.test" });
    expect(response.status).toBe(403);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("refuses a trusted proxy with no scheme instead of guessing a public origin", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const response = await send("GET", "v1/session", { host: "internal:3000" });
    expect(response.status).toBe(403);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("does not open a session from a non-JSON success response", async () => {
    const body = await opened().text();
    fetchMock.mockResolvedValueOnce(new Response(body, { status: 201, headers: { "Content-Type": "application/jsonp" } }));
    const response = await send("POST", "v1/session", {
      host: "localhost:3000", origin: "http://localhost:3000",
    }, JSON.stringify({ alias: "qa_traveler" }));
    expect(response.status).toBe(502);
    expect(response.headers.get("set-cookie")).toBeNull();
    expect(await response.text()).not.toContain(token);
  });

  it.each(["https://remote.invalid", "http://localhost:4391/path", "http://user@127.0.0.1:4391"])(
    "never sends an internal session to a misconfigured API origin %s", async (address) => {
      vi.stubEnv("DJL_REQUIRE_PROFILE", "mock");
      vi.stubEnv("API_ORIGIN", address);
      const response = await send("GET", "v1/session", { host: "localhost:3000", cookie: "djl_traveler_session=" + token });
      expect(response.status).toBe(503);
      expect(fetchMock).not.toHaveBeenCalled();
      expect(await response.text()).not.toContain(address);
    });

  it("clears the cookie on authorized sign-out even if the upstream returns an error page", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(new Response("internal details", { status: 502, headers: { "Content-Type": "text/html" } }));
    const response = await send("DELETE", "v1/session", {
      ...proxied, origin: "https://www.example.test", cookie: "djl_traveler_session=" + token,
    });
    expect(response.status).toBe(502);
    expect(response.headers.get("set-cookie")).toMatch(/^djl_traveler_session=;.*Max-Age=0/i);
    expect(await response.text()).not.toContain("internal details");
  });

  it("enforces the server's test profile even if the browser suggests another", async () => {
    vi.stubEnv("API_ORIGIN","http://127.0.0.1:4391");
    vi.stubEnv("DJL_REQUIRE_PROFILE","mock");
    vi.stubEnv("DJL_TRUST_PROXY","1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST","v1/session",{...proxied,origin:"https://www.example.test","X-DJL-Require-Profile":"sandbox"}, JSON.stringify({ alias:"qa_traveler" }));
    expect(response.status).toBe(201);
    expect(new Headers(fetchMock.mock.calls[0][1].headers).get("X-DJL-Require-Profile")).toBe("mock");
  });

  it("forwarded https: the session cookie set at sign-in carries Secure, HttpOnly, SameSite=Strict and Path=/", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session", { ...proxied, origin: "https://www.example.test", "sec-fetch-site": "same-origin" }, '{"alias":"qa_traveler"}');
    expect(response.status).toBe(201);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(response.headers.get("set-cookie")).toContain(`djl_traveler_session=${token}`);
    expect(cookieAttributes(response, "djl_traveler_session")).toEqual(expect.arrayContaining(["secure", "httponly", "samesite=strict", "path=/"]));
    // The token never reaches the page; only the session facts do.
    expect(await response.json()).toEqual({ alias: "qa_traveler", role: "traveler", audience: "traveler" });
  });

  it("forwarded http (no TLS at the proxy): the same sign-in sets the cookie without Secure", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session", { ...proxied, "x-forwarded-proto": "http", origin: "http://www.example.test" }, '{"alias":"qa_traveler"}');
    expect(response.status).toBe(201);
    expect(cookieAttributes(response, "djl_traveler_session")).not.toContain("secure");
  });

  it("configured https origin in production: the __Host- cookie carries Secure over the internal http hop", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "https://www.example.test");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session/password", { host: "10.0.0.5:3000", origin: "https://www.example.test" },
      '{"email":"qa-traveler@example.invalid","password":"synthetic-pass"}');
    expect(response.status).toBe(201);
    expect(response.headers.get("set-cookie")).toContain(`__Host-djl_traveler_session=${token}`);
    expect(cookieAttributes(response, "__Host-djl_traveler_session")).toEqual(expect.arrayContaining(["secure", "httponly", "path=/"]));
  });

  it("forwarded https: sign-out clears the cookie with Secure as well", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(new Response(null, { status: 204 }));
    const request = new NextRequest("http://10.0.0.5:3000/backend/v1/session", {
      method: "DELETE", headers: { ...proxied, origin: "https://www.example.test", cookie: `djl_traveler_session=${token}` },
    });
    const response = await DELETE(request, { params: Promise.resolve({ path: ["v1", "session"] }) });
    expect(response.status).toBe(204);
    const attributes = cookieAttributes(response, "djl_traveler_session");
    expect(attributes).toEqual(expect.arrayContaining(["secure", "max-age=0"]));
  });

  it.each([
    ["another site's Origin", { origin: "https://evil.example.test" }],
    ["the right Origin sent cross-site", { origin: "https://www.example.test", "sec-fetch-site": "cross-site" }],
    ["the http origin when the proxy says https", { origin: "http://www.example.test" }],
    ["no Origin at all", {}],
    ["Origin \"null\"", { origin: "null" }],
  ])("forwarded https: refuses a mutating request with %s (403, never reaches the API, sets no cookie)", async (_label, extra) => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    for (const path of ["v1/session", "v1/quotes", "v1/trips/trip-1/cancel"]) {
      const response = await send("POST", path, { ...proxied, ...extra }, "{}");
      expect(response.status, path).toBe(403);
      expect(await response.json()).toEqual({ error: { code: "FORBIDDEN", message: "This request could not be accepted." } });
      expect(response.headers.get("set-cookie")).toBeNull();
    }
    const signOut = await send("DELETE", "v1/session", { ...proxied, ...extra });
    expect(signOut.status).toBe(403);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("configured https origin in production: refuses a cross-origin mutating request with 403, allows the configured one", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "https://www.example.test");
    const refused = await send("POST", "v1/quotes", { host: "10.0.0.5:3000", origin: "https://evil.example.test" }, "{}");
    expect(refused.status).toBe(403);
    // A forwarded host cannot widen the allowlist when an origin is configured, even with proxy trust switched on.
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const spoofed = await send("POST", "v1/quotes", { host: "10.0.0.5:3000", "x-forwarded-host": "evil.example.test", "x-forwarded-proto": "https", origin: "https://evil.example.test" }, "{}");
    expect(spoofed.status).toBe(403);
    expect(spoofed.headers.get("set-cookie")).toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
    const allowed = await send("POST", "v1/quotes", { host: "10.0.0.5:3000", origin: "https://www.example.test" }, "{}");
    expect(allowed.status).toBe(200);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });
});

describe("Travel guest privacy", () => {
  it("exposes expiry only and renews an HTTP-only cookie on guest activity", async () => {
    const token = "b".repeat(64);
    const expiresAt = "2027-02-14T00:00:00Z";
    fetchMock.mockResolvedValueOnce(Response.json({token,expiresAt},{status:201}));
    const start = await call("POST","v1/guest-sessions",{
      origin:"http://127.0.0.1:3000","content-type":"application/json",
    });
    expect(await start.json()).toEqual({expiresAt});
    expect(start.headers.get("set-cookie")).toMatch(/HttpOnly/i);
    const cookie = start.headers.get("set-cookie")!.split(";")[0];
    const activity = await call("GET","v1/favorites",{cookie});
    expect(activity.headers.get("set-cookie")).toContain("Max-Age=7776000");
    const headers = (i:number)=>new Headers((fetchMock.mock.calls[i][1] as RequestInit).headers);
    expect(headers(1).get("X-DJL-Guest")).toBe(token);
    await call("GET","v1/flights",{cookie});
    expect(headers(2).has("X-DJL-Guest")).toBe(false);
  });
});
