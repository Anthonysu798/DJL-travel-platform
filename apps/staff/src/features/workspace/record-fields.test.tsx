import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import type { StaffItem } from "@contract";
import { RecordFields } from "./record-fields";

// Car facts come from the API's staff projection (services/api/src/security/staff.mjs carFacts):
// plain worded strings for pick-up and drop-off, a class code and the supplier name. Nothing else.
const carFacts = { pickup: "YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)", dropoff: "YUL · Thu, Jan 14, 2027 · 09:30 (Toronto time)", vehicleClass: "fullsize", supplier: "Maple Drive" };
const base = { id: "00000000-0000-4000-8000-0000000000c1", title: "Toyota Corolla or similar", status: "held", version: 2, actions: [] };

// Reads the <dl> as label → value pairs, in render order.
function rows(container: HTMLElement) {
  return [...container.querySelectorAll("dl > div")].map((row) => [row.querySelector("dt")!.textContent, row.querySelector("dd")!.textContent]);
}
const value = (container: HTMLElement, title: string) => rows(container).find(([dt]) => dt === title)?.[1];

describe("RecordFields car facts", () => {
  it("shows pickup, drop-off, class and rental company on a risk review, with the car kind labelled", () => {
    const item: StaffItem = { ...base, fields: { kind: "car", amountMinor: 32100, currency: "CAD", signal: "manual_review", ...carFacts } };
    const { container } = render(<RecordFields item={item} module="risk" />);
    expect(value(container, "Booking type")).toBe("Car rental");
    expect(value(container, "Pick-up")).toBe(carFacts.pickup);
    expect(value(container, "Drop-off")).toBe(carFacts.dropoff);
    // The label is the hyphenated noun, never the old "Pickup".
    expect(rows(container).map(([dt]) => dt)).not.toContain("Pickup");
    expect(value(container, "Vehicle class")).toBe("Full-size");
    expect(value(container, "Rental company")).toBe("Maple Drive");
    expect(value(container, "Booking total")).toMatch(/^CAD\s321\.00$/);
  });

  it("shows the same car facts on a case and a refund request, after the booking facts", () => {
    const caseItem: StaffItem = { ...base, fields: { assignee: "support", team: "north", contact: "Masked", bookingId: "b-1", currency: "CAD", amountMinor: 32100, remainingMinor: 32100, notes: 0, ...carFacts } };
    const caseView = render(<RecordFields item={caseItem} module="cases" />);
    const caseTitles = rows(caseView.container).map(([dt]) => dt);
    expect(caseTitles.slice(-4)).toEqual(["Pick-up", "Drop-off", "Vehicle class", "Rental company"]);
    expect(value(caseView.container, "Contact details")).toBe("Masked");
    caseView.unmount();

    const refund: StaffItem = { ...base, fields: { amountMinor: 32100, currency: "CAD", beneficiary: "Original tender", bookingId: "b-1", reason: "supplier_disruption", remainingMinor: 32100, execution: "pending", attempts: 1, ...carFacts, vehicleClass: "suv" } };
    const { container } = render(<RecordFields item={refund} module="refunds" />);
    expect(value(container, "Vehicle class")).toBe("SUV");
    expect(value(container, "Rental company")).toBe("Maple Drive");
    expect(value(container, "Pick-up")).toBe(carFacts.pickup);
    expect(value(container, "Reason")).toBe("Supplier disruption");
  });

  it.each([
    ["economy", "Economy"], ["compact", "Compact"], ["midsize", "Midsize"], ["fullsize", "Full-size"],
    ["suv", "SUV"], ["premium", "Premium"], ["minivan", "Minivan"],
  ])("labels vehicle class %s as %s", (code, text) => {
    const item: StaffItem = { ...base, fields: { kind: "car", ...carFacts, vehicleClass: code } };
    const { container } = render(<RecordFields item={item} module="risk" />);
    expect(value(container, "Vehicle class")).toBe(text);
  });

  it("falls back to sentence case for an unknown class and never labels the supplier or times", () => {
    const item: StaffItem = { ...base, fields: { kind: "car", ...carFacts, vehicleClass: "electric_midsize", supplier: "suv" } };
    const { container } = render(<RecordFields item={item} module="risk" />);
    expect(value(container, "Vehicle class")).toBe("Electric midsize");
    // The supplier is a name, shown verbatim even when it collides with a class code.
    expect(value(container, "Rental company")).toBe("suv");
    expect(value(container, "Pick-up")).toBe(carFacts.pickup);
  });

  it("shows no car rows for a hotel or flight record", () => {
    const item: StaffItem = { ...base, fields: { kind: "hotel", amountMinor: 45000, currency: "CAD", signal: "manual_review" } };
    const { container } = render(<RecordFields item={item} module="risk" />);
    expect(value(container, "Booking type")).toBe("Hotel");
    for (const title of ["Pick-up", "Drop-off", "Vehicle class", "Rental company"]) expect(screen.queryByText(title)).toBeNull();
  });

  it("ignores fields the module does not list and values that are not text or numbers", () => {
    const item: StaffItem = {
      ...base,
      fields: { kind: "car", ...carFacts, driverName: "Synthetic Driver", driverAgeBand: "21_24", pickup: null, dropoff: { code: "YUL" }, supplier: ["Maple Drive"] } as unknown as StaffItem["fields"],
    };
    const { container } = render(<RecordFields item={item} module="risk" />);
    const titles = rows(container).map(([dt]) => dt);
    expect(titles).toEqual(["Reference", "Version", "Booking type", "Vehicle class"]);
    expect(container.textContent).not.toContain("Synthetic Driver");
    expect(container.textContent).not.toMatch(/21[_ ]24/);
  });

  it("does not show car facts on access or audit records even if the API sent them", () => {
    const access: StaffItem = { ...base, fields: { type: "member", role: "support", ...carFacts } };
    const { container } = render(<RecordFields item={access} module="access" />);
    expect(rows(container).map(([dt]) => dt)).not.toContain("Pick-up");
    expect(container.textContent).not.toContain("Maple Drive");
  });

  describe("booking type on cases and refunds", () => {
    const caseFields = { assignee: "support", team: "north", bookingId: "b-1", currency: "CAD", amountMinor: 45000, remainingMinor: 45000 };
    const refundFields = { amountMinor: 12000, currency: "CAD", beneficiary: "Original tender", bookingId: "b-1", reason: "supplier_disruption", remainingMinor: 45000 };

    it.each([
      ["cases", "hotel", "Hotel"], ["cases", "flight", "Flight"], ["cases", "car", "Car rental"],
      ["refunds", "hotel", "Hotel"], ["refunds", "flight", "Flight"], ["refunds", "car", "Car rental"],
    ] as const)("shows the %s booking type %s as %s, right after the version", (module, kind, text) => {
      const item: StaffItem = { ...base, fields: { ...(module === "cases" ? caseFields : refundFields), kind } };
      const { container } = render(<RecordFields item={item} module={module} />);
      expect(value(container, "Booking type")).toBe(text);
      expect(rows(container).map(([dt]) => dt).slice(0, 3)).toEqual(["Reference", "Version", "Booking type"]);
      expect(container.textContent).not.toContain(kind === "car" ? "car " : kind);
    });

    it.each(["cases", "refunds"] as const)("renders no booking type row on %s when the API omits it or sends a blank or non-text value", (module) => {
      const fields = module === "cases" ? caseFields : refundFields;
      for (const kind of [undefined, "", "   ", "\u00a0", null, 0, 7, { code: "car" }]) {
        const item: StaffItem = { ...base, fields: { ...fields, ...(kind === undefined ? {} : { kind }) } as unknown as StaffItem["fields"] };
        const { container, unmount } = render(<RecordFields item={item} module={module} />);
        expect(rows(container).map(([dt]) => dt)).not.toContain("Booking type");
        expect(screen.queryByText("Booking type")).toBeNull();
        unmount();
      }
    });

    it("labels an unknown booking type readably instead of printing a raw code", () => {
      const item: StaffItem = { ...base, fields: { ...caseFields, kind: "rail_pass" } };
      const { container } = render(<RecordFields item={item} module="cases" />);
      expect(value(container, "Booking type")).toBe("Rail pass");
    });
  });

  describe("safe codes in staff fields", () => {
    it.each([
      ["PAYMENT_BINDING_CHANGED", "Payment amount or currency changed; needs review"],
      ["PAYMENT_OUTCOME_UNKNOWN", "Payment result unknown; reconciling"],
      ["PAYMENT_METHOD_UNVERIFIED", "No verified payment method; needs a new payment"],
    ])("shows the risk review reason %s as words", (code, text) => {
      const item: StaffItem = { ...base, fields: { kind: "hotel", signal: code } };
      const { container } = render(<RecordFields item={item} module="risk" />);
      expect(value(container, "Review reason")).toBe(text);
      expect(container.textContent).not.toContain(code);
    });

    it.each([
      ["REFUND_LIMIT", "Refund exceeds the remaining refundable amount"],
      ["STALE_REQUEST", "Request out of date; review the current version"],
      ["REFUND_APPROVAL_REQUIRED", "Current refund approval required"],
      ["SESSION_UNAVAILABLE", "Session ended or not recognized"],
    ])("shows the denied staff action reason %s on an audit record as its own words, not the generic fallback", (code, text) => {
      const item: StaffItem = { ...base, fields: { actor: "qa_finance", role: "finance", objectId: "refunds", reason: code } };
      const { container } = render(<RecordFields item={item} module="audit" />);
      expect(value(container, "Reason code")).toBe(text);
      expect(container.textContent).not.toContain("Unrecognized system status");
      expect(container.textContent).not.toContain(code);
    });

    it("shows a worker event and an unknown code on an audit record without printing either code", () => {
      const known: StaffItem = { ...base, fields: { actor: "system", role: "worker", objectId: "op-1", reason: "WORKER_RETRY_EXHAUSTED" } };
      const first = render(<RecordFields item={known} module="audit" />);
      expect(value(first.container, "Reason code")).toBe("Automatic retries used up; needs manual follow-up");
      first.unmount();
      const unknown: StaffItem = { ...base, fields: { actor: "system", role: "worker", objectId: "op-1", reason: "LEDGER_DRIFT_DETECTED" } };
      const { container } = render(<RecordFields item={unknown} module="audit" />);
      expect(value(container, "Reason code")).toBe("Unrecognized system status; needs review");
      expect(container.textContent).not.toMatch(/LEDGER|DRIFT/);
    });

    it("leaves free-text fields such as the actor verbatim even when they look like a code", () => {
      const item: StaffItem = { ...base, fields: { actor: "OPS_BOT_1", role: "worker", objectId: "op-1", reason: "case_note" } };
      const { container } = render(<RecordFields item={item} module="audit" />);
      expect(value(container, "Actor")).toBe("OPS_BOT_1");
      expect(value(container, "Reason code")).toBe("Case note");
    });
  });
});
