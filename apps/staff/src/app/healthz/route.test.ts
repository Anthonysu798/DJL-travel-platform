// @vitest-environment node
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { GET } from "./route";

const fetchMock = vi.fn();

describe("GET /healthz", () => {
  beforeEach(() => {
    fetchMock.mockReset();
    vi.stubGlobal("fetch", fetchMock);
    vi.stubEnv("API_ORIGIN", "http://127.0.0.1:4300");
  });
  afterEach(() => { vi.unstubAllGlobals(); vi.unstubAllEnvs(); vi.useRealTimers(); });

  it("answers 200 ok when the API readiness endpoint is ready", async () => {
    fetchMock.mockResolvedValue(Response.json({ status: "ready", checks: { db: "ok" } }));
    const response = await GET();
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({ status: "ok" });
    expect(response.headers.get("Cache-Control")).toContain("no-store");
    const [url, init] = fetchMock.mock.calls[0];
    expect(url).toBe("http://127.0.0.1:4300/readyz");
    expect(init).toMatchObject({ method: "GET", cache: "no-store", redirect: "error" });
    expect(init.signal).toBeInstanceOf(AbortSignal);
  });

  it("bounds the readiness call at 1.5 seconds", async () => {
    const timeout = vi.spyOn(AbortSignal, "timeout");
    fetchMock.mockResolvedValue(Response.json({}));
    await GET();
    expect(timeout).toHaveBeenCalledWith(1_500);
  });

  it.each([503, 500, 404])("answers 503 when readiness returns %i, without passing its body on", async (status) => {
    fetchMock.mockResolvedValue(Response.json({ status: "not_ready", detail: "database host db.internal:5432" }, { status }));
    const response = await GET();
    expect(response.status).toBe(503);
    const text = await response.text();
    expect(JSON.parse(text)).toEqual({ status: "unavailable" });
    expect(text).not.toContain("db.internal");
  });

  it("answers 503 when the API cannot be reached", async () => {
    fetchMock.mockRejectedValue(new TypeError("fetch failed"));
    expect((await GET()).status).toBe(503);
  });

  it("answers 503 when readiness times out", async () => {
    fetchMock.mockImplementation((_url: string, init: RequestInit) => new Promise((_resolve, reject) => {
      init.signal?.addEventListener("abort", () => reject(init.signal?.reason));
    }));
    const started = Date.now();
    const response = await GET();
    expect(response.status).toBe(503);
    expect(Date.now() - started).toBeGreaterThanOrEqual(1_400);
    expect(Date.now() - started).toBeLessThan(3_000);
  });
});
