// PM decisions 18 and 19. The result card's cancellation wording is a client component that reads the device clock
// on every render, so a card shown again from the router cache after the free (or fee) deadline says the window has
// ended, with no Refundable chip and no generic terms. Before the deadline the server render and the client's first
// render are the same markup (no hydration warning, no layout shift).
import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, cleanup, render, screen, within } from "@testing-library/react";
import { renderToString } from "react-dom/server";
import { hydrateRoot } from "react-dom/client";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

import type { Offer } from "@contract";
import { ResultRow } from "@/features/hotels/listings";
import { RateChips } from "@/features/hotels/rate-chips";
import { carDetails, offer } from "@/test/fixtures";
import { scrollTriggerIntervals } from "@/test/scroll-trigger-guard";
import { ResultTerms } from "./result-terms";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[  ]/g, " ").replace(/\s+/g, " ").trim();
const deadlineAt = "2027-01-10T15:00:00.000Z";
const deadline = Date.parse(deadlineAt);
const free = { tier: "free", feeMinor: 0, deadlineAt, lateFeeMinor: 1500 };
const fee = { tier: "fee", feeMinor: 2500, deadlineAt };
const late = { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z", lateFeeMinor: 1500 };
const car = (cancellation?: object, extra: Record<string, unknown> = {}) =>
  offer("car", { details: { ...carDetails, ...extra, ...(cancellation ? { cancellation } : {}) } });
const hotel = (cancellation?: object, extra: Record<string, unknown> = {}) =>
  offer("hotel", { details: { ...offer("hotel").details, timeZone: "America/Belize", ...extra, ...(cancellation ? { cancellation } : {}) } });
const genericCar = /^Free cancellation until 24 hours before pickup/;
const genericHotel = "Free cancellation until the deadline, then a USD 25.00 fee.";
const tierLine = () => document.querySelector(".cancel-tier");
const genericLine = () => document.querySelector(".result-terms");

/** Mount the card's wording (as a result list would), at the given device time. */
function card(item: Offer, at: number) {
  vi.setSystemTime(at);
  return render(<div data-testid="card"><RateChips offer={item} showFee={false} /><ResultTerms offer={item} /></div>);
}

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(deadline - 60_000);
});
afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

describe("ResultTerms is a client component (PM decision 18)", () => {
  it("declares 'use client', and the server ResultRow renders it rather than the generic terms itself", () => {
    const source = readFileSync(resolve(process.cwd(), "src/features/products/result-terms.tsx"), "utf8");
    expect(source.trimStart().startsWith('"use client";')).toBe(true);
    const listings = readFileSync(resolve(process.cwd(), "src/features/hotels/listings.tsx"), "utf8");
    expect(listings).toContain("<ResultTerms offer={offer} />");
    expect(listings).not.toMatch(/className="result-terms"/);
    expect(listings).not.toMatch(/<OfferTermsLine/);
  });
});

