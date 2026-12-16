import { describe, expect, it, vi } from "vitest";

vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));
import { collectionMetadata } from "./collection-metadata";

describe("collection page metadata", () => {
  it("indexes the bare collection with a canonical and hreflang", async () => {
    const metadata = await collectionMetadata("hotels", {});
    expect(metadata.title).toBe("Hotels: compare stay totals with taxes included");
    expect(metadata.alternates?.canonical).toBe("http://localhost:3000/hotels");
    expect(metadata.robots).toBeUndefined();
  });

  it("keeps the language version indexable", async () => {
    const metadata = await collectionMetadata("flights", { lang: "fr" });
    expect(metadata.robots).toBeUndefined();
  });

  it("crawls but never indexes a dated search", async () => {
    const metadata = await collectionMetadata("hotels", { destination: "Toronto", startDate: "2027-01-10" });
    expect(metadata.title).toBe("Stays in Toronto");
    expect(metadata.robots).toEqual({ index: false, follow: true });
    expect(metadata.alternates).toBeUndefined();
  });
});
