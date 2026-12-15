import { describe, expect, it } from "vitest";
import { checkoutTitle } from "./checkout-title";

describe("checkout document title", () => {
  it("names the kind of each live route", () => {
    expect(checkoutTitle("cars")).toBe("Checkout · Car rental");
    expect(checkoutTitle("hotels")).toBe("Checkout · Hotel");
    expect(checkoutTitle("flights")).toBe("Checkout · Flight");
  });

  it("falls back to plain Checkout for anything else", () => {
    for (const route of [undefined, "", "cruises", "car", "__proto__", "constructor", 1]) expect(checkoutTitle(route)).toBe("Checkout");
  });
});
