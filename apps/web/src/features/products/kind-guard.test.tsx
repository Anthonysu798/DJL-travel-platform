// PM decision 39 (V11-WEB-QA.1): no traveler component branches on "hotel, or else flight". Kind-specific UI comes
// from the registries (lib/products.ts for copy, features/products/registry.ts for views), and a kind they do not
// know gets the neutral fallback. Part 1 scans apps/web/src so a new hotel-else-flight branch fails here. Part 2
// renders the screens the audit named with an unknown kind: each falls back safely, renders, and says nothing about
// flights (or shows nothing of the offer's details at all, where the page fails closed).
import { readdirSync, readFileSync, statSync } from "node:fs";
import { dirname, join, relative, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render, screen, within } from "@testing-library/react";

const api = { offer: vi.fn(), account: vi.fn(), trips: vi.fn(), paymentConfig: vi.fn(async () => ({ provider: "mock" })) };
const getSession = vi.fn();
const tripRead = vi.fn();
vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(async () => api), getSession: () => getSession() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn(), replace: vi.fn() }) }));
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { trip: (...args: unknown[]) => tripRead(...args), quote: vi.fn(), purchase: vi.fn(), cancellationQuote: vi.fn(), cancel: vi.fn() },
}));
// The checkout reads its offer through selectedOffer, which fails closed for a kind that does not match the route.
// One test swaps it for an offer of a kind the registries do not know, as a future kind enabled for routing but given
// no view module would arrive; every other test keeps the real implementation.
const offerDetail = vi.hoisted(() => ({ selectedOffer: vi.fn() }));
vi.mock("@/features/hotels/offer-detail", async (original) => {
  const real = await original<typeof import("@/features/hotels/offer-detail")>();
  offerDetail.selectedOffer.mockImplementation(real.selectedOffer);
  return { ...real, selectedOffer: offerDetail.selectedOffer };
});

import CheckoutPage from "@/app/checkout/page";
import AccountPage from "@/app/account/page";
import TripsPage from "@/app/trips/page";
import { OfferDetail } from "@/features/hotels/offer-detail";
import { TripReceipt } from "@/features/trips/trip-receipt";
import { fallbackProduct } from "@/lib/products";
import { offer, trip } from "@/test/fixtures";
import { fallbackView } from "./fallback-view";
import { viewForKind } from "./registry";

// ---------------------------------------------------------------------------------------------------------------
// Part 1: the source guard.
const src = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
/** The only modules allowed to name the hotel and flight kinds in a comparison: the registries. */
const registryModules = new Set(["lib/products.ts", "features/products/registry.ts"]);

const kindLiteral = String.raw`["'\x60](?:hotel|flight)s?["'\x60]`;
/** A comparison or switch on the hotel or flight kind (or route): the shape of a hotel-else-flight branch. */
const kindBranch = new RegExp([
  String.raw`[!=]==?\s*` + kindLiteral,                                  // kind === "hotel" ? … : …, kind !== 'hotel'
  kindLiteral + String.raw`\s*[!=]==?`,                                  // "flight" === kind
  String.raw`\bcase\s+` + kindLiteral + String.raw`\s*:`,                // switch (kind) { case "hotel": … default: … }
  String.raw`\[\s*` + kindLiteral + String.raw`[^\]]*\]\s*\.\s*includes\s*\(`, // ["hotel", …].includes(kind)
].join("|"));

function sources(dir: string): string[] {
  return readdirSync(dir).flatMap((name) => {
    const path = join(dir, name);
    if (statSync(path).isDirectory()) return name === "test" ? [] : sources(path);
    return /\.tsx?$/.test(name) && !/\.test\.tsx?$/.test(name) ? [path] : [];
  });
}

