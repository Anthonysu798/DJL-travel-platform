// The checkout summary (server-rendered aside) for PM decisions 1 and 2: its tier line is live (switches to the
// "ended" wording at a free deadline with no reload), and a late or none tier hides the generic terms and the
// Refundable chip; without details.cancellation both stay.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, fireEvent, render, screen, within } from "@testing-library/react";

// paymentConfig: a mock deployment (GET /v1/payment-config, contract v1.2.5).
const api = { offer: vi.fn(), account: vi.fn(), paymentConfig: vi.fn(async () => ({ provider: "mock" })) };
const quote = vi.fn();
const purchase = vi.fn();
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { quote: (...args: unknown[]) => quote(...args), purchase: (...args: unknown[]) => purchase(...args) },
}));
vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(async () => api), getSession: vi.fn(async () => ({ alias: "qa_traveler" })) }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));

import { ApiError } from "@/lib/http";
import { carDetails, offer } from "@/test/fixtures";
import CheckoutPage from "./page";

const scope = globalThis as { ResizeObserver?: unknown };
scope.ResizeObserver ??= class { observe() {} unobserve() {} disconnect() {} };

const deadlineAt = "2027-01-10T15:00:00.000Z";
const deadline = Date.parse(deadlineAt);
const car = (cancellation?: object) => offer("car", { details: { ...carDetails, ...(cancellation ? { cancellation } : {}) } });
const generic = /^Free cancellation until 24 hours before pickup/;
const aside = () => document.querySelector("aside")!;

async function renderCheckout(item: ReturnType<typeof offer>) {
  api.offer.mockResolvedValue(item);
  api.account.mockResolvedValue({ saved: false });
  const page = await CheckoutPage({ searchParams: Promise.resolve({ kind: "cars", offer: item.id, pickup: "YYZ", pickupDate: "2027-01-11" }) });
  render(page);
}

beforeEach(() => {
  sessionStorage.clear();
  quote.mockReset();
  purchase.mockReset();
  vi.useFakeTimers();
  vi.setSystemTime(deadline - 60_000);
});
afterEach(() => vi.useRealTimers());

