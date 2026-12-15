import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { paymentStatusValues, supplierStatusValues, tripStatusValues } from "@contract";
import { trip } from "@/test/fixtures";
import { paymentStatusLabel, refundStatusLabel, supplierStatusLabel, TripStatus, tripStatusLabel, unknownStatus } from "./trip-status";

const machine = /^[a-z]+(_[a-z]+)*$/;

describe("status labels", () => {
  it("gives every contract payment, supplier and trip status a human label, never the raw code", () => {
    for (const [values, label] of [[paymentStatusValues, paymentStatusLabel], [supplierStatusValues, supplierStatusLabel], [tripStatusValues, tripStatusLabel]] as const) {
      for (const value of values) {
        const text = label(value);
        expect(text, value).not.toBe(unknownStatus);
        expect(text, value).not.toMatch(machine);
      }
    }
  });

  it("maps the receipt's statuses to plain language", () => {
    expect(supplierStatusLabel("accepted")).toBe("Confirmed by the supplier");
    expect(supplierStatusLabel("unknown")).toBe("Waiting for the supplier to confirm");
    expect(paymentStatusLabel("captured")).toBe("Payment captured");
    expect(paymentStatusLabel("not_started")).toBe("Not charged yet");
    expect(paymentStatusLabel("voided")).toBe("Authorization released");
    expect(refundStatusLabel("settled")).toBe("Refunded");
    expect(refundStatusLabel("rejected")).toBe("Refund not approved");
  });

  it("shows 'Unknown status' for values this build does not know, including prototype keys and non-strings", () => {
    for (const value of ["partially_captured", "SUPPLIER_TIMEOUT", "", "constructor", "__proto__", "toString", 7, null, undefined]) {
      expect(paymentStatusLabel(value)).toBe(unknownStatus);
      expect(supplierStatusLabel(value)).toBe(unknownStatus);
      expect(tripStatusLabel(value)).toBe(unknownStatus);
      expect(refundStatusLabel(value)).toBe(unknownStatus);
    }
  });

  it("never prints an unknown trip or refund status in the badge", () => {
    render(<TripStatus trip={trip("hotel", { status: "on_hold_by_partner" as never, details: { refundStatus: "chargeback_open" } })} />);
    expect(screen.getAllByText(unknownStatus)).toHaveLength(2);
    expect(document.body.textContent).not.toMatch(/on hold by partner|on_hold_by_partner|chargeback/i);
  });
});

describe("trip link names", () => {
  it("start with the visible 'View trip' and tell trips apart by title, kind, date and reference", async () => {
    const { tripLinkName } = await import("./trip-status");
    const { trip } = await import("@/test/fixtures");
    const stay = trip("hotel", { details: { ...trip("hotel").details, startDate: "2027-02-06" } });
    const again = { ...stay, id: "9a8b7c6d-0000-4000-8000-000000000000" };
    expect(tripLinkName(stay)).toBe("View trip: Harbour House, Hotel stay on Sat, Feb 6, 2027, reference 6f1c2a7e");
    expect(tripLinkName(again)).not.toBe(tripLinkName(stay));
    expect(tripLinkName(trip("car"))).toMatch(/^View trip: Kia Rio or similar, Car rental on Mon, Jan 11, 2027, reference /);
  });
});
