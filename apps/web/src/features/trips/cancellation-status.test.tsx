import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import type { CancellationQuote, CancellationStatus } from "@contract";
import { trip } from "@/test/fixtures";
import { CancellationSummary, cancellationStatus, deadlineZone, QuoteTier } from "./cancellation-status";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[  ]/g, " ").trim();
const before = Date.parse("2027-01-01T00:00:00Z");
const summary = (status: CancellationStatus, kind: "car" | "hotel" | "flight" = "car", now = before) => {
  render(<CancellationSummary trip={trip(kind)} status={status} now={now} />);
  return plain(document.querySelector(".cancel-tier")?.textContent);
};

describe("reading details.cancellation", () => {
  it("accepts the contract shape and keeps only valid fields", () => {
    expect(cancellationStatus({ cancellation: { tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 } }))
      .toEqual({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 });
    expect(cancellationStatus({ cancellation: { tier: "none" } })).toEqual({ tier: "none" });
    expect(cancellationStatus({ cancellation: { tier: "fee", feeMinor: -1, deadlineAt: "soon", lateFeeMinor: 1.5 } })).toEqual({ tier: "fee" });
  });

  it("treats missing, malformed and unknown tiers as unavailable terms", () => {
    for (const cancellation of [undefined, null, "free", [], { tier: "partial" }, { tier: 1 }, {}]) {
      expect(cancellationStatus({ cancellation })).toBeUndefined();
    }
  });

  it("reads the deadline in the counter, property or departure zone", () => {
    expect(deadlineZone(trip("car"))).toBe("America/Toronto");
    expect(deadlineZone(trip("hotel", { details: { timeZone: "America/Belize" } }))).toBe("America/Belize");
    expect(deadlineZone(trip("flight", { details: { segments: [{ departureTimeZone: "America/Toronto" }] } }))).toBe("America/Toronto");
    expect(deadlineZone(trip("hotel", { details: {} }))).toBeUndefined();
  });
});

describe("CancellationSummary", () => {
  it("free: the free window in the counter's local time, then the late fee", () => {
    expect(summary({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 }))
      .toBe("Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). After that, cancelling before pick-up costs USD 15.00.");
  });

  it("free on a hotel without a late fee says only the free window", () => {
    render(<CancellationSummary trip={trip("hotel", { details: { timeZone: "America/Belize" } })} status={{ tier: "free", feeMinor: 0, deadlineAt: "2027-02-05T23:00:00.000Z" }} now={before} />);
    expect(plain(document.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation until Fri, Feb 5, 2027 · 17:00 (Belize time).");
  });

  it("fee: shows the fee that applies now and until when; a hotel with no zone reads its local time, never UTC (PM decision 11)", () => {
    const local = new Intl.DateTimeFormat("en-GB", { hour: "2-digit", minute: "2-digit", hourCycle: "h23" }).format(new Date("2027-02-05T23:00:00.000Z"));
    const day = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", year: "numeric" }).format(new Date("2027-02-05T23:00:00.000Z"));
    const text = summary({ tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" }, "hotel");
    expect(text).toBe(`Cancelling now costs USD 25.00 until ${day} · ${local} (local time).`);
    expect(text).not.toMatch(/UTC/);
  });

  it("no zone: the server's local wall string for the same deadline, as (local time)", () => {
    render(<CancellationSummary trip={trip("hotel", { details: { cancellationDeadline: "2027-02-05T17:00:00", cancellationDeadlineAt: "2027-02-05T23:00:00.000Z" } })}
      status={{ tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" }} now={before} />);
    expect(plain(document.querySelector(".cancel-tier")?.textContent)).toBe("Cancelling now costs USD 25.00 until Fri, Feb 5, 2027 · 17:00 (local time).");
  });

  it("late: free cancellation ended and cancelling now costs the fee until pick-up", () => {
    expect(summary({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 }))
      .toBe("Free cancellation ended. Cancelling now costs USD 15.00 until pick-up, Mon, Jan 11, 2027 · 10:00 (Toronto time).");
  });

  it("none: cancellation is not available", () => {
    expect(summary({ tier: "none", lateFeeMinor: 1500 })).toBe("Cancellation is not available for this booking.");
  });

  it("does not promise a window that has already ended while the page was open", () => {
    const text = summary({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 }, "car", Date.parse("2027-01-10T16:00:00Z"));
    expect(text).toMatch(/^These cancellation terms ended Sun, Jan 10, 2027 · 10:00 \(Toronto time\)\. Refresh status/);
    expect(text).not.toMatch(/Free cancellation until/);
  });
});

describe("QuoteTier", () => {
  const quote = (overrides: Partial<CancellationQuote>): CancellationQuote => ({
    id: "cq-1", tripId: "t", currency: "USD", feeMinor: 0, refundMinor: 29100, expiresAt: "2027-01-01T00:00:00Z", tier: "free", deadlineAt: "2027-02-05T23:00:00Z", ...overrides,
  });
  it("names the tier the server applied", () => {
    const { rerender } = render(<QuoteTier quote={quote({})} />);
    expect(screen.getByRole("status")).toHaveTextContent("Free cancellation");
    rerender(<QuoteTier quote={quote({ tier: "fee", feeMinor: 2500 })} />);
    expect(plain(screen.getByRole("status").textContent)).toBe("Cancellation fee A USD 25.00 fee applies to this cancellation.");
    rerender(<QuoteTier quote={quote({ tier: "late", feeMinor: 1500 })} />);
    expect(plain(screen.getByRole("status").textContent)).toMatch(/^Late cancellation.*USD 15\.00 fee applies/);
  });

  it("never says no fee applies when the quote withholds a fee, whatever the tier says (reviewer regression)", () => {
    const { rerender } = render(<QuoteTier quote={quote({ tier: "free", feeMinor: 1500 })} />);
    expect(plain(screen.getByRole("status").textContent)).toBe("Cancellation fee A USD 15.00 fee applies to this cancellation.");
    expect(screen.getByRole("status")).not.toHaveTextContent("No fee");
    rerender(<QuoteTier quote={quote({ tier: "free", feeMinor: 0 })} />);
    expect(screen.getByRole("status")).toHaveTextContent("No fee applies");
  });
});