describe("checkout summary terms", () => {
  it("switches the free line to the ended wording at the deadline, with no reload", async () => {
    await renderCheckout(car({ tier: "free", feeMinor: 0, deadlineAt, lateFeeMinor: 1500 }));
    const line = () => aside().querySelector(".cancel-tier")!;
    expect(line()).toHaveAttribute("data-tier", "free");
    await act(async () => { await vi.advanceTimersByTimeAsync(59_999); });
    expect(line()).toHaveAttribute("data-tier", "free");
    await act(async () => { await vi.advanceTimersByTimeAsync(1); });
    expect(line()).toHaveAttribute("data-tier", "ended");
    expect(aside().textContent).not.toMatch(/Free cancellation until (Sun|Sat|Mon)/);
  });

  it("late: the tier line alone, no generic terms and no Refundable chip", async () => {
    vi.setSystemTime(deadline + 60_000);
    await renderCheckout(car({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 }));
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "late");
    expect(screen.queryByText(generic)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("without details.cancellation: the generic terms and the Refundable chip, as before", async () => {
    await renderCheckout(car());
    expect(screen.getByText(generic)).toBeInTheDocument();
    expect(screen.getByText("Refundable")).toBeInTheDocument();
  });
});

// PM decision 9: once a quote exists, the summary's chip, tier line and terms come from quote.details.cancellation.
describe("checkout summary follows the current quote (PM decision 9)", () => {
  const free = { tier: "free", feeMinor: 0, deadlineAt, lateFeeMinor: 1500 };
  const plain = (value: string | null | undefined) => (value ?? "").replace(/[\u00a0\u202f]/g, " ").replace(/\s+/g, " ").trim();
  const advance = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });
  const lateQuote = (id = "quote-late") => ({ id, offerId: "car-refundable", currency: "USD", totalMinor: 13221, expiresAt: "2027-01-10T15:05:00.000Z",
    terms: "Free cancellation until 24 hours before pickup. After that, cancelling before pickup costs $15.00.",
    details: { cancellation: { tier: "late", feeMinor: 1500 } } });
  const check = async (name = "Check final price") => { fireEvent.click(screen.getByRole("button", { name })); await advance(0); };

  it("a free offer with a late quote: the late tier, no Refundable chip, no generic terms, no 'Get a fresh quote'", async () => {
    await renderCheckout(car(free));
    expect(within(aside()).getByText("Refundable")).toBeInTheDocument();
    quote.mockResolvedValueOnce(lateQuote());
    await check();
    const line = aside().querySelector(".cancel-tier")!;
    expect(line).toHaveAttribute("data-tier", "late");
    expect(plain(line.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(aside().textContent).not.toMatch(/Refundable/);
    expect(aside().textContent).not.toMatch(/Free cancellation until/);
    expect(aside().textContent).not.toMatch(/Get a fresh quote/);
    // The quote review agrees.
    expect(document.body.textContent).not.toMatch(/Free cancellation until|Get a fresh quote/);
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("crossing the free deadline, then taking the fresh late quote: ended, then late, never the generic promise", async () => {
    quote.mockResolvedValueOnce({ ...lateQuote("quote-free"), expiresAt: deadlineAt, details: { cancellation: free } });
    await renderCheckout(car(free));
    await check();
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "free");
    expect(within(aside()).getByText("Refundable")).toBeInTheDocument();
    await advance(60_000);
    // The quote expired at the deadline: the summary falls back to the offer, now ended.
    expect(screen.getByRole("alert")).toHaveTextContent("This quote expired. Request a new total.");
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "ended");
    expect(within(aside()).queryByText("Refundable")).toBeNull();
    expect(within(aside()).queryByText(generic)).toBeNull();
    quote.mockResolvedValueOnce(lateQuote());
    await check("Check again");
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "late");
    expect(aside().textContent).not.toMatch(/Refundable|Free cancellation until|Get a fresh quote/);
  });

  it("a fresh free quote keeps the chip and the quote's terms; a quote with no status falls back to the offer's", async () => {
    const later = "2027-01-12T15:00:00.000Z";
    quote.mockResolvedValueOnce({ ...lateQuote("quote-free"), expiresAt: later, terms: "Quote terms sentence.", details: { cancellation: { tier: "free", feeMinor: 0, deadlineAt: later, lateFeeMinor: 1500 } } });
    await renderCheckout(car({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" }));
    expect(within(aside()).queryByText("Refundable")).toBeNull();
    await check();
    expect(within(aside()).getByText("Refundable")).toBeInTheDocument();
    expect(within(aside()).getByText("Quote terms sentence.")).toBeInTheDocument();
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "free");
  });

  it("before a quote, an offer whose free deadline passes on the open page hides the chip and the generic terms", async () => {
    await renderCheckout(car(free));
    expect(within(aside()).getByText(generic)).toBeInTheDocument();
    await advance(59_999);
    expect(within(aside()).getByText("Refundable")).toBeInTheDocument();
    await advance(1);
    expect(within(aside()).queryByText("Refundable")).toBeNull();
    expect(within(aside()).queryByText(generic)).toBeNull();
    expect(aside().querySelector(".cancel-tier")).toHaveAttribute("data-tier", "ended");
  });
});

// PM decisions 29 (web parity) and 44, through the real page: the page keys the stored purchase attempt by the account
// alias and the checkout's own query (which names the offer). A 409 conflict removes that stored attempt and ends the
// screen in the terminal state (the message and "Check My Trips", no Pay; the header keeps "Back to results"), so
// reopening the same checkout starts fresh and another offer in the same tab pays with a fresh key.
describe("a 409 conflict releases the stored attempt and ends this checkout (PM decisions 29 and 44, web)", () => {
  const advance = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });
  const quoteFor = (id: string, offerId: string) => ({ id, offerId, currency: "USD", totalMinor: 13221, expiresAt: "2027-01-10T15:05:00.000Z",
    terms: "Free cancellation until 24 hours before pickup." });
  const checkoutKeys = () => Object.keys(sessionStorage).filter((key) => key.startsWith("djl.checkout."));

  async function payFor(id: string) {
    fireEvent.click(screen.getByRole("button", { name: "Check final price" }));
    await advance(0);
    fireEvent.change(screen.getByLabelText("Lead driver's name"), { target: { value: "Qa Driver" } });
    fireEvent.click(screen.getByRole("checkbox", { name: /I accept the total/ }));
    fireEvent.click(screen.getByRole("button", { name: /^Pay / }));
    await advance(0);
    expect(purchase.mock.calls.at(-1)![0]).toMatchObject({ quoteId: id });
    return purchase.mock.calls.at(-1)![1] as string;
  }

  for (const code of ["IDEMPOTENCY_CONFLICT", "QUOTE_USED"]) {
    it(`${code}: no stored attempt is left, the terminal state shows, and the same checkout and another offer start fresh`, async () => {
      const assign = vi.fn();
      vi.stubGlobal("location", { ...window.location, assign });
      try {
        quote.mockResolvedValueOnce(quoteFor("quote-a", "car-refundable"));
        purchase.mockRejectedValueOnce(new ApiError(409, code, "Already used."));
        await renderCheckout(car());
        const refused = await payFor("quote-a");
        expect(checkoutKeys()).toEqual([]);
        expect(screen.getByRole("alert")).toHaveTextContent("Already used.");
        expect(screen.getByRole("link", { name: "Check My Trips" })).toHaveAttribute("href", "/trips");
        expect(screen.getByRole("link", { name: /Back to results/ })).toBeInTheDocument();
        expect(screen.queryByRole("button", { name: /^Pay / })).toBeNull();
        expect(screen.queryByRole("button", { name: /Check final price|Check again/ })).toBeNull();
        expect(screen.queryByText("Pay now")).toBeNull();

        // Reopening the same checkout (same alias and query): nothing restored, a fresh quote and a fresh key.
        cleanup();
        quote.mockResolvedValueOnce(quoteFor("quote-a2", "car-refundable"));
        purchase.mockResolvedValueOnce({ id: "6f1c2a7e-1111-4222-8333-944455556666" });
        await renderCheckout(car());
        expect(screen.queryByText(/This checkout may already have reached us/)).toBeNull();
        expect(screen.queryByRole("link", { name: "Check My Trips" })).toBeNull();
        const again = await payFor("quote-a2");
        expect(again).toMatch(/^[0-9a-f]{32}$/);
        expect(again).not.toBe(refused);
        expect(assign).toHaveBeenCalledWith("/trips/6f1c2a7e-1111-4222-8333-944455556666");

        cleanup();
        quote.mockResolvedValueOnce(quoteFor("quote-b", "car-compact"));
        purchase.mockResolvedValueOnce({ id: "7a2d3b8f-2222-4333-8444-a55566667777" });
        await renderCheckout(offer("car", { id: "car-compact", details: carDetails }));
        expect(screen.queryByText(/This checkout may already have reached us/)).toBeNull();
        const fresh = await payFor("quote-b");
        expect(fresh).toMatch(/^[0-9a-f]{32}$/);
        expect(fresh).not.toBe(refused);
        expect(assign).toHaveBeenCalledWith("/trips/7a2d3b8f-2222-4333-8444-a55566667777");
      } finally {
        vi.unstubAllGlobals();
      }
    });
  }

  it("an uncertain outcome keeps the stored attempt for that checkout: reopening it restores the same key", async () => {
    quote.mockResolvedValueOnce(quoteFor("quote-a", "car-refundable"));
    purchase.mockRejectedValueOnce(new TypeError("Failed to fetch"));
    await renderCheckout(car());
    const held = await payFor("quote-a");
    expect(checkoutKeys()).toEqual([expect.stringMatching(/^djl\.checkout\.qa_traveler\..*offer=car-refundable/)]);
    cleanup();
    await renderCheckout(car());
    await advance(0);
    expect(screen.getByText(/This checkout may already have reached us/)).toBeInTheDocument();
    expect(screen.getByRole("button", { name: /^Pay / })).toBeInTheDocument();
    expect(JSON.parse(sessionStorage.getItem(checkoutKeys()[0])!).key).toBe(held);
  });
});
