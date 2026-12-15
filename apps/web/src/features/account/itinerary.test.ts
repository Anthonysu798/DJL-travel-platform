import { expect, it } from "vitest";
import { trip } from "@/test/fixtures";
import { itinerary } from "./itinerary";
import type { RentalReservation } from "@contract";

const rental: RentalReservation = {
  id: "r1",
  status: "confirmed",
  vehicle: "Compact",
  location: "Toronto",
  supplier: "Example",
  pickupDate: "2027-01-12",
  dropoffDate: "2027-01-16",
  age: 36,
  residence: "CA",
  currency: "CAD",
  totalMinor: 11200,
  terms: [],
  freeCancellation: true,
  expiresAt: "",
  driverName: "Private name",
};
it("includes cancelled cars in history and keeps uncertain bookings out of the travel calendar", () => {
  const { rows } = itinerary(
    [trip("flight", { status: "recovery_required", details: { startDate: "2027-01-11" } })],
    [
      { ...rental, status: "cancelled" },
      { ...rental, id: "r2" },
    ],
    "2027-01-10",
  );
  expect(rows).toHaveLength(3);
  expect(rows.filter((r) => r.upcoming).map((r) => r.href)).toEqual(["/trips?rental=r2"]);
  expect(rows[0].end).toBe("2027-01-16");
  expect(JSON.stringify(rows)).not.toContain("Private name");
});
it("does not add together refunds in different currencies", () => {
  const { refunds } = itinerary(
    [
      trip("flight", { currency: "CAD", refundedMinor: 504 }),
      trip("car", { currency: "USD", refundedMinor: 987 }),
    ],
    [],
    "2027-01-10",
  );
  expect(refunds).toEqual([expect.stringMatching(/CAD\s5.04/), expect.stringMatching(/USD\s9.87/)]);
});
