// PM decisions 1 and 2 (wave after contract v1.2.2). A detail page or checkout left open past a free deadline
// stops promising it at that instant, with no reload; while the server's tier is late or none, the generic
// terms sentence and the Refundable chip are not shown before purchase; without a status they are.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, render, screen, within } from "@testing-library/react";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

import { ResultRow } from "@/features/hotels/listings";
import { RateChips } from "@/features/hotels/rate-chips";
import { carDetails, offer } from "@/test/fixtures";
import { carView } from "./car-view";
import { flightView } from "./flight-view";
import { hotelView } from "./hotel-view";
import { LiveTermsLine } from "./live-terms";
import { maxTimerDelay } from "@/lib/use-deadline";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[  ]/g, " ").replace(/\s+/g, " ").trim();
const deadlineAt = "2027-01-10T15:00:00.000Z";
const deadline = Date.parse(deadlineAt);
const free = { tier: "free", feeMinor: 0, deadlineAt, lateFeeMinor: 1500 };
const late = { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 };
const car = (cancellation?: object, extra: Record<string, unknown> = {}) =>
  offer("car", { details: { ...carDetails, ...extra, ...(cancellation ? { cancellation } : {}) } });
const genericCarTerms = /^Free cancellation until 24 hours before pickup/;
const policyOf = () => screen.getByRole("heading", { name: "Cancellation terms" }).closest("section")!;
const ended = "Free cancellation ended at Sun, Jan 10, 2027 · 10:00 (Toronto time).";
const fresh = "Get a fresh quote to see the current terms.";
const advance = (ms: number) => act(async () => { await vi.advanceTimersByTimeAsync(ms); });

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(deadline - 60_000);
});
afterEach(() => vi.useRealTimers());

