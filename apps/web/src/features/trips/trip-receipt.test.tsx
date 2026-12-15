import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, render, screen, waitFor, within } from "@testing-library/react";
import userEvent from "@testing-library/user-event";

const cancellationQuote = vi.fn();
const cancel = vi.fn();
const tripRead = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: {
    cancellationQuote: (...args: unknown[]) => cancellationQuote(...args),
    cancel: (...args: unknown[]) => cancel(...args),
    trip: (...args: unknown[]) => tripRead(...args),
  },
}));

import type { SupplierReferences } from "@contract";
import { trip } from "@/test/fixtures";
import { settleDelays, TripReceipt } from "./trip-receipt";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[  ]/g, " ").trim();
// Contract v1.2 CancellationQuote: tier and deadlineAt are required, lateFeeMinor is sent for refundable car rates.
const quoteOf = (feeMinor: number) => ({
  id: "cq-1", tripId: trip("car").id, currency: "USD", feeMinor, refundMinor: 13221 - feeMinor, expiresAt: "2027-01-01T00:00:00Z",
  tier: feeMinor === 0 ? "free" : "late", deadlineAt: feeMinor === 0 ? "2027-01-10T15:00:00.000Z" : "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500,
});
const withCancellation = (cancellation: Record<string, unknown>, overrides: Record<string, unknown> = {}) =>
  trip("car", { totalMinor: 13221, ...overrides, details: { ...trip("car").details, cancellation } });
const receipt = () => screen.getByRole("heading", { name: "Receipt" }).parentElement!;

beforeEach(() => {
  cancellationQuote.mockReset();
  cancel.mockReset();
  tripRead.mockReset();
  // A fixed clock before every fixture deadline (the car's free window ends 2027-01-10T15:00Z), so the suite
  // never rots with the calendar. Only Date is faked: polling and user events keep real timers.
  vi.useFakeTimers({ toFake: ["Date"], shouldAdvanceTime: true });
  vi.setSystemTime(new Date("2026-12-01T12:00:00Z"));
});
afterEach(() => vi.useRealTimers());

