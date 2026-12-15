import { describe, expect, it, vi } from "vitest";

vi.mock("@/lib/http", () => ({ client: {}, message: () => "", ApiError: class extends Error {} }));

import { checkoutLimits } from "./checkout-form";

describe("checkout limits", () => {
  it("mirror the booking API's traveler limits", () => {
    // services/api/src/modules/bookings/service.mjs: name <= 90 characters, contact email <= 254.
    expect(checkoutLimits).toEqual({ passengerNameMax: 90, contactEmailMax: 254 });
  });
});