describe("car detail timeline left open past the free deadline (decision 1)", () => {
  it("drops the dated free step exactly at deadlineAt, not 1 ms before, and words it as ended", async () => {
    render(<carView.DetailMain offer={car(free)} />);
    expect(within(policyOf()).getByText("Free cancellation until").nextSibling).toHaveTextContent("Sun, Jan 10, 2027 · 10:00 (Toronto time)");
    await advance(59_999);
    expect(within(policyOf()).getByText("Free cancellation until")).toBeInTheDocument();
    expect(within(policyOf()).queryByText(ended)).toBeNull();
    await advance(1);
    const policy = policyOf();
    expect(within(policy).queryByText("Free cancellation until")).toBeNull();
    expect(within(policy).queryByText("Last 24 hours before pick-up")).toBeNull();
    const step = policy.querySelector('[data-tier="ended"]')!;
    expect(plain(step.textContent)).toBe(`${ended} ${fresh}`);
    expect(plain(policy.textContent)).not.toMatch(/Free cancellation until (Sun|Mon|Sat)/);
    // No fee is computed in the browser: the ended step names no amount.
    expect(plain(step.textContent)).not.toMatch(/USD|CAD/);
    // Pick-up is still the last step. Ended counts as late (PM decision 8): the generic free promise is gone.
    expect(within(policy).getByText("Pick-up")).toBeInTheDocument();
    expect(within(policy).queryByText(genericCarTerms)).toBeNull();
    expect(policy).toHaveClass("nonrefundable");
  });

  it("does the same from the older field when the offer has no status", async () => {
    render(<carView.DetailMain offer={car()} />);
    await advance(60_000);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    expect(plain(policyOf().querySelector('[data-tier="ended"]')?.textContent)).toBe(`${ended} ${fresh}`);
  });

  it("a status read before the deadline and shown after it reads as ended at once, with no chip and no generic terms (PM decision 8)", async () => {
    vi.setSystemTime(deadline);
    render(<><carView.DetailHead offer={car(free)} /><carView.DetailMain offer={car(free)} /></>);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    expect(plain(policyOf().querySelector('[data-tier="ended"]')?.textContent)).toBe(`${ended} ${fresh}`);
    expect(within(policyOf()).queryByText(genericCarTerms)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("a deadline more than 2^31-1 ms away still switches when it is reached", async () => {
    vi.setSystemTime(deadline - 30 * 24 * 3600_000);
    render(<carView.DetailMain offer={car(free)} />);
    await advance(maxTimerDelay);
    expect(within(policyOf()).getByText("Free cancellation until")).toBeInTheDocument();
    await advance(deadline - Date.now() - 1);
    expect(within(policyOf()).getByText("Free cancellation until")).toBeInTheDocument();
    await advance(1);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    expect(policyOf().querySelector('[data-tier="ended"]')).not.toBeNull();
  });

  it("clears its timer when the page unmounts", async () => {
    const { unmount } = render(<carView.DetailMain offer={car(free)} />);
    expect(vi.getTimerCount()).toBeGreaterThan(0);
    unmount();
    expect(vi.getTimerCount()).toBe(0);
  });

  it("follows a daylight-saving change in the counter's zone", async () => {
    // Toronto springs forward at 02:00 on Sun, Mar 14, 2027; 07:00Z is 03:00 EDT.
    const dstAt = "2027-03-14T07:00:00.000Z";
    vi.setSystemTime(Date.parse(dstAt) - 1000);
    render(<carView.DetailMain offer={car({ tier: "free", feeMinor: 0, deadlineAt: dstAt, lateFeeMinor: 1500 })} />);
    expect(within(policyOf()).getByText("Free cancellation until").nextSibling).toHaveTextContent("Sun, Mar 14, 2027 · 03:00 (Toronto time)");
    await advance(1000);
    expect(plain(policyOf().querySelector('[data-tier="ended"]')?.textContent))
      .toBe(`Free cancellation ended at Sun, Mar 14, 2027 · 03:00 (Toronto time). ${fresh}`);
  });
});

describe("hotel detail and checkout summary left open (decision 1)", () => {
  it("a hotel fee deadline that passes says it passed, never that free cancellation ended", async () => {
    const hotel = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize",
      cancellation: { tier: "fee", feeMinor: 2500, deadlineAt } } });
    render(<hotelView.DetailMain offer={hotel} />);
    expect(within(policyOf()).getByText("Cancellation deadline")).toBeInTheDocument();
    await advance(60_000);
    expect(within(policyOf()).queryByText("Cancellation deadline")).toBeNull();
    expect(plain(policyOf().querySelector('[data-tier="ended"]')?.textContent))
      .toBe(`The cancellation deadline passed at Sun, Jan 10, 2027 · 09:00 (Belize time). ${fresh}`);
  });

  it("the checkout summary tier line switches at the deadline", async () => {
    render(<LiveTermsLine offer={car(free)} className="mt-4" />);
    const line = () => document.querySelector(".cancel-tier")!;
    expect(line()).toHaveAttribute("data-tier", "free");
    await advance(59_999);
    expect(line()).toHaveAttribute("data-tier", "free");
    await advance(1);
    expect(line()).toHaveAttribute("data-tier", "ended");
    expect(plain(line().textContent)).toBe(`${ended} ${fresh}`);
  });

  it("the flight policy line switches too", async () => {
    const flight = offer("flight", { details: { ...offer("flight").details, cancellationTimeZone: "America/Toronto",
      cancellation: { tier: "fee", feeMinor: 7500, deadlineAt } } });
    render(<flightView.DetailMain offer={flight} />);
    expect(document.querySelector(".policy .cancel-tier")).toHaveAttribute("data-tier", "fee");
    await advance(60_000);
    expect(document.querySelector(".policy .cancel-tier")).toHaveAttribute("data-tier", "ended");
  });
});