describe("car trip", () => {
  it("shows the rental facts, pick-up steps and the deposit kept apart from the online payment", () => {
    render(<TripReceipt initial={trip("car", { totalMinor: 13221, details: { ...trip("car").details, passengerName: "Avery Driver" } })} />);
    expect(screen.getByRole("heading", { level: 2, name: "Rental details" })).toBeInTheDocument();
    expect(screen.getByText("Avery Driver")).toBeInTheDocument();
    expect(screen.getByText("Kia Rio or similar (Economy)")).toBeInTheDocument();
    expect(plain(screen.getByText(/deposit hold$/).textContent)).toBe("CAD 200.00 deposit hold");
    expect(within(receipt()).getByText("Online payment")).toBeInTheDocument();
    expect(screen.queryByText("SHOULD-NOT-RENDER")).toBeNull();
  });

  it("states the free window before review, then shows no fee when the quote is in the free tier", async () => {
    cancellationQuote.mockResolvedValueOnce(quoteOf(0));
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    expect(plain(within(receipt()).getByText(/Free cancellation until/).textContent)).toBe("Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). After that, cancelling before pick-up costs USD 15.00.");
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    await waitFor(() => expect(within(receipt()).getByRole("status")).toHaveTextContent("Free cancellation"));
    expect(plain(within(receipt()).getByText("Cancellation fee").nextSibling?.textContent)).toBe("USD 0.00");
    expect(within(receipt()).getByRole("button", { name: "Confirm cancellation" })).toBeEnabled();
    expect(cancel).not.toHaveBeenCalled();
  });

  it("shows the late fee before the traveler confirms, and cancels only with that quote", async () => {
    cancellationQuote.mockResolvedValueOnce(quoteOf(1500));
    cancel.mockResolvedValueOnce(trip("car", { status: "cancelled", refundedMinor: 11721, details: { ...trip("car").details, capabilities: [] } }));
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    const status = await within(receipt()).findByRole("status");
    expect(plain(status.textContent)).toMatch(/Late cancellation.*USD 15\.00 fee applies/);
    expect(plain(within(receipt()).getByText("Cancellation fee").nextSibling?.textContent)).toBe("USD 15.00");
    expect(plain(within(receipt()).getByText("Refund to original payment method").nextSibling?.textContent)).toBe("USD 117.21");
    await user.click(screen.getByRole("button", { name: "Confirm cancellation" }));
    await waitFor(() => expect(cancel).toHaveBeenCalledWith(trip("car").id, { quoteId: "cq-1" }));
    expect(await screen.findByText("Cancelled")).toBeInTheDocument();
  });

  it("offers no cancellation on a prepaid rental", () => {
    render(<TripReceipt initial={trip("car", { details: { ...trip("car").details, capabilities: [] } })} />);
    expect(screen.queryByRole("button", { name: "Review cancellation" })).toBeNull();
    expect(within(receipt()).queryByText(/Free cancellation until/)).toBeNull();
  });

  it("labels a car still waiting for the supplier (car-timeout) and a risk hold", () => {
    const { unmount } = render(<TripReceipt initial={trip("car", { status: "pending" })} />);
    expect(screen.getByText("Pending supplier confirmation")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Review cancellation" })).toBeNull();
    unmount();
    render(<TripReceipt initial={trip("car", { status: "held" })} />);
    expect(screen.getByText("Under review")).toBeInTheDocument();
  });
});

describe("cancellation tier from details.cancellation (contract v1.2)", () => {
  beforeEach(() => {
    vi.useFakeTimers({ shouldAdvanceTime: true, toFake: ["Date"] });
    vi.setSystemTime(new Date("2027-01-01T12:00:00Z"));
  });

  it("free: says free cancellation until the deadline in the counter's local time, and offers review", () => {
    render(<TripReceipt initial={withCancellation({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    expect(plain(within(receipt()).getByText(/Free cancellation until/).textContent))
      .toBe("Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). After that, cancelling before pick-up costs USD 15.00.");
    expect(within(receipt()).queryByText(/^Free until/)).toBeNull();
    expect(screen.getByRole("button", { name: "Review cancellation" })).toBeEnabled();
  });

  it("late: says free cancellation ended and what cancelling costs now, until pick-up", () => {
    render(<TripReceipt initial={withCancellation({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    expect(plain(within(receipt()).getByText(/Free cancellation ended/).textContent))
      .toBe("Free cancellation ended. Cancelling now costs USD 15.00 until pick-up, Mon, Jan 11, 2027 · 10:00 (Toronto time).");
    expect(screen.getByRole("button", { name: "Review cancellation" })).toBeEnabled();
  });

  it("fee: shows the fee on a hotel", () => {
    render(<TripReceipt initial={trip("hotel", { details: { ...trip("hotel").details, timeZone: "America/Belize", cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" } } })} />);
    expect(plain(within(receipt()).getByText(/Cancelling now costs/).textContent)).toBe("Cancelling now costs USD 25.00 until Fri, Feb 5, 2027 · 17:00 (Belize time).");
  });

  it("none: hides the cancel action and says cancellation is not available, even if the offer allowed cancelling", () => {
    render(<TripReceipt initial={withCancellation({ tier: "none", lateFeeMinor: 1500 })} />);
    expect(within(receipt()).getByText("Cancellation is not available for this booking.")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Review cancellation" })).toBeNull();
    // The booked terms (left column) still quote the offer; the receipt states no free window.
    expect(within(receipt()).queryByText(/Free until|Free cancellation until/)).toBeNull();
  });

  it("rewords the free window when its deadline passes while the receipt stays open, with no other update (reviewer regression)", async () => {
    vi.useRealTimers(); // this block fakes only Date; this case also needs fake setTimeout
    vi.useFakeTimers();
    vi.setSystemTime(new Date("2027-01-10T14:59:00Z"));
    render(<TripReceipt initial={withCancellation({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    expect(within(receipt()).getByText(/Free cancellation until/)).toBeInTheDocument();
    await act(async () => { await vi.advanceTimersByTimeAsync(61_000); });
    expect(within(receipt()).queryByText(/Free cancellation until/)).toBeNull();
    expect(plain(within(receipt()).getByText(/These cancellation terms ended/).textContent)).toMatch(/Refresh status to see the current terms\.$/);
    expect(tripRead).not.toHaveBeenCalled();
  });

  it("a receipt resumed after the deadline (hidden tab, slept device) shows the ended wording at once (PM decision 10)", async () => {
    vi.useRealTimers();
    vi.useFakeTimers();
    vi.setSystemTime(new Date("2027-01-10T14:59:00Z"));
    render(<TripReceipt initial={withCancellation({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    expect(within(receipt()).getByText(/Free cancellation until/)).toBeInTheDocument();
    // The clock jumps past the deadline without the pending timer firing (the device slept).
    vi.setSystemTime(new Date("2027-01-10T15:30:00Z"));
    expect(within(receipt()).getByText(/Free cancellation until/)).toBeInTheDocument();
    for (const event of ["visibilitychange", "focus", "pageshow"]) {
      cleanup();
      vi.setSystemTime(new Date("2027-01-10T14:59:00Z"));
      render(<TripReceipt initial={withCancellation({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
      vi.setSystemTime(new Date("2027-01-10T15:30:00Z"));
      await act(async () => { (event === "visibilitychange" ? document : window).dispatchEvent(new Event(event)); });
      expect(within(receipt()).queryByText(/Free cancellation until/)).toBeNull();
      expect(within(receipt()).getByText(/These cancellation terms ended/)).toBeInTheDocument();
    }
  });

  it("keeps the free window on screen for a deadline weeks away (no immediate timer overflow) (reviewer regression)", async () => {
    vi.useRealTimers();
    vi.useFakeTimers();
    vi.setSystemTime(new Date("2027-01-01T12:00:00Z"));
    render(<TripReceipt initial={withCancellation({ tier: "free", feeMinor: 0, deadlineAt: "2027-03-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    await act(async () => { await vi.advanceTimersByTimeAsync(5_000); });
    expect(within(receipt()).getByText(/Free cancellation until/)).toBeInTheDocument();
    expect(within(receipt()).queryByText(/These cancellation terms ended/)).toBeNull();
  });

  it("does not show the none notice on a cancelled trip", () => {
    render(<TripReceipt initial={withCancellation({ tier: "none" }, { status: "cancelled" })} />);
    expect(screen.queryByText("Cancellation is not available for this booking.")).toBeNull();
  });

  it("names the quote's tier for a hotel (no kind-specific tier view)", async () => {
    cancellationQuote.mockResolvedValueOnce({ id: "cq-2", tripId: trip("hotel").id, currency: "USD", feeMinor: 2500, refundMinor: 26600, expiresAt: "2027-01-01T12:05:00Z", tier: "fee", deadlineAt: "2027-02-05T23:00:00.000Z" });
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("hotel", { details: { ...trip("hotel").details, cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" } } })} />);
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    expect(plain((await within(receipt()).findByRole("status")).textContent)).toBe("Cancellation fee A USD 25.00 fee applies to this cancellation.");
    expect(plain(within(receipt()).getByText("Cancellation fee", { selector: "dt" }).nextSibling?.textContent)).toBe("USD 25.00");
  });
});

describe("receipt status labels", () => {
  it("shows human labels for supplier and payment status, never the raw machine value", () => {
    render(<TripReceipt initial={trip("car")} />);
    expect(screen.getByText("Supplier status").nextSibling?.textContent).toBe("Confirmed by the supplier");
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Payment captured");
    expect(document.body.textContent).not.toMatch(/\baccepted\b|\bcaptured\b(?<!Payment captured)/);
  });

  it("shows 'Unknown status' for a value added after this build", () => {
    render(<TripReceipt initial={trip("car", { supplierStatus: "on_request" as never, paymentStatus: "partially_captured" as never })} />);
    expect(screen.getByText("Supplier status").nextSibling?.textContent).toBe("Unknown status");
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Unknown status");
    expect(document.body.textContent).not.toMatch(/on_request|on request|partially/);
  });
});

describe("refresh right after purchase", () => {
  const settling = () => trip("car", { status: "confirmed", paymentStatus: "not_started", supplierStatus: "not_started" });
  const settled = () => trip("car", { status: "confirmed", paymentStatus: "captured", supplierStatus: "accepted" });
  const advance = async (ms: number) => { await act(async () => { await vi.advanceTimersByTimeAsync(ms); }); };

  // Fake setTimeout too (the top-level beforeEach fakes only Date): reinstall, keeping the pinned clock.
  beforeEach(() => { vi.useRealTimers(); vi.useFakeTimers(); vi.setSystemTime(new Date("2026-12-01T12:00:00Z")); });

  it("polls a confirmed trip whose payment or supplier status is not_started, backing off, and stops once captured and accepted", async () => {
    tripRead.mockResolvedValueOnce(trip("car", { status: "confirmed", paymentStatus: "captured", supplierStatus: "not_started" })).mockResolvedValue(settled());
    render(<TripReceipt initial={settling()} />);
    expect(screen.getByText("Supplier status").nextSibling?.textContent).toBe("Updating…");
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Updating…");
    await advance(settleDelays[0] - 1);
    expect(tripRead).not.toHaveBeenCalled();
    await advance(1);
    expect(tripRead).toHaveBeenCalledTimes(1);
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Payment captured");
    // Backoff: the second read waits for the next, longer delay.
    await advance(settleDelays[1] - 1);
    expect(tripRead).toHaveBeenCalledTimes(1);
    await advance(1);
    expect(tripRead).toHaveBeenCalledTimes(2);
    expect(screen.getByText("Supplier status").nextSibling?.textContent).toBe("Confirmed by the supplier");
    await advance(120_000);
    expect(tripRead).toHaveBeenCalledTimes(2);
  });

  it("is bounded: after the last backoff step it stops and asks the traveler to refresh", async () => {
    tripRead.mockResolvedValue(settling());
    render(<TripReceipt initial={settling()} />);
    await advance(settleDelays.reduce((sum, delay) => sum + delay, 0));
    expect(tripRead).toHaveBeenCalledTimes(settleDelays.length);
    expect(within(receipt()).getByText(/still updating\. Use Refresh status/)).toBeInTheDocument();
    await advance(300_000);
    expect(tripRead).toHaveBeenCalledTimes(settleDelays.length);
  });

  it("does not poll a settled confirmed trip", async () => {
    render(<TripReceipt initial={settled()} />);
    await advance(60_000);
    expect(tripRead).not.toHaveBeenCalled();
  });

  it("does not treat not_started as settling on a declined trip", async () => {
    render(<TripReceipt initial={trip("car", { status: "declined", paymentStatus: "not_started", supplierStatus: "not_started" })} />);
    await advance(60_000);
    expect(tripRead).not.toHaveBeenCalled();
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Not charged yet");
  });

  it("keeps steady polling for a pending booking", async () => {
    tripRead.mockResolvedValue(trip("car", { status: "pending" }));
    render(<TripReceipt initial={trip("car", { status: "pending" })} />);
    await advance(1800 + 3000 * 4);
    expect(tripRead).toHaveBeenCalledTimes(5);
  });
});

describe("pending and held trips (PM decision)", () => {
  const free = { tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 };

  it("hides the cancellation tier line until the booking is confirmed, then shows it", () => {
    for (const status of ["pending", "held"] as const) {
      const { unmount } = render(<TripReceipt initial={withCancellation(free, { status, paymentStatus: "authorized", supplierStatus: "not_started" })} />);
      expect(within(receipt()).queryByText(/Free cancellation|Cancelling now|Cancellation is not available/)).toBeNull();
      expect(document.querySelector(".cancel-tier")).toBeNull();
      expect(screen.queryByRole("button", { name: "Review cancellation" })).toBeNull();
      unmount();
    }
    // The server sends tier none while a trip is not yet serviceable; that is hidden too.
    const { unmount } = render(<TripReceipt initial={withCancellation({ tier: "none" }, { status: "pending" })} />);
    expect(document.querySelector(".cancel-tier")).toBeNull();
    unmount();
    render(<TripReceipt initial={withCancellation(free)} />);
    expect(within(receipt()).getByText(/Free cancellation until/)).toBeInTheDocument();
  });

  it("shows the tier line once a polled pending trip comes back confirmed", async () => {
    tripRead.mockResolvedValue(withCancellation(free));
    render(<TripReceipt initial={withCancellation(free, { status: "pending", paymentStatus: "authorized", supplierStatus: "not_started" })} />);
    expect(document.querySelector(".cancel-tier")).toBeNull();
    expect(await within(receipt()).findByText(/Free cancellation until/, undefined, { timeout: 4000 })).toBeInTheDocument();
  });

  it("labels an authorization made at purchase as 'Payment authorized', not as unknown or unpaid", () => {
    render(<TripReceipt initial={trip("car", { status: "pending", paymentStatus: "authorized", supplierStatus: "not_started" })} />);
    expect(within(receipt()).getByText("Payment status").nextSibling?.textContent).toBe("Payment authorized");
    expect(document.body.textContent).not.toMatch(/Unknown status|Not charged yet/);
  });
});

describe("quote expiry", () => {
  const review = async (changes: Record<string, unknown> = {}) => {
    const user = userEvent.setup();
    vi.setSystemTime(new Date("2027-01-05T15:00:00Z"));
    cancellationQuote.mockResolvedValueOnce({ ...quoteOf(0), expiresAt: "2027-01-05T15:05:00Z", ...changes });
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    return user;
  };

  it("retains the policy deadline beside the separate five-minute quote expiry", async () => {
    await review();
    const body = plain(receipt().textContent);
    expect(body).toContain("Free cancellation until");
    expect(body).toContain("Sun, Jan 10, 2027 · 10:00 (Toronto time)");
    expect(body).toContain("Quote expires Tue, Jan 5, 2027 · 10:05 (Toronto time)");
  });

  it("reads the decision heading before either action and restores review focus on Keep", async () => {
    const user = await review();
    expect(screen.getByRole("heading", {name: "Cancellation quote"})).toHaveFocus();
    await user.tab();
    expect(screen.getByRole("button", {name: "Confirm cancellation"})).toHaveFocus();
    await user.tab();
    expect(screen.getByRole("button", {name: "Keep booking"})).toHaveFocus();
    await user.keyboard("{Enter}");
    expect(screen.getByRole("button", {name: "Review cancellation"})).toHaveFocus();
    expect(cancel).not.toHaveBeenCalled();
  });

  it("returns to Review if the focused quote expires without taking focus from another panel", async () => {
    await review();
    screen.getByRole("button", {name: "Keep booking"}).focus();
    vi.setSystemTime(new Date("2027-01-05T15:05:00Z"));
    act(() => { window.dispatchEvent(new Event("pageshow")); });
    expect(screen.getByRole("button", {name: "Review cancellation"})).toHaveFocus();
  });

  it("does not take focus on expiry when the reader is elsewhere", async () => {
    await review();
    const refresh = screen.getByRole("button", {name: "Refresh status"});
    refresh.focus();
    vi.setSystemTime(new Date("2027-01-05T15:05:00Z"));
    act(() => { window.dispatchEvent(new Event("focus")); });
    expect(refresh).toHaveFocus();
  });

  it("removes expired confirmation on return and requires a new quote", async () => {
    const user = await review();
    expect(screen.getByRole("button", { name: "Confirm cancellation" })).toBeEnabled();
    vi.setSystemTime(new Date("2027-01-05T15:05:00Z"));
    act(() => { window.dispatchEvent(new Event("pageshow")); });
    expect(screen.queryByRole("button", { name: "Confirm cancellation" })).toBeNull();
    expect(screen.getByRole("alert")).toHaveTextContent("This cancellation quote expired.");
    cancellationQuote.mockResolvedValueOnce({ ...quoteOf(0), id: "cq-2", expiresAt: "2027-01-05T15:10:00Z" });
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    expect(screen.getByRole("button", { name: "Confirm cancellation" })).toBeEnabled();
    expect(screen.queryByRole("alert")).toBeNull();
    expect(cancel).not.toHaveBeenCalled();
  });

  it("rechecks time on the tap when the deadline timer has not run", async () => {
    const user = await review();
    const confirm = screen.getByRole("button", { name: "Confirm cancellation" });
    vi.setSystemTime(new Date("2027-01-05T15:05:00Z"));
    await user.click(confirm);
    expect(cancel).not.toHaveBeenCalled();
    expect(screen.getByRole("alert")).toHaveTextContent("This cancellation quote expired.");
    expect(screen.getByRole("button", { name: "Review cancellation" })).toBeEnabled();
  });

  it.each([
    { tripId: "another-trip" }, { id: "" }, { id: 123 }, { currency: "CAD" }, { feeMinor: -1 },
    { feeMinor: 1, refundMinor: 13220, tier: "free" }, { refundMinor: 999999 }, { refundMinor: -1 },
    { tier: "none" }, { expiresAt: "missing" }, { expiresAt: "2027-01-05T15:00:00Z" },
    { deadlineAt: "2027-01-05T15:00:01Z" }, { deadlineAt: "invalid" },
    { expiresAt: "2027-01-06" }, { deadlineAt: "2027-01-10T15:00:00" },
  ])("never offers confirmation on inconsistent terms %o", async changes => {
    await review(changes);
    expect(screen.queryByRole("button", { name: "Confirm cancellation" })).toBeNull();
    expect(screen.getByRole("alert")).toBeVisible();
    expect(screen.getByRole("button", { name: "Review cancellation" })).toBeEnabled();
    expect(cancel).not.toHaveBeenCalled();
  });

  it("discards the open quote after a refreshed booking version", async () => {
    const user = await review();
    tripRead.mockResolvedValueOnce(trip("car", { version: 2, totalMinor: 13221 }));
    await user.click(screen.getByRole("button", { name: "Refresh status" }));
    expect(screen.queryByRole("button", { name: "Confirm cancellation" })).toBeNull();
    expect(screen.getByRole("button", { name: "Review cancellation" })).toBeEnabled();
  });

  it("is worded like a deadline, in the trip's own place, 24-hour, never in UTC (PM decision 13)", async () => {
    vi.setSystemTime(new Date("2027-01-05T15:00:00Z"));
    cancellationQuote.mockResolvedValueOnce({ ...quoteOf(0), expiresAt: "2027-01-05T15:05:00Z" });
    const user = userEvent.setup();
    render(<TripReceipt initial={trip("car", { totalMinor: 13221 })} />);
    await user.click(screen.getByRole("button", { name: "Review cancellation" }));
    const expiry = await within(receipt()).findByText(/^Quote expires/);
    expect(expiry.textContent?.replace(/\s/g, " ")).toBe("Quote expires Tue, Jan 5, 2027 · 10:05 (Toronto time)");
    expect(expiry.textContent).not.toMatch(/UTC|a\.m\.|p\.m\./);
  });
});

// Contract v1.2.6: the supplier's references sit in the trip facts after the trip reference, each with a copy action.
describe("supplier references", () => {
  const references: SupplierReferences = { confirmationCode: "RZPNX8", documents: [{ type: "e_ticket", reference: "9990000000010" }, { type: "e_ticket", reference: "9990000000011" }] };
  const facts = () => screen.getByRole("heading", { level: 2, name: /details/ }).closest("section")!;

  it("shows the airline booking reference and each e-ticket after the trip reference", () => {
    render(<TripReceipt initial={trip("flight", { status: "ticketed", supplierReferences: references })} />);
    const terms = within(facts()).getAllByRole("term").map((term) => term.textContent);
    expect(terms.slice(0, 4)).toEqual(["Trip reference", "Airline booking reference", "E-ticket 1", "E-ticket 2"]);
    expect(within(facts()).getByText("RZPNX8")).toHaveClass("reference");
    expect(within(facts()).getByText("9990000000011")).toBeInTheDocument();
    expect(within(facts()).getByRole("button", { name: "Copy airline booking reference" })).toBeInTheDocument();
    expect(within(facts()).getByRole("button", { name: "Copy e-ticket 2" })).toBeInTheDocument();
  });

  it("names a hotel's code and a single voucher by kind, and shows nothing without references", () => {
    render(<TripReceipt initial={trip("hotel", { supplierReferences: { confirmationCode: "H123456789", documents: [{ type: "voucher", reference: "HV12345678" }] } })} />);
    expect(within(facts()).getByText("Hotel confirmation code")).toBeInTheDocument();
    expect(within(facts()).getByText("Voucher")).toBeInTheDocument();
    cleanup();
    render(<TripReceipt initial={trip("hotel")} />);
    expect(within(facts()).queryByText("Hotel confirmation code")).toBeNull();
    expect(within(facts()).queryByRole("button", { name: /^Copy/ })).toBeNull();
  });

  it("copies the reference, confirms it and announces it", async () => {
    const writeText = vi.fn().mockResolvedValue(undefined);
    const user = userEvent.setup();
    Object.defineProperty(navigator, "clipboard", { value: { writeText }, configurable: true });
    render(<TripReceipt initial={trip("car", { supplierReferences: { confirmationCode: "R123456789", documents: [] } })} />);
    await user.click(within(facts()).getByRole("button", { name: "Copy rental confirmation" }));
    expect(writeText).toHaveBeenCalledWith("R123456789");
    expect(await within(facts()).findByRole("button", { name: "Copy rental confirmation" })).toHaveTextContent("Copied");
    expect(within(facts()).getByRole("status")).toHaveTextContent("Rental confirmation copied");
  });
});
