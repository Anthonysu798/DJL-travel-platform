// @vitest-environment node
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { NextRequest } from "next/server";
import { DELETE, GET, POST } from "./route";

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const fetchMock = vi.fn();

function call(handler: typeof GET, path: string, init: { method?: string; headers?: Record<string, string>; body?: string } = {}) {
  const request = new NextRequest("http://127.0.0.1:3001/backend/" + path, {
    method: init.method ?? "GET", body: init.body,
    headers: { host: "127.0.0.1:3001", ...init.headers },
  });
  return handler(request, { params: Promise.resolve({ path: path.split("/") }) });
}
const sentId = () => new Headers(fetchMock.mock.calls[0][1].headers).get("X-Correlation-ID");

describe("staff gateway correlation id", () => {
  beforeEach(() => {
    fetchMock.mockReset();
    fetchMock.mockImplementation(async () => Response.json({ items: [] }));
    vi.stubGlobal("fetch", fetchMock);
    vi.stubEnv("DJL_ENVIRONMENT", "local");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "");
    vi.stubEnv("DJL_TRUST_PROXY", "");
  });
  afterEach(() => { vi.unstubAllGlobals(); vi.unstubAllEnvs(); });

  it("mints an id, forwards it to the API and echoes it", async () => {
    const response = await call(GET, "v1/staff/cases");
    expect(response.status).toBe(200);
    const id = sentId();
    expect(id).toMatch(uuid);
    expect(response.headers.get("X-Correlation-ID")).toBe(id);
  });

  it("does not trust an id sent straight from a browser", async () => {
    await call(GET, "v1/staff/cases", { headers: { "X-Correlation-ID": "browser-chosen-id" } });
    expect(sentId()).not.toBe("browser-chosen-id");
    expect(sentId()).toMatch(uuid);
  });

  it("forwards a valid id from a trusted proxy and replaces a malformed one", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const response = await call(GET, "v1/staff/cases", { headers: { "X-Correlation-ID": "edge.req_12345678", "x-forwarded-proto": "http" } });
    expect(sentId()).toBe("edge.req_12345678");
    expect(response.headers.get("X-Correlation-ID")).toBe("edge.req_12345678");

    fetchMock.mockClear();
    await call(GET, "v1/staff/cases", { headers: { "X-Correlation-ID": "bad id\twith tab", "x-forwarded-proto": "http" } });
    expect(sentId()).toMatch(uuid);
  });

  it("echoes the API's own well-formed id, but never a malformed one", async () => {
    fetchMock.mockImplementationOnce(async () => Response.json({ items: [] }, { headers: { "X-Correlation-ID": "api-logged-0001" } }));
    expect((await call(GET, "v1/staff/cases")).headers.get("X-Correlation-ID")).toBe("api-logged-0001");

    fetchMock.mockImplementationOnce(async () => Response.json({ items: [] }, { headers: { "X-Correlation-ID": "<script>" } }));
    const response = await call(GET, "v1/staff/cases");
    expect(response.headers.get("X-Correlation-ID")).toMatch(uuid);
    expect(response.headers.get("X-Correlation-ID")).toBe(new Headers(fetchMock.mock.calls[1][1].headers).get("X-Correlation-ID"));
  });

  it("labels the gateway's own refusals without calling the API", async () => {
    const unknown = await call(GET, "v1/hotels");
    expect(unknown.status).toBe(404);
    expect(unknown.headers.get("X-Correlation-ID")).toMatch(uuid);

    const crossSite = await call(POST, "v1/staff/cases/abc", {
      method: "POST", body: "{}", headers: { "content-type": "application/json", origin: "http://evil.test" },
    });
    expect(crossSite.status).toBe(403);
    expect(crossSite.headers.get("X-Correlation-ID")).toMatch(uuid);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("labels an unreachable API response", async () => {
    fetchMock.mockImplementationOnce(async () => { throw new TypeError("fetch failed"); });
    const response = await call(GET, "v1/staff/cases");
    expect(response.status).toBe(503);
    expect(response.headers.get("X-Correlation-ID")).toBe(sentId());
  });
});