describe("late or none tier hides the generic terms and the Refundable chip before purchase (decision 2)", () => {
  it("result card: late shows the tier line alone, with no generic terms and no Refundable chip", () => {
    vi.setSystemTime(deadline + 60_000);
    render(<ResultRow offer={car(late)} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(plain(row.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(within(row).queryByText(genericCarTerms)).toBeNull();
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
  });

  it("result card: none on a refundable rate shows the closed line alone", () => {
    render(<ResultRow offer={car({ tier: "none" })} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(row.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "none");
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
  });

  it("result card: free or absent status keeps the generic terms and the Refundable chip", () => {
    for (const status of [free, undefined]) {
      const { unmount } = render(<ResultRow offer={car(status)} href="/cars/x" index={0} />);
      const row = screen.getByRole("article");
      expect(within(row).getByText(genericCarTerms)).toBeInTheDocument();
      expect(within(row).getByText("Refundable")).toBeInTheDocument();
      unmount();
    }
  });

  it("car detail: late shows the tier step alone, with no generic terms and no Refundable chip in the head", () => {
    vi.setSystemTime(deadline + 60_000);
    render(<><carView.DetailHead offer={car(late)} /><carView.DetailMain offer={car(late)} /></>);
    const policy = policyOf();
    expect(within(policy).getByText("Free cancellation ended")).toBeInTheDocument();
    expect(within(policy).queryByText(genericCarTerms)).toBeNull();
    expect(policy).toHaveClass("nonrefundable");
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("car detail: none hides them too; absent status shows them", () => {
    const { unmount } = render(<><carView.DetailHead offer={car({ tier: "none" })} /><carView.DetailMain offer={car({ tier: "none" })} /></>);
    expect(within(policyOf()).getByText("Cancellation closed")).toBeInTheDocument();
    expect(within(policyOf()).queryByText(genericCarTerms)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
    unmount();
    render(<><carView.DetailHead offer={car()} /><carView.DetailMain offer={car()} /></>);
    expect(within(policyOf()).getByText(genericCarTerms)).toBeInTheDocument();
    expect(screen.getByText("Refundable")).toBeInTheDocument();
  });

  it("hotel and flight policy: late or none hides the generic terms; a nonrefundable rate keeps its Nonrefundable chip", () => {
    const hotel = (cancellation?: object) => offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize", ...(cancellation ? { cancellation } : {}) } });
    const generic = "Free cancellation until the deadline, then a USD 25.00 fee.";
    const first = render(<hotelView.DetailMain offer={hotel({ tier: "none" })} />);
    expect(within(policyOf()).queryByText(generic)).toBeNull();
    first.unmount();
    const second = render(<hotelView.DetailMain offer={hotel()} />);
    expect(within(policyOf()).getByText(generic)).toBeInTheDocument();
    second.unmount();
    const flight = offer("flight", { details: { ...offer("flight").details, cancellation: { tier: "late", feeMinor: 7500, deadlineAt: "2027-03-14T00:30:00.000Z" } } });
    const third = render(<flightView.DetailMain offer={flight} />);
    expect(screen.queryByText(generic)).toBeNull();
    expect(document.querySelector(".policy .cancel-tier")).toHaveAttribute("data-tier", "late");
    third.unmount();
    render(<RateChips offer={offer("hotel", { capabilities: ["book"], details: { ...offer("hotel").details, cancellation: { tier: "none" } } })} />);
    expect(screen.getByText("Nonrefundable")).toBeInTheDocument();
  });
});

describe("ended counts as late on an open page (PM decision 8)", () => {
  it("car detail: the Refundable chip, the generic terms and the refundable look go exactly at the deadline", async () => {
    render(<><carView.DetailHead offer={car(free)} /><carView.DetailMain offer={car(free)} /></>);
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    expect(within(policyOf()).getByText(genericCarTerms)).toBeInTheDocument();
    expect(policyOf()).toHaveClass("refundable");
    await advance(59_999);
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    await advance(1);
    expect(screen.queryByText("Refundable")).toBeNull();
    expect(within(policyOf()).queryByText(genericCarTerms)).toBeNull();
    expect(policyOf()).toHaveClass("nonrefundable");
  });

  it("hotel and flight detail: the same once a fee deadline passes", async () => {
    const hotel = offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize", cancellation: { tier: "fee", feeMinor: 2500, deadlineAt } } });
    const generic = "Free cancellation until the deadline, then a USD 25.00 fee.";
    const first = render(<><hotelView.DetailHead offer={hotel} /><hotelView.DetailMain offer={hotel} /></>);
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    expect(within(policyOf()).getByText(generic)).toBeInTheDocument();
    await advance(60_000);
    expect(screen.queryByText("Refundable")).toBeNull();
    expect(within(policyOf()).queryByText(generic)).toBeNull();
    first.unmount();
    vi.setSystemTime(deadline - 60_000);
    const flight = offer("flight", { details: { ...offer("flight").details, cancellationTimeZone: "America/Toronto", cancellation: { tier: "fee", feeMinor: 7500, deadlineAt } } });
    render(<><flightView.DetailHead offer={flight} /><flightView.DetailMain offer={flight} /></>);
    expect(within(policyOf()).getByText(generic)).toBeInTheDocument();
    await advance(60_000);
    expect(within(policyOf()).queryByText(generic)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("result card after the deadline reads 'Free cancellation has ended', never the generic free promise", () => {
    vi.setSystemTime(deadline);
    render(<ResultRow offer={car(free)} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(plain(row.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation has ended.");
    expect(row.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "ended");
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
    // No date and no fee computed in the browser.
    expect(row.querySelector(".cancel-tier")?.textContent).not.toMatch(/Jan|USD|CAD/);
  });

  it("result card 1 ms before the deadline still shows the generic terms and the chip, and no ended line", () => {
    vi.setSystemTime(deadline - 1);
    render(<ResultRow offer={car(free)} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(row.querySelector(".cancel-tier")).toBeNull();
    expect(within(row).getByText(genericCarTerms)).toBeInTheDocument();
    expect(within(row).getByText("Refundable")).toBeInTheDocument();
  });

  it("a result list holds no deadline timer, but any re-render after the deadline uses the ended wording", async () => {
    const item = car(free);
    const { rerender } = render(<ResultRow offer={item} href="/cars/x" index={0} />);
    await advance(120_000);
    // No timer of its own: the card is unchanged until something re-renders it.
    expect(screen.getByRole("article").querySelector(".cancel-tier")).toBeNull();
    rerender(<ResultRow offer={{ ...item }} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(plain(row.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation has ended.");
    expect(within(row).queryByText(genericCarTerms)).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
  });
});

describe("sleep and resume (PM decision 10)", () => {
  const hide = (hidden: boolean) => Object.defineProperty(document, "visibilityState", { configurable: true, get: () => hidden ? "hidden" : "visible" });
  afterEach(() => { delete (document as { visibilityState?: unknown }).visibilityState; });

  it("a hidden tab resumed after the deadline shows ended at once, without waiting for the timer", async () => {
    render(<><carView.DetailHead offer={car(free)} /><carView.DetailMain offer={car(free)} /></>);
    hide(true);
    // The device sleeps past the deadline: the clock jumps but the pending timer has not fired.
    vi.setSystemTime(deadline + 5 * 60_000);
    expect(within(policyOf()).getByText("Free cancellation until")).toBeInTheDocument();
    hide(false);
    await act(async () => { document.dispatchEvent(new Event("visibilitychange")); });
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    expect(policyOf().querySelector('[data-tier="ended"]')).not.toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("focus and pageshow re-check too", async () => {
    for (const fire of [() => window.dispatchEvent(new Event("focus")), () => window.dispatchEvent(new Event("pageshow"))]) {
      vi.setSystemTime(deadline - 60_000);
      const { unmount } = render(<LiveTermsLine offer={car(free)} />);
      vi.setSystemTime(deadline + 1);
      expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "free");
      await act(async () => { fire(); });
      expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "ended");
      unmount();
    }
  });

  it("a resume before the deadline changes nothing", async () => {
    render(<LiveTermsLine offer={car(free)} />);
    vi.setSystemTime(deadline - 1);
    await act(async () => { document.dispatchEvent(new Event("visibilitychange")); });
    expect(document.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "free");
  });

  it("the detail timeline sits in a polite live region, so the ended step is announced", async () => {
    render(<carView.DetailMain offer={car(free)} />);
    const region = policyOf().querySelector("[aria-live]")!;
    expect(region).toHaveAttribute("aria-live", "polite");
    expect(region.querySelector("ol.timeline")).not.toBeNull();
    await advance(60_000);
    expect(region.querySelector('[data-tier="ended"]')).not.toBeNull();
    // Flight and fallback policy panels too.
    const flight = offer("flight", { details: { ...offer("flight").details, cancellationTimeZone: "America/Toronto", cancellation: { tier: "fee", feeMinor: 7500, deadlineAt: "2027-01-12T15:00:00.000Z" } } });
    const panel = render(<flightView.DetailMain offer={flight} />);
    expect(panel.container.querySelector(".policy [aria-live='polite'] .cancel-tier")).not.toBeNull();
  });
});

// Reviewer regression: a nonrefundable flight (live fixture flight-direct, status tier none) hid its generic terms
// (decision 2) and its tier line, leaving the "Cancellation terms" panel with its heading alone.
describe("nonrefundable flight policy with status none (reviewer)", () => {
  const nonrefundable = (cancellation?: object) => offer("flight", {
    capabilities: ["book", "receipt"], terms: "This rate is nonrefundable.",
    details: { ...offer("flight").details, ...(cancellation ? { cancellation } : {}) },
  });

  it("states that there is no refund instead of an empty panel, with no generic terms", () => {
    render(<flightView.DetailMain offer={nonrefundable({ tier: "none" })} />);
    const policy = policyOf();
    expect(within(policy).queryByText("This rate is nonrefundable.")).toBeNull();
    expect(policy.querySelector(".cancel-tier")).toHaveAttribute("data-tier", "none");
    expect(plain(policy.querySelector(".cancel-tier")?.textContent)).toBe("No refund after booking.");
    expect(policy).toHaveClass("nonrefundable");
  });

  it("without a status (older server) keeps the generic terms alone, with no duplicate line", () => {
    render(<flightView.DetailMain offer={nonrefundable()} />);
    const policy = policyOf();
    expect(within(policy).getByText("This rate is nonrefundable.")).toBeInTheDocument();
    expect(policy.querySelector(".cancel-tier")).toBeNull();
  });
});
