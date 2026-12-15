import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const jar = new Map<string, string>();
vi.mock("next/headers", () => ({
  cookies: async () => ({ get: (name: string) => (jar.has(name) ? { name, value: jar.get(name)! } : undefined) }),
}));

import { getSession, sessionCookie, sessionToken } from "./server-http";

const token = "a".repeat(64);
let fetchMock: ReturnType<typeof vi.fn>;

function sessionResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });
}

beforeEach(() => {
  jar.clear();
  fetchMock = vi.fn(async () => sessionResponse({ alias: "traveler_A", audience: "traveler", role: "traveler" }));
  vi.stubGlobal("fetch", fetchMock);
});
afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

const authorization = () => new Headers((fetchMock.mock.calls[0][1] as RequestInit).headers).get("Authorization");

describe("server-side API client session cookie", () => {
  it("reads the plain cookie name locally", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "development");
    jar.set(sessionCookie, token);
    jar.set("__Host-" + sessionCookie, "b".repeat(64));
    await expect(getSession()).resolves.toMatchObject({ alias: "traveler_A" });
    expect(authorization()).toBe("Bearer " + token);
  });

  it("reads the __Host- cookie the gateway sets in production and ignores the unprefixed one", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    jar.set("__Host-" + sessionCookie, token);
    jar.set(sessionCookie, "b".repeat(64));
    await getSession();
    expect(authorization()).toBe("Bearer " + token);
  });

  it("sends no Authorization header in production when only the unprefixed cookie exists", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    jar.set(sessionCookie, token);
    fetchMock.mockResolvedValueOnce(sessionResponse({ error: { code: "SESSION_UNAVAILABLE", message: "Sign in." } }, 401));
    await expect(getSession()).resolves.toBeNull();
    expect(authorization()).toBeNull();
  });

  it("treats a session for another audience as signed out", async () => {
    jar.set(sessionCookie, token);
    fetchMock.mockResolvedValueOnce(sessionResponse({ alias: "agent_A", audience: "staff", role: "agent" }));
    await expect(getSession()).resolves.toBeNull();
  });

  it("surfaces an API outage instead of reporting signed out", async () => {
    jar.set(sessionCookie, token);
    fetchMock.mockResolvedValueOnce(sessionResponse({ error: { code: "UNAVAILABLE", message: "Down." } }, 503));
    await expect(getSession()).rejects.toMatchObject({ status: 503 });
  });
});

describe("sessionToken", () => {
  const cookieJar = (entries: Record<string, string>) => ({ get: (name: string) => (name in entries ? { value: entries[name] } : undefined) });

  it("reads the __Host- cookie in production and never the unprefixed one", () => {
    expect(sessionToken(cookieJar({ ["__Host-" + sessionCookie]: token }), { DJL_ENVIRONMENT: "production" })).toBe(token);
    expect(sessionToken(cookieJar({ [sessionCookie]: token }), { DJL_ENVIRONMENT: "production" })).toBeUndefined();
  });

  it("reads the plain cookie outside production and ignores a __Host- one", () => {
    expect(sessionToken(cookieJar({ [sessionCookie]: token }), { DJL_ENVIRONMENT: "development" })).toBe(token);
    expect(sessionToken(cookieJar({ ["__Host-" + sessionCookie]: token }), {})).toBeUndefined();
  });
});


describe("session identity validation", () => {
  it.each([{ role:"finance" }, { alias:"" }, { alias:"  " }, { role:"unassigned" }])(
    "does not render a malformed current session %o", async (fields) => {
      jar.set(sessionCookie, token);
      const invalid = { audience:"traveler", alias:"fixture", role:"traveler", ...fields };
      vi.stubGlobal("fetch",vi.fn(async () => Response.json(invalid)));
      try { await expect(getSession()).resolves.toBeNull(); }
      finally { jar.clear(); vi.unstubAllGlobals(); }
    }
  );
});