describe("free tier: before, at and after the deadline", () => {
  it("1 ms before the deadline shows the generic terms and the chip, with no tier line", () => {
    card(car(free), deadline - 1);
    expect(within(screen.getByTestId("card")).getByText(genericCar)).toHaveClass("result-terms");
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    expect(tierLine()).toBeNull();
  });

  it("remounted at the deadline exactly (a card shown again from the router cache) reads 'Free cancellation has ended.' with no chip and no generic terms", () => {
    const item = car(free);
    const first = card(item, deadline - 60_000);
    expect(genericLine()).not.toBeNull();
    first.unmount();
    // Same data read before the deadline, shown again after it: View car, the deadline passes, Back.
    card(item, deadline);
    expect(plain(tierLine()?.textContent)).toBe("Free cancellation has ended.");
    expect(tierLine()).toHaveAttribute("data-tier", "ended");
    expect(genericLine()).toBeNull();
    expect(screen.queryByText(genericCar)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
    // No date and no fee are computed in the browser.
    expect(tierLine()?.textContent).not.toMatch(/Jan|USD|CAD|\d/);
  });

  it("a re-render (no remount) after the deadline switches too; no timer of its own switches it earlier", async () => {
    const item = car(free);
    const { rerender } = render(<ResultTerms offer={item} />);
    await act(async () => { await vi.advanceTimersByTimeAsync(120_000); });
    expect(genericLine()).not.toBeNull();
    expect(tierLine()).toBeNull();
    rerender(<ResultTerms offer={{ ...item }} />);
    expect(plain(tierLine()?.textContent)).toBe("Free cancellation has ended.");
    expect(genericLine()).toBeNull();
  });

  it("inside the full result row after the deadline: ended line, no chip, no generic terms", () => {
    vi.setSystemTime(deadline + 1);
    render(<ResultRow offer={car(free)} href="/cars/x" index={0} />);
    const row = screen.getByRole("article");
    expect(plain(row.querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation has ended.");
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
  });
});

describe("fee tier (PM decision 19 copy)", () => {
  it("before the deadline keeps the generic terms and no tier line; after it reads 'The cancellation deadline has passed.', never 'Free cancellation has ended.'", () => {
    const item = hotel(fee);
    const first = card(item, deadline - 1);
    expect(screen.getByText(genericHotel)).toHaveClass("result-terms");
    expect(tierLine()).toBeNull();
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    first.unmount();
    card(item, deadline);
    expect(plain(tierLine()?.textContent)).toBe("The cancellation deadline has passed.");
    expect(tierLine()).toHaveAttribute("data-tier", "ended");
    expect(screen.queryByText(genericHotel)).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
    expect(screen.queryByText(/Free cancellation has ended/)).toBeNull();
  });
});

describe("late and none tiers are unchanged", () => {
  it("late: the tier line alone, before and after its own deadline passes, never the generic terms", () => {
    const first = card(car(late), deadline + 60_000);
    expect(plain(tierLine()?.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    expect(tierLine()).toHaveAttribute("data-tier", "late");
    expect(genericLine()).toBeNull();
    expect(screen.queryByText("Refundable")).toBeNull();
    first.unmount();
    // A late tier whose pick-up has passed says nothing more, and still no generic promise.
    card(car(late), Date.parse(late.deadlineAt) + 1);
    expect(tierLine()).toBeNull();
    expect(genericLine()).toBeNull();
  });

  it("none on a refundable rate: the closed line alone; none on a nonrefundable rate: nothing (its chip says it)", () => {
    const first = card(car({ tier: "none" }), deadline - 60_000);
    expect(tierLine()).toHaveAttribute("data-tier", "none");
    expect(plain(tierLine()?.textContent)).toBe("The cancellation deadline has passed. This booking cannot be refunded.");
    expect(genericLine()).toBeNull();
    first.unmount();
    card(offer("hotel", { capabilities: ["book"], details: { ...offer("hotel").details, cancellation: { tier: "none" } } }), deadline);
    expect(tierLine()).toBeNull();
    expect(genericLine()).toBeNull();
    expect(screen.getByText("Nonrefundable")).toBeInTheDocument();
  });
});

describe("tier none whose deadlineAt has passed (PM decision 26): no refund promise and no date, before or after it", () => {
  // The server sends no deadlineAt with tier none (contract); a status that carries one anyway must read the same on
  // both sides of it. Mobile's car card reads "The cancellation deadline has passed." for a refundable rate here and
  // "Prepaid, nonrefundable" for a prepaid one; the web keeps its existing lines, which say the same and promise nothing.
  const noneWithDeadline = { tier: "none", deadlineAt, lateFeeMinor: 1500 };
  const prepaid = (kind: "car" | "hotel" | "flight") => {
    const base = offer(kind);
    return offer(kind, {
      capabilities: ["book", "receipt"],
      ...(kind === "car" ? { refundable: false } : {}),
      details: { ...base.details, cancellation: noneWithDeadline },
    });
  };
  const noPromise = () => {
    const text = plain(screen.getByTestId("card").textContent);
    expect(text).not.toMatch(/Free cancellation/i);
    expect(text).not.toMatch(/until/i);
    expect(screen.queryByText("Refundable")).toBeNull();
    expect(genericLine()).toBeNull();
    // No date, time or amount on a result card.
    expect(tierLine()?.textContent ?? "").not.toMatch(/Jan|2027|USD|\d/);
    return text;
  };

  it("refundable car rate: 'The cancellation deadline has passed. This booking cannot be refunded.' 1 ms before and after deadlineAt", () => {
    const item = car(noneWithDeadline);
    const seen: string[] = [];
    for (const at of [deadline - 1, deadline, deadline + 60_000]) {
      const view = card(item, at);
      expect(tierLine()).toHaveAttribute("data-tier", "none");
      expect(plain(tierLine()?.textContent)).toBe("The cancellation deadline has passed. This booking cannot be refunded.");
      seen.push(noPromise());
      view.unmount();
    }
    expect(new Set(seen).size).toBe(1);
  });

  for (const kind of ["car", "hotel", "flight"] as const) {
    it(`prepaid ${kind} rate: only the Nonrefundable chip, no tier line and no generic terms, before and after deadlineAt`, () => {
      const item = prepaid(kind);
      for (const at of [deadline - 1, deadline + 1]) {
        const view = card(item, at);
        expect(tierLine()).toBeNull();
        expect(screen.getByText("Nonrefundable")).toBeInTheDocument();
        expect(plain(screen.getByTestId("card").textContent)).toBe("Nonrefundable");
        noPromise();
        view.unmount();
      }
    });
  }

  it("inside the full car result row after deadlineAt: prepaid shows the chip alone, refundable the closed line; neither shows a date or a refund promise", () => {
    vi.setSystemTime(deadline + 60_000);
    const first = render(<ResultRow offer={prepaid("car")} href="/cars/x" index={0} />);
    let row = screen.getByRole("article");
    expect(within(row).getByText("Nonrefundable")).toBeInTheDocument();
    expect(row.querySelector(".cancel-tier")).toBeNull();
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
    expect(plain(row.textContent)).not.toMatch(/Free cancellation|cancellation deadline|cannot be refunded/);
    first.unmount();
    render(<ResultRow offer={car(noneWithDeadline)} href="/cars/x" index={0} />);
    row = screen.getByRole("article");
    expect(plain(row.querySelector(".cancel-tier")?.textContent)).toBe("The cancellation deadline has passed. This booking cannot be refunded.");
    expect(row.querySelector(".result-terms")).toBeNull();
    expect(within(row).queryByText("Refundable")).toBeNull();
    expect(plain(row.textContent)).not.toMatch(/Free cancellation/);
  });

  it("a free tier whose deadline passed still reads 'Free cancellation has ended.' (control: tier none does not borrow it)", () => {
    card(car(free), deadline + 1);
    expect(plain(tierLine()?.textContent)).toBe("Free cancellation has ended.");
  });
});

describe("no status: the older cancellationDeadlineAt (PM decision 19)", () => {
  it("a car without details.cancellation keeps the generic terms until the deadline, then reads 'Free cancellation has ended.'", () => {
    const item = car();
    const first = card(item, deadline - 1);
    expect(screen.getByText(genericCar)).toBeInTheDocument();
    expect(tierLine()).toBeNull();
    expect(screen.getByText("Refundable")).toBeInTheDocument();
    first.unmount();
    card(item, deadline);
    expect(screen.queryByText(genericCar)).toBeNull();
    expect(plain(tierLine()?.textContent)).toBe("Free cancellation has ended.");
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("a hotel without a status reads 'The cancellation deadline has passed.' once its older deadline passes", () => {
    const item = hotel(undefined, { cancellationDeadlineAt: deadlineAt });
    const first = card(item, deadline - 1);
    expect(screen.getByText(genericHotel)).toBeInTheDocument();
    first.unmount();
    card(item, deadline + 1);
    expect(screen.queryByText(genericHotel)).toBeNull();
    expect(plain(tierLine()?.textContent)).toBe("The cancellation deadline has passed.");
  });

  it("an offer with neither a status nor an older deadline keeps the generic terms (PM decision 2)", () => {
    card(hotel(), deadline + 365 * 24 * 3600_000);
    expect(screen.getByText(genericHotel)).toBeInTheDocument();
    expect(tierLine()).toBeNull();
  });
});

describe("hydration: the server render before the deadline matches the client's first render", () => {
  async function hydrate(item: Offer, at: number, clientAt = at) {
    vi.setSystemTime(at);
    const tree = <div data-testid="card"><RateChips offer={item} showFee={false} /><ResultTerms offer={item} /></div>;
    const html = renderToString(tree);
    const container = document.createElement("div");
    container.innerHTML = html;
    document.body.appendChild(container);
    // The server's markup as the DOM serializes it (a no-break space reads back as &nbsp;), before React touches it.
    const served = container.innerHTML;
    vi.setSystemTime(clientAt);
    const recoverable = vi.fn();
    const errors = vi.spyOn(console, "error").mockImplementation(() => {});
    let root: ReturnType<typeof hydrateRoot> | undefined;
    await act(async () => { root = hydrateRoot(container, tree, { onRecoverableError: recoverable }); });
    const after = container.innerHTML;
    const logged = errors.mock.calls.map((call) => String(call[0]));
    errors.mockRestore();
    act(() => root?.unmount());
    container.remove();
    return { html, served, after, recoverable, logged };
  }

  for (const [name, item] of [["free car", car(free)], ["fee hotel", hotel(fee)], ["late car", car(late)], ["no-status car", car()]] as const) {
    it(`${name}: identical markup and no hydration error`, async () => {
      const { served, after, recoverable, logged } = await hydrate(item, deadline - 60_000);
      expect(recoverable).not.toHaveBeenCalled();
      expect(logged.filter((line) => /hydrat|did not match|mismatch/i.test(line))).toEqual([]);
      expect(after).toBe(served);
    });
  }

  it("control: the harness does catch a real mismatch (server before the deadline, device after it), and the client wins", async () => {
    const { after, recoverable, logged } = await hydrate(car(free), deadline - 1, deadline);
    expect(recoverable.mock.calls.length + logged.filter((line) => /hydrat|did not match|mismatch/i.test(line)).length).toBeGreaterThan(0);
    expect(after).toContain("Free cancellation has ended.");
    expect(after).not.toContain("result-terms");
  });

  it("the server's markup before the deadline carries the generic terms and no tier line (no layout shift for free cards)", async () => {
    const { html } = await hydrate(car(free), deadline - 60_000);
    expect(html).toContain('class="result-terms"');
    expect(html).not.toContain("cancel-tier");
  });
});

describe("test hygiene (PM decision 27)", () => {
  it("rendering ResultRow here starts no ScrollTrigger interval (the motion module is mocked), so nothing can fire after teardown", () => {
    vi.setSystemTime(deadline + 1);
    render(<ResultRow offer={car(free)} href="/cars/x" index={0} />);
    expect(scrollTriggerIntervals()).toBe(0);
  });
});
