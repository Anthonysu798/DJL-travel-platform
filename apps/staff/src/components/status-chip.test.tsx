import { describe, expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { statusTone } from "@/lib/status";
import { StatusChip } from "./status-chip";

describe("status tone mapping", () => {
  it.each(["active", "allow", "approved", "confirmed", "refunded", "released", "settled", "ticketed"])("%s reads as success", (status) => {
    expect(statusTone(status)).toBe("success");
  });
  it.each(["pending", "hold", "held", "review", "cancellation_pending", "recovery_required", "refund_pending"])("%s reads as warning", (status) => {
    expect(statusTone(status)).toBe("warning");
  });
  it.each(["deny", "declined", "failed", "rejected", "suspended", "revoked"])("%s reads as danger", (status) => {
    expect(statusTone(status)).toBe("danger");
  });
  it("keeps unknown or malformed codes neutral", () => {
    for (const status of ["cancelled", "", "SETTLED", "toString", "__proto__", undefined, null, 3]) {
      expect(statusTone(status)).toBe("neutral");
    }
  });
});

describe("StatusChip", () => {
  it("shows the label as text and carries the tone for styling", () => {
    render(<StatusChip status="cancellation_pending" />);
    const chip = screen.getByText("Cancellation pending");
    expect(chip).toHaveAttribute("data-tone", "warning");
    expect(chip).toHaveAttribute("data-status", "cancellation_pending");
    expect(chip).toHaveClass("status");
  });
  it("gives an audit hold outcome the same warning tone as a held booking", () => {
    render(<><StatusChip status="hold" /><StatusChip status="held" /></>);
    expect(screen.getByText("Hold", { exact: true })).toHaveAttribute("data-tone", "warning");
    expect(screen.getByText("Held", { exact: true })).toHaveAttribute("data-tone", "warning");
  });
  it("never prints a raw safe code in a chip", () => {
    render(<StatusChip status="PAYMENT_OUTCOME_UNKNOWN" />);
    const chip = screen.getByText("Payment result unknown; reconciling");
    expect(chip).toHaveAttribute("data-tone", "neutral");
    expect(chip.textContent).not.toContain("PAYMENT");
  });
  it("renders the exact label the browser tests look for", () => {
    render(<><StatusChip status="settled" /><StatusChip status="review" /></>);
    expect(screen.getByText("Settled", { exact: true })).toHaveAttribute("data-tone", "success");
    expect(screen.getByText("Review", { exact: true })).toHaveAttribute("data-tone", "warning");
  });
});
