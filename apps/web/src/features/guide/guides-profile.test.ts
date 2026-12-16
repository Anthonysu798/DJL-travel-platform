import { afterEach, expect, it, vi } from "vitest";

afterEach(() => { vi.unstubAllEnvs(); vi.resetModules(); });

it("publishes only flight and general guides on a flights-only build, with no hotel or car sections", async () => {
  vi.stubEnv("NEXT_PUBLIC_DJL_DUFFEL", "flights");
  const { guides, guideBySlug } = await import("./guides");
  const { publicRoutes } = await import("@/lib/site");
  expect(guides().map((guide) => guide.slug)).toEqual([
    "book-a-flight", "total-price", "cancellation-and-refunds", "refundable-or-nonrefundable", "booking-status",
  ]);
  expect(guideBySlug("book-a-hotel")).toBeUndefined();
  const total = guideBySlug("total-price")!.sections.map((section) => section.question);
  expect(total).not.toContain("What does a hotel stay total include?");
  expect(total).not.toContain("What does a rental car total include?");
  expect(publicRoutes()).not.toContain("/guides/rent-a-car");
  expect(publicRoutes()).not.toContain("/hotels");
}, 30_000); // a cold dynamic import of the product registry and icons can take several seconds
