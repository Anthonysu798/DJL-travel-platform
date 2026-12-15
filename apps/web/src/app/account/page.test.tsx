import { beforeEach, describe, expect, it, vi } from "vitest";

const getSession = vi.fn();
vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: () => getSession() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

import { generateMetadata } from "./page";

const meta = (query: Record<string, string>) => generateMetadata({ searchParams: Promise.resolve(query) });

beforeEach(() => { getSession.mockReset(); });

describe("account metadata", () => {
  it("titles sign-in and create-account differently for signed-out visitors", async () => {
    getSession.mockResolvedValue(null);
    const signIn = await meta({});
    const create = await meta({ mode: "create" });
    expect(signIn.title).toBe("Sign in");
    expect(create.title).toBe("Create an account");
    expect(signIn.title).not.toBe(create.title);
  });

  it("titles the signed-in dashboard on its own, whatever the mode", async () => {
    getSession.mockResolvedValue({ alias: "traveler_A", audience: "traveler", role: "traveler" });
    expect((await meta({})).title).toBe("Account");
    expect((await meta({ mode: "create" })).title).toBe("Account");
  });

  it("keeps every state out of search indexes", async () => {
    getSession.mockResolvedValue(null);
    expect((await meta({ mode: "create" })).robots).toEqual({ index: false, follow: false });
  });

  it("falls back to the signed-out title when the session lookup fails", async () => {
    getSession.mockRejectedValue(new Error("unreachable"));
    expect((await meta({ mode: "create" })).title).toBe("Create an account");
  });
});
