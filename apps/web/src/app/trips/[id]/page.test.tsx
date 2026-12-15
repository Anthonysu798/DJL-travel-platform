import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

import { metadata } from "./page";

describe("trip detail metadata", () => {
  it("uses a fixed title with no trip name or id, and keeps the page out of search indexes", () => {
    expect(metadata.title).toBe("Trip details");
    expect(metadata.robots).toEqual({ index: false, follow: false });
  });
});
