import { afterEach, describe, expect, it, vi } from "vitest";
import { checkHealth, readinessBudgetMs } from "./healthz";

vi.mock("next/headers", () => ({ cookies: async () => ({ get: () => undefined }) }));

afterEach(() => {
  vi.unstubAllEnvs();
  vi.unstubAllGlobals();
});

const ok = () => new Response(JSON.stringify({ status: "ready" }), { status: 200, headers: { "Content-Type": "application/json" } });

describe("checkHealth", () => {
  it("is ok when the API readiness endpoint answers 2xx, and asks /readyz with a 1.5 s budget", async () => {
    const fetcher = vi.fn(async () => ok());
    await expect(checkHealth("http://api.test:4300", fetcher as typeof fetch)).resolves.toEqual({ status: 200, body: { status: "ok" } });
    const [url, init] = fetcher.mock.calls[0] as unknown as [string, RequestInit];
    expect(url).toBe("http://api.test:4300/readyz");
    expect(init).toMatchObject({ method: "GET", cache: "no-store", redirect: "error" });
    expect(init.signal).toBeInstanceOf(AbortSignal);
    expect(readinessBudgetMs).toBe(1_500);
  });

  it.each([503, 500, 404])("is unavailable when readiness answers %i, without passing on the upstream body", async (status) => {
    const fetcher = vi.fn(async () => new Response(JSON.stringify({ status: "not ready", database: "down" }), { status }));
    await expect(checkHealth("http://api.test", fetcher as typeof fetch)).resolves.toEqual({ status: 503, body: { status: "unavailable" } });
  });

  it("is unavailable when the API cannot be reached", async () => {
    const fetcher = vi.fn(async () => { throw new TypeError("fetch failed"); });
    await expect(checkHealth("http://api.test", fetcher as typeof fetch)).resolves.toEqual({ status: 503, body: { status: "unavailable" } });
  });

  it("gives up when readiness does not answer within the budget", async () => {
    const fetcher = vi.fn((_url: string, init: RequestInit) => new Promise<Response>((_resolve, reject) => {
      init.signal!.addEventListener("abort", () => reject(init.signal!.reason));
    }));
    const started = Date.now();
    await expect(checkHealth("http://api.test", fetcher as unknown as typeof fetch, 40)).resolves.toEqual({ status: 503, body: { status: "unavailable" } });
    expect(Date.now() - started).toBeLessThan(1_000);
  });
});

describe("GET /healthz", () => {
  it("answers 200 {status:'ok'} with no-store when the API is ready", async () => {
    vi.stubEnv("API_ORIGIN", "http://api.test:4300/ignored");
    const fetcher = vi.fn(async () => ok());
    vi.stubGlobal("fetch", fetcher);
    const { GET, dynamic } = await import("@/app/healthz/route");
    const response = await GET();
    expect(dynamic).toBe("force-dynamic");
    expect(response.status).toBe(200);
    await expect(response.json()).resolves.toEqual({ status: "ok" });
    expect(response.headers.get("Cache-Control")).toBe("no-store, max-age=0");
    expect(response.headers.get("X-Robots-Tag")).toBe("noindex");
    expect((fetcher.mock.calls[0] as unknown[])[0]).toBe("http://api.test:4300/readyz");
  });

  it("answers 503 {status:'unavailable'} when the API is down", async () => {
    vi.stubGlobal("fetch", vi.fn(async () => { throw new TypeError("fetch failed"); }));
    const { GET } = await import("@/app/healthz/route");
    const response = await GET();
    expect(response.status).toBe(503);
    await expect(response.json()).resolves.toEqual({ status: "unavailable" });
  });
});
