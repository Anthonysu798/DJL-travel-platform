import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, within } from "@testing-library/react";

// PM decision 134 (5): the web receipt is checked for the mobile FAM-1 defect, a cancellation
// shown as done while the supplier has not yet confirmed it. While a trip is cancellation_pending
// (Confirm cancellation reserved the refund; only the worker sets "cancelled") the receipt reads the
// server's own status and refund state, and never shows the booking as cancelled.
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { cancellationQuote: vi.fn(), cancel: vi.fn(), trip: vi.fn(() => new Promise(() => {})) },
}));

import { trip } from "@/test/fixtures";
import { TripReceipt } from "./trip-receipt";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[\u00a0\u202f]/g, " ").trim();
const cancelledWords = /\b(booking cancelled|cancelled with the supplier)\b|^cancelled$/i;

beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"], shouldAdvanceTime: true });
  vi.setSystemTime(new Date("2026-12-01T12:00:00Z"));
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

describe("a trip whose cancellation is pending", () => {
  for (const kind of ["hotel", "flight", "car"] as const) {
    it(`${kind}: reads "Cancellation pending" with the refund pending, never a cancelled booking`, () => {
      const pending = trip(kind, {
        status: "cancellation_pending",
        details: { ...trip(kind).details, refundStatus: "pending", capabilities: [] },
      });
      render(<TripReceipt initial={pending} />);
      const status = screen.getByText("Cancellation pending");
      expect(status).toHaveAttribute("data-status", "cancellation_pending");
      expect(screen.getByText("Refund pending")).toHaveAttribute("data-status", "pending");
      const texts = Array.from(document.body.querySelectorAll("*"))
        .filter((element) => element.children.length === 0)
        .map((element) => plain(element.textContent));
      expect(texts.filter((text) => cancelledWords.test(text))).toEqual([]);
      // The supplier status is the server's, still the accepted booking.
      expect(within(screen.getByText("Supplier status").parentElement!).getByText("Confirmed by the supplier")).toBeInTheDocument();
      // Nothing offers to cancel again.
      expect(screen.queryByRole("button", { name: "Review cancellation" })).toBeNull();
    });
  }

  it("once the server reports it cancelled, the receipt says so", () => {
    render(<TripReceipt initial={trip("hotel", {
      status: "cancelled", supplierStatus: "cancelled",
      details: { ...trip("hotel").details, refundStatus: "pending", capabilities: [] },
    })} />);
    expect(screen.getByText("Cancelled")).toHaveAttribute("data-status", "cancelled");
    expect(screen.getByText("Cancelled with the supplier")).toBeInTheDocument();
  });
});
