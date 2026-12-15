// @vitest-environment node
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

const jar = vi.hoisted(() => new Map<string, string>());
vi.mock("next/headers", () => ({
  cookies: async () => ({ get: (name: string) => (jar.has(name) ? { name, value: jar.get(name)! } : undefined) }),
}));

import { getSession, sessionCookie, sessionToken } from "./server-http";

const token = "a".repeat(64);
const staffSession = { alias: "support.lead", role: "support", audience: "staff" };
const jarOf = (entries: Record<string, string>) => ({ get: (name: string) => (name in entries ? { value: entries[name] } : undefined) });

describe("server test environment", () => {
  // vitest.setup.ts only patches browser APIs when a window exists, so server code runs as it
  // would in the Next.js server: no window, no document, real fetch and Headers.
  it("runs without a DOM", () => {
    expect(typeof window).toBe("undefined");
    expect(typeof document).toBe("undefined");
    expect(typeof Headers).toBe("function");
  });
});

describe("sessionToken", () => {
  it("reads the plain cookie name locally", () => {
    expect(sessionToken(jarOf({ [sessionCookie]: token }), {})).toBe(token);
    expect(sessionToken(jarOf({ ["__Host-" + sessionCookie]: token }), {})).toBeUndefined();
  });

  it("reads the __Host- cookie the production gateway sets, and ignores the plain name", () => {
    const production = { DJL_ENVIRONMENT: "production" };
    expect(sessionToken(jarOf({ ["__Host-" + sessionCookie]: token }), production)).toBe(token);
    expect(sessionToken(jarOf({ [sessionCookie]: token }), production)).toBeUndefined();
  });
});

describe("getSession (server rendering)", () => {
  const fetchMock = vi.fn();
  beforeEach(() => {
    jar.clear();
    fetchMock.mockReset();
    fetchMock.mockImplementation(async () => Response.json(staffSession));
    vi.stubGlobal("fetch", fetchMock);
  });
  afterEach(() => { vi.unstubAllGlobals(); vi.unstubAllEnvs(); });

  const authorization = () => new Headers(fetchMock.mock.calls[0][1].headers).get("Authorization");

  it("sends the production __Host- cookie as the bearer token", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    jar.set("__Host-" + sessionCookie, token);
    await expect(getSession()).resolves.toEqual(staffSession);
    expect(fetchMock.mock.calls[0][0]).toMatch(/\/v1\/session$/);
    expect(authorization()).toBe("Bearer " + token);
  });

  it("does not accept the unprefixed cookie in production", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "production");
    jar.set(sessionCookie, token);
    fetchMock.mockImplementation(async () => Response.json({ error: { code: "UNAUTHENTICATED", message: "Sign in." } }, { status: 401 }));
    await expect(getSession()).resolves.toBeNull();
    expect(authorization()).toBeNull();
  });

  it("keeps the plain cookie name in local mode", async () => {
    vi.stubEnv("DJL_ENVIRONMENT", "local");
    jar.set(sessionCookie, token);
    await getSession();
    expect(authorization()).toBe("Bearer " + token);
  });

  it("returns null for a session from another audience", async () => {
    jar.set(sessionCookie, token);
    fetchMock.mockImplementation(async () => Response.json({ ...staffSession, audience: "traveler" }));
    await expect(getSession()).resolves.toBeNull();
  });
});


describe("session identity validation", () => {
  it.each([{ role:"traveler" }, { alias:"" }, { alias:"  " }, { role:"unassigned" }])(
    "does not render a malformed current session %o", async (fields) => {
      jar.set(sessionCookie, token);
      const invalid = { audience:"staff", alias:"fixture", role:"support", ...fields };
      vi.stubGlobal("fetch",vi.fn(async () => Response.json(invalid)));
      try { await expect(getSession()).resolves.toBeNull(); }
      finally { jar.clear(); vi.unstubAllGlobals(); }
    }
  );
});
