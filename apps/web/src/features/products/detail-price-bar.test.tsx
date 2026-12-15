import { afterEach, beforeEach, describe, expect, it } from "vitest";
import { act, render, screen } from "@testing-library/react";
import { DetailPriceBar } from "./detail-price-bar";

type Callback = (entries: Array<Partial<IntersectionObserverEntry>>) => void;
let observed: { callback: Callback; target?: Element } | null = null;
const scope = globalThis as { IntersectionObserver?: unknown };
const original = scope.IntersectionObserver;

beforeEach(() => {
  observed = null;
  scope.IntersectionObserver = class {
    constructor(callback: Callback) { observed = { callback }; }
    observe(target: Element) { observed!.target = target; }
    disconnect() { observed = null; }
  };
});
afterEach(() => { scope.IntersectionObserver = original; });

function setup() {
  return render(<>
    <div id="price-card"><a href="/checkout?offer=x">Check final price</a></div>
    <DetailPriceBar total="USD 132.21" note="Rental total for your dates" href="/checkout?offer=x" cardId="price-card" />
  </>);
}
const bar = () => screen.getByRole("region", { name: "Price summary", hidden: true });
const report = (entry: Partial<IntersectionObserverEntry>) => act(() => observed!.callback([entry]));

describe("detail price bar", () => {
  it("starts hidden and inert, so it never flashes on the desktop layout or takes focus while hidden", () => {
    setup();
    expect(bar()).not.toHaveAttribute("data-shown");
    expect(bar()).toHaveAttribute("inert");
    expect(observed?.target).toBe(document.getElementById("price-card"));
  });

  it("shows the total and the call to action while the price card is still below the viewport", () => {
    setup();
    report({ isIntersecting: false, boundingClientRect: { top: 4000 } as DOMRectReadOnly });
    expect(bar()).toHaveAttribute("data-shown");
    expect(bar()).not.toHaveAttribute("inert");
    expect(bar()).toHaveTextContent("USD 132.21");
    expect(bar()).toHaveTextContent("Rental total for your dates");
    // Same destination as the card's link, but a name of its own: never two "Check final price" links.
    expect(screen.getByRole("link", { name: "Continue to checkout" })).toHaveAttribute("href", "/checkout?offer=x");
    expect(screen.getAllByRole("link", { name: /Check final price/ })).toHaveLength(1);
  });

  it("hides when the price card comes into view, and stays hidden once the card has been scrolled past (footer)", () => {
    setup();
    report({ isIntersecting: false, boundingClientRect: { top: 4000 } as DOMRectReadOnly });
    report({ isIntersecting: true, boundingClientRect: { top: 500 } as DOMRectReadOnly });
    expect(bar()).not.toHaveAttribute("data-shown");
    expect(bar()).toHaveAttribute("inert");
    report({ isIntersecting: false, boundingClientRect: { top: -900 } as DOMRectReadOnly });
    expect(bar()).not.toHaveAttribute("data-shown");
  });

  it("follows the card in the DOM, so focus order stays content, price card, then the bar", () => {
    const { container } = setup();
    const card = container.querySelector("#price-card")!;
    expect(card.compareDocumentPosition(bar()) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
  });
});
