import { describe, expect, it } from "vitest";
import { placePhoto } from "./places";

describe("placePhoto", () => {
  it("prefers the city, then the stay type", () => {
    expect(placePhoto({ destination: "banff", kind: "hotels" })).toBe("/images/destinations/banff.webp");
    expect(placePhoto({ destination: "Québec City, QC", kind: "hotels" })).toBe("/images/destinations/quebec-city.webp");
    expect(placePhoto({ category: "ski", kind: "hotels" })).toBe("/images/destinations/whistler.webp");
  });

  it("falls back to the product's own photo, and to a neutral photo for unknown routes", () => {
    expect(placePhoto({ kind: "hotels" })).toBe("/images/home/hero-cove.webp");
    expect(placePhoto({ destination: "BZE", kind: "flights" })).toBe("/images/home/wing-clouds.webp");
    expect(placePhoto({ kind: "cars" })).toBe("/images/destinations/banff.webp");
    expect(placePhoto({ kind: "submarines" })).toBe("/images/home/hero-cove.webp");
  });
});
