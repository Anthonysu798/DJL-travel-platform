import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

import { generateMetadata } from "./page";

const titleFor = async (query: Record<string, string>) => (await generateMetadata({ searchParams: Promise.resolve(query) })).title;

describe("checkout metadata", () => {
  it("gives each kind its own title (the layout adds ' | DJL Travel') and keeps checkout out of indexes", async () => {
    expect(await titleFor({ kind: "cars", offer: "car-refundable" })).toBe("Checkout · Car rental");
    expect(await titleFor({ kind: "hotels", offer: "hotel-refundable" })).toBe("Checkout · Hotel");
    expect(await titleFor({ kind: "flights", offer: "flight-overnight" })).toBe("Checkout · Flight");
    expect((await generateMetadata({ searchParams: Promise.resolve({ kind: "cars" }) })).robots).toEqual({ index: false, follow: false });
  });

  it("never puts the offer or an unknown kind in the title", async () => {
    expect(await titleFor({ kind: "cruises", offer: "secret-offer" })).toBe("Checkout");
    expect(await titleFor({})).toBe("Checkout");
    expect(String(await titleFor({ kind: "cars", offer: "car-refundable" }))).not.toContain("car-refundable");
  });
});