// PM decision 37 (V11-SEC.2), through the real staff route handler: behind a TLS-terminating proxy the staff session
// cookie the gateway sets (and clears) carries Secure, and a cross-origin state-changing request is refused with 403
// before it reaches the API. Two proxy set-ups: forwarded headers (DJL_TRUST_PROXY=1 with X-Forwarded-Proto/Host)
// and the dedicated https staff origin configured in production (the internal hop is plain http).
describe("staff gateway behind a TLS proxy (PM decision 37)", () => {
  const token = "b".repeat(64);
  const proof = { challengeId: "challenge-1", credentialId: "credential-1", signature: "c2lnbmF0dXJl" };
  const opened = () => Response.json({ alias: "support", role: "support", audience: "staff", token }, { status: 201 });
  const proxied = { host: "10.0.0.5:3001", "x-forwarded-proto": "https", "x-forwarded-host": "staff.example.test" };
  const caseId = "0b6f1d0e-1c2d-4e5f-8a9b-0c1d2e3f4a5b";

  beforeEach(() => {
    fetchMock.mockReset();
    fetchMock.mockImplementation(async () => Response.json({ items: [] }));
    vi.stubGlobal("fetch", fetchMock);
    vi.stubEnv("DJL_ENVIRONMENT", "local");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "");
    vi.stubEnv("DJL_TRUST_PROXY", "");
  });
  afterEach(() => { vi.unstubAllGlobals(); vi.unstubAllEnvs(); });

  function send(method: "GET" | "POST" | "DELETE", path: string, headers: Record<string, string>, body?: string) {
    const request = new NextRequest("http://10.0.0.5:3001/backend/" + path, {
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


  it.each([{ role:"traveler" }, { alias:"" }, { role:"unassigned" }])("rejects inconsistent account data %o before storing a session", async (fields) => {
    vi.stubEnv("DJL_TRUST_PROXY","1");
    fetchMock.mockResolvedValueOnce(Response.json({ audience:"staff", role:"support", token, alias:"fixture", ...fields }));
    const response = await send("POST","v1/session",{...proxied,origin:"https://staff.example.test"}, JSON.stringify({ alias:"support", proof }));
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
    }, JSON.stringify({ alias: "support", proof }));
    expect(response.status).toBe(502);
    expect(response.headers.get("set-cookie")).toBeNull();
    expect(await response.text()).not.toContain(token);
  });

  it.each(["https://remote.invalid", "http://localhost:4391/path", "http://user@127.0.0.1:4391"])(
    "never sends an internal session to a misconfigured API origin %s", async (address) => {
      vi.stubEnv("DJL_REQUIRE_PROFILE", "mock");
      vi.stubEnv("API_ORIGIN", address);
      const response = await send("GET", "v1/session", { host: "localhost:3000", cookie: "djl_staff_session=" + token });
      expect(response.status).toBe(503);
      expect(fetchMock).not.toHaveBeenCalled();
      expect(await response.text()).not.toContain(address);
    });

  it("clears the cookie on authorized sign-out even if the upstream returns an error page", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(new Response("internal details", { status: 502, headers: { "Content-Type": "text/html" } }));
    const response = await send("DELETE", "v1/session", {
      ...proxied, origin: "https://staff.example.test", cookie: "djl_staff_session=" + token,
    });
    expect(response.status).toBe(502);
    expect(response.headers.get("set-cookie")).toMatch(/^djl_staff_session=;.*Max-Age=0/i);
    expect(await response.text()).not.toContain("internal details");
  });

  it("enforces the server's test profile even if the browser suggests another", async () => {
    vi.stubEnv("API_ORIGIN","http://127.0.0.1:4391");
    vi.stubEnv("DJL_REQUIRE_PROFILE","mock");
    vi.stubEnv("DJL_TRUST_PROXY","1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST","v1/session",{...proxied,origin:"https://staff.example.test","X-DJL-Require-Profile":"sandbox"}, JSON.stringify({ alias:"support", proof }));
    expect(response.status).toBe(201);
    expect(new Headers(fetchMock.mock.calls[0][1].headers).get("X-DJL-Require-Profile")).toBe("mock");
  });

  it("forwarded https: the staff session cookie set at passkey sign-in carries Secure, HttpOnly, SameSite=Strict and Path=/", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session", { ...proxied, origin: "https://staff.example.test", "sec-fetch-site": "same-origin" },
      JSON.stringify({ alias: "support", proof }));
    expect(response.status).toBe(201);
    expect(fetchMock).toHaveBeenCalledTimes(1);
    expect(response.headers.get("set-cookie")).toContain(`djl_staff_session=${token}`);
    expect(cookieAttributes(response, "djl_staff_session")).toEqual(expect.arrayContaining(["secure", "httponly", "samesite=strict", "path=/"]));
    expect(await response.json()).toEqual({ alias: "support", role: "support", audience: "staff" });
  });

  it("forwarded http (no TLS at the proxy): the same sign-in sets the cookie without Secure", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session", { ...proxied, "x-forwarded-proto": "http", origin: "http://staff.example.test" },
      JSON.stringify({ alias: "support", proof }));
    expect(response.status).toBe(201);
    expect(cookieAttributes(response, "djl_staff_session")).not.toContain("secure");
  });

  it("dedicated https staff origin in production: the __Host- cookie carries Secure over the internal http hop", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "https://staff.example.test");
    fetchMock.mockResolvedValueOnce(opened());
    const response = await send("POST", "v1/session", { host: "10.0.0.5:3001", origin: "https://staff.example.test" }, JSON.stringify({ alias: "support", proof }));
    expect(response.status).toBe(201);
    expect(response.headers.get("set-cookie")).toContain(`__Host-djl_staff_session=${token}`);
    expect(cookieAttributes(response, "__Host-djl_staff_session")).toEqual(expect.arrayContaining(["secure", "httponly", "path=/"]));
  });

  it("forwarded https: sign-out clears the staff cookie with Secure as well", async () => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    fetchMock.mockResolvedValueOnce(new Response(null, { status: 204 }));
    const response = await send("DELETE", "v1/session", { ...proxied, origin: "https://staff.example.test", cookie: `djl_staff_session=${token}` });
    expect(response.status).toBe(204);
    expect(cookieAttributes(response, "djl_staff_session")).toEqual(expect.arrayContaining(["secure", "max-age=0"]));
  });

  it.each([
    ["the traveler site's Origin", { origin: "https://www.example.test" }],
    ["the right Origin sent cross-site", { origin: "https://staff.example.test", "sec-fetch-site": "cross-site" }],
    ["the http origin when the proxy says https", { origin: "http://staff.example.test" }],
    ["no Origin at all", {}],
    ["Origin \"null\"", { origin: "null" }],
  ])("forwarded https: refuses a mutating request with %s (403, never reaches the API, sets no cookie)", async (_label, extra) => {
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    for (const path of ["v1/session", "v1/session/step-up", `v1/staff/cases/${caseId}`, `v1/staff/refunds/${caseId}`]) {
      const response = await send("POST", path, { ...proxied, ...extra }, "{}");
      expect(response.status, path).toBe(403);
      expect(await response.json()).toEqual({ error: { code: "FORBIDDEN", message: "This request could not be accepted." } });
      expect(response.headers.get("set-cookie")).toBeNull();
    }
    const signOut = await send("DELETE", "v1/session", { ...proxied, ...extra });
    expect(signOut.status).toBe(403);
    expect(fetchMock).not.toHaveBeenCalled();
  });

  it("dedicated https staff origin in production: refuses a cross-origin mutating request with 403, allows the staff origin", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    vi.stubEnv("DJL_PUBLIC_ORIGIN", "https://staff.example.test");
    const refused = await send("POST", `v1/staff/cases/${caseId}`, { host: "10.0.0.5:3001", origin: "https://www.example.test" }, "{}");
    expect(refused.status).toBe(403);
    // A forwarded host cannot widen the allowlist when the staff origin is configured, even with proxy trust switched on.
    vi.stubEnv("DJL_TRUST_PROXY", "1");
    const spoofed = await send("POST", `v1/staff/cases/${caseId}`, { host: "10.0.0.5:3001", "x-forwarded-host": "evil.example.test", "x-forwarded-proto": "https", origin: "https://evil.example.test" }, "{}");
    expect(spoofed.status).toBe(403);
    expect(spoofed.headers.get("set-cookie")).toBeNull();
    expect(fetchMock).not.toHaveBeenCalled();
    const allowed = await send("POST", `v1/staff/cases/${caseId}`, { host: "10.0.0.5:3001", origin: "https://staff.example.test" }, "{}");
    expect(allowed.status).toBe(200);
    expect(fetchMock).toHaveBeenCalledTimes(1);
  });
});