/** Comments removed, line numbers kept (a branch described in a comment is not a branch). */
function code(text: string) {
  return text.replace(/\/\*[\s\S]*?\*\//g, (block) => block.replace(/[^\n]/g, " "))
    .split("\n").map((line) => line.replace(/(^|\s)\/\/.*$/, "$1"));
}

/**
 * Every line where a branch starts. The whole comment-free file is searched, so a comparison split across a line
 * break (`kind ===` then `"flight"` on the next line) is caught too; each line is reported once.
 */
function kindBranches(files: { path: string; text: string }[]) {
  const everywhere = new RegExp(kindBranch.source, "g");
  return files.filter((file) => !registryModules.has(file.path)).flatMap((file) => {
    const lines = code(file.text);
    const text = lines.join("\n");
    const numbers = new Set([...text.matchAll(everywhere)].map((match) => text.slice(0, match.index).split("\n").length));
    return [...numbers].map((number) => `${file.path}:${number}: ${lines[number - 1].trim()}`);
  });
}

describe("no hotel-else-flight branching in apps/web/src (PM decision 39)", () => {
  const files = sources(src).map((path) => ({ path: relative(src, path), text: readFileSync(path, "utf8") }));

  it("scans the traveler source", () => {
    expect(files.length).toBeGreaterThan(50);
    for (const module of registryModules) expect(files.map((file) => file.path), module).toContain(module);
  });

  it("finds no comparison or switch on the hotel or flight kind outside the registries", () => {
    expect(kindBranches(files), "Branch on the kind through lib/products.ts or features/products/registry.ts instead").toEqual([]);
  });

  it("catches the hotel-else-flight shapes and leaves car checks, maps and comments alone (allowed and denied)", () => {
    const sample = (text: string, path = "features/sample.tsx") => kindBranches([{ path, text }]);
    for (const denied of [
      `const heading = offer.kind === "hotel" ? "Stay details" : "Flight details";`,
      `if (trip.kind === 'flight') return <FlightSegments trip={trip} />;`,
      `const isFlight = kind !== "hotel";`,
      `const isFlight = trip.kind != 'hotel';`,
      `return "hotels" === route ? hotelCopy : flightCopy;`,
      `switch (kind) { case "flight": return flightView; default: return hotelView; }`,
      `const view = ["hotel", "car"].includes(kind) ? stayView : flightView;`,
      `const label = kind === \`flights\` ? "Flights" : "Hotels";`,
      // The same comparisons split across a line break (reviewer: a line-by-line scan missed these).
      `const label = (kind: string) => kind ===\n  "flight" ? "Flight details" : "Stay details";`,
      `const isFlight = "flight"\n  === offer.kind;`,
      `const view = [\n  "hotel",\n  "car",\n].includes(kind) ? stayView : flightView;`,
    ]) expect(sample(denied), denied).toHaveLength(1);
    for (const allowed of [
      `const car = offer.kind === "car";`,
      `const inline = kind === "cars" && !retry ? carServerProblem(field, failure) : null;`,
      `const views = { hotel: hotelView, flight: flightView, car: carView };`,
      `return views[product.kind] ?? fallbackView;`,
      `// never write kind === "hotel" ? a : b here`,
      `/* kind !== "hotel" used to mean a flight */ const view = viewForKind(kind);`,
      `const href = "https://www.example.test/hotels";`,
      `const views = {\n  hotel: hotelView,\n  flight: flightView,\n};`,
      `<Listings kind="hotels"\n  query={query} />`,
    ]) expect(sample(allowed), allowed).toEqual([]);
    // A branch is reported at the line where it starts, once.
    expect(sample(`const a = 1;\nconst b = kind ===\n  "hotel" ? x : y;\nconst c = kind === "hotel" ? p : kind === "flight" ? q : r;`)).toEqual([
      `features/sample.tsx:2: const b = kind ===`,
      `features/sample.tsx:4: const c = kind === "hotel" ? p : kind === "flight" ? q : r;`,
    ]);
    // The registries are the one place a kind may be named in a comparison.
    expect(sample(`const flight = kind === "flight";`, "lib/products.ts")).toEqual([]);
    expect(sample(`const flight = kind === "flight";`, "features/products/registry.ts")).toEqual([]);
  });
});

// ---------------------------------------------------------------------------------------------------------------
// Part 2: an unknown kind renders the neutral fallback on every screen the audit named.
/** Flight wording, and the fixture's markers for details that must never render for an unknown kind. */
const flightWording = /\b(?:flights?|depart\w*|arriv\w*|return date|cabin|carriers?|airlines?|stops?|nonstop|layovers?|passengers?|itinerar\w*|segments?|boarding|airports?)\b|SHOULD-NOT-RENDER|Not a flight/i;
const cruiseOffer = () => offer("cruise", { details: { ...offer("cruise").details, startDate: "2027-05-02", endDate: "2027-05-09" } });
const cruiseTrip = () => trip("cruise", { details: { ...trip("cruise").details, startDate: "2099-05-02" } });
const textOf = (element: Element | null) => (element?.textContent ?? "").replace(/\s+/g, " ").trim();

beforeEach(() => {
  for (const mock of [api.offer, api.account, api.trips, getSession, tripRead]) mock.mockReset();
  getSession.mockResolvedValue({ alias: "qa_traveler", audience: "traveler", role: "traveler" });
  api.account.mockResolvedValue({ saved: false });
  // The account dashboard observes its sections and Radix checkboxes measure themselves; jsdom has neither.
  vi.stubGlobal("IntersectionObserver", class { observe() {} unobserve() {} disconnect() {} });
  vi.stubGlobal("ResizeObserver", class { observe() {} unobserve() {} disconnect() {} });
});
afterEach(() => { cleanup(); vi.unstubAllGlobals(); });

describe("an unknown kind falls back safely (PM decision 39)", () => {
  it("offer detail: the fallback DetailHead and DetailMain render the title, subtitle and terms, never flight UI", () => {
    const item = cruiseOffer();
    const view = viewForKind(item.kind);
    expect(view).toBe(fallbackView);
    const { DetailHead, DetailMain } = view;
    const { container } = render(<><DetailHead offer={item} /><DetailMain offer={item} /></>);
    expect(screen.getByRole("heading", { level: 1, name: "Inside Passage" })).toBeInTheDocument();
    expect(screen.getByText("Vancouver round trip")).toBeInTheDocument();
    expect(textOf(container)).toContain("Free cancellation until the deadline");
    expect(textOf(container)).not.toMatch(flightWording);
    expect(container.querySelector(".flight-segments, .carrier, .segment")).toBeNull();
  });

  it("offer detail page: an unknown-kind offer under a live route fails closed, with nothing of its details", async () => {
    for (const route of ["flights", "hotels", "cars"] as const) {
      api.offer.mockResolvedValue(cruiseOffer());
      const { container } = render(await OfferDetail({ id: "cruise-1", kind: route, query: {} }));
      expect(screen.getByRole("heading", { level: 1, name: "Option unavailable" })).toBeInTheDocument();
      // The kind check refuses it before anything renders; the traveler sees the generic unavailable notice.
      expect(screen.getByRole("alert")).not.toHaveTextContent("Inside Passage");
      expect(screen.queryByText("Inside Passage")).toBeNull();
      expect(textOf(container)).not.toMatch(flightWording);
      cleanup();
    }
  });

  it("trip receipt: the neutral product (Booking details), no kind facts, no flight UI", () => {
    const { container } = render(<TripReceipt initial={cruiseTrip()} />);
    expect(screen.getByRole("heading", { level: 1, name: "Inside Passage" })).toBeInTheDocument();
    expect(screen.getByRole("heading", { name: fallbackProduct.copy.detailsHeading })).toBeInTheDocument();
    const facts = [...container.querySelectorAll(".trip-facts dt")].map(textOf);
    expect(facts).toEqual(["Trip reference", "Supplier status"]);
    expect(textOf(container)).not.toMatch(flightWording);
    expect(container.querySelector(".flight-segments")).toBeNull();
  });

  it("trips list: the card shows the title, the neutral 'Booking' label and the receipt link, never flight wording", async () => {
    api.trips.mockResolvedValue({ items: [cruiseTrip()], nextCursor: null });
    const { container } = render(await TripsPage({ searchParams: Promise.resolve({}) }));
    const card = container.querySelector("article.trip-card")!;
    expect(card).not.toBeNull();
    expect(within(card as HTMLElement).getByRole("heading", { name: "Inside Passage" })).toBeInTheDocument();
    expect(textOf(card)).toContain(fallbackProduct.tripLabel);
    expect(within(card as HTMLElement).getByRole("link", { name: /^View trip: Inside Passage, Booking on / })).toHaveAttribute("href", `/trips/${cruiseTrip().id}`);
    expect(textOf(card)).not.toMatch(flightWording);
  });

  it("account: the booking row and the next-trip card use the neutral 'Booking' label, never flight wording", async () => {
    api.trips.mockResolvedValue({ items: [cruiseTrip()], nextCursor: null });
    const { container } = render(await AccountPage({ searchParams: Promise.resolve({}) }));
    const row = container.querySelector(".booking-row:not(.head)")!;
    expect(row).not.toBeNull();
    expect(within(row as HTMLElement).getByRole("link", { name: "Inside Passage" })).toHaveAttribute("href", `/trips/${cruiseTrip().id}`);
    expect(textOf(row.querySelector("small"))).toMatch(new RegExp(`^${fallbackProduct.tripLabel} · `));
    expect(textOf(row)).not.toMatch(flightWording);
    const next = container.querySelector("article.next-trip")!;
    expect(within(next as HTMLElement).getByRole("heading", { name: "Next trip: Inside Passage" })).toBeInTheDocument();
    expect(textOf(next)).not.toMatch(flightWording);
  });

  it("checkout page: an unknown-kind offer under a live route fails closed (no form, no summary)", async () => {
    for (const route of ["flights", "hotels", "cars"]) {
      api.offer.mockResolvedValue(cruiseOffer());
      const { container } = render(await CheckoutPage({ searchParams: Promise.resolve({ kind: route, offer: "cruise-1" }) }));
      expect(screen.getByRole("heading", { level: 1, name: "Checkout unavailable" })).toBeInTheDocument();
      expect(screen.getByRole("alert")).not.toHaveTextContent("Inside Passage");
      expect(screen.queryByText("Inside Passage")).toBeNull();
      expect(textOf(container)).not.toMatch(flightWording);
      expect(container.querySelector("aside, form")).toBeNull();
      expect(screen.queryByRole("button", { name: "Check final price" })).toBeNull();
      cleanup();
    }
  });

  it("checkout summary: an offer of a kind with no view module gets the fallback summary (no kind facts, no flight wording)", async () => {
    // A kind the routes would accept but the registries do not know (see the selectedOffer mock above).
    offerDetail.selectedOffer.mockResolvedValueOnce(cruiseOffer());
    const { container } = render(await CheckoutPage({ searchParams: Promise.resolve({ kind: "hotels", offer: "cruise-1" }) }));
    const aside = container.querySelector("aside")!;
    expect(aside).not.toBeNull();
    expect(within(aside as HTMLElement).getByRole("heading", { name: "Inside Passage" })).toBeInTheDocument();
    expect(textOf(aside)).toContain("Vancouver round trip");
    // fallbackView.SummaryFacts renders nothing: no kind facts list in the summary (the total is its own list).
    expect(aside.querySelector("dl:not(.summary-total)")).toBeNull();
    expect(textOf(aside)).not.toMatch(flightWording);
    // The form beside it keeps the neutral optional traveler field and never asks for flight details.
    expect(screen.getByRole("button", { name: "Check final price" })).toBeInTheDocument();
    expect(textOf(container.querySelector(".details-main"))).not.toMatch(flightWording);
  });
});
