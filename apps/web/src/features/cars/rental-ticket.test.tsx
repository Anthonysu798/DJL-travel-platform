import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { costParts, RentalTicket } from "./rental-ticket";
import type { RentalReservation } from "@contract";

const rate: RentalReservation = {
  id: "test",
  vehicle: "Test vehicle",
  supplier: "Test Drive",
  location: "Terminal",
  status: "cancelled",
  pickupDate: "2027-01-17",
  dropoffDate: "2027-01-19",
  age: 31,
  residence: "CA",
  currency: "GBP",
  totalMinor: 10134,
  terms: [
    "Return · Terminal",
    "Base · GBP 95.22",
    "Insurance fee GBP 5.00",
    "Tax GBP 1.12",
    "Cancellation Policy · Free cancellation.",
  ],
  freeCancellation: true,
  expiresAt: "2027-01-16T00:00:00Z",
};
describe("Rental price and trip summary", () => {
  it("plots only components matching the quoted currency and amount", () => {
    expect(costParts(rate).map((p) => p.amount)).toEqual([9522, 500, 112]);
    expect(costParts({ ...rate, totalMinor: 10234 })).toEqual([]);
    expect(costParts({ ...rate, currency: "USD" })).toEqual([]);
  });
  it("keeps terms and marks cancelled totals as historical", () => {
    const { container } = render(<RentalTicket rental={rate} />);
    expect(screen.getByRole("status")).toHaveTextContent("cancelled");
    expect(container.querySelectorAll(".cost-bar span")).toHaveLength(3);
    expect(container.textContent).toContain("Free cancellation.");
    expect(container.textContent).not.toContain("Pay at the counter");
  });
});
