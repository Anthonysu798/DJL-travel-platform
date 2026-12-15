import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

import { ResultRow } from "@/features/hotels/listings";
import { TripStatus } from "@/features/trips/trip-status";
import { offer, trip } from "@/test/fixtures";
import { carView } from "./car-view";
import { fallbackView } from "./fallback-view";
import { flightView } from "./flight-view";
import { hotelView } from "./hotel-view";
import { CostBreakdown, offerTotal } from "./offer-parts";
import { viewForKind } from "./registry";

const plain = (value: string | null | undefined) => (value ?? "").replace(/[\u00a0\u202f]/g, " ");

// A fixed clock before every fixture deadline, so nothing here depends on today's date.
beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date("2026-12-01T12:00:00.000Z"));
});
afterEach(() => vi.useRealTimers());

describe("viewForKind", () => {
  it("maps each live kind to its own view and everything else to the neutral fallback", () => {
    expect(viewForKind("hotel")).toBe(hotelView);
    expect(viewForKind("flight")).toBe(flightView);
    expect(viewForKind("car")).toBe(carView);
    for (const kind of ["cruise", "", undefined]) {
      expect(viewForKind(kind)).toBe(fallbackView);
      expect(viewForKind(kind)).not.toBe(flightView);
    }
  });
});

describe("ResultRow", () => {
  it("renders a hotel with its photo, stay total, nightly price and View room", () => {
    render(<ResultRow offer={offer("hotel")} href="/hotels/hotel-refundable" index={0} />);
    const row = screen.getByRole("article");
    expect(within(row).getByRole("heading", { name: "Harbour House" })).toBeInTheDocument();
    expect(within(row).getByRole("img", { name: "Interior of Harbour House" })).toHaveAttribute("srcset", expect.stringContaining("harbourfront-480.webp 480w"));
    expect(plain(within(row).getByText(/^USD 303\.00$/).textContent)).toBe("USD 303.00");
    expect(within(row).getByText("Total for 2 nights")).toBeInTheDocument();
    expect(plain(within(row).getByText(/per night$/).textContent)).toBe("USD 145.50 per night");
    expect(plain(within(row).getByText(/Pay at property/).textContent)).toBe("Pay now USD 291.00Pay at property USD 12.00");
    expect(within(row).getByRole("link", { name: /^View room: King room at Harbour House, USD\s303\.00$/ })).toHaveAttribute("href", "/hotels/hotel-refundable");
    expect(row).not.toHaveClass("flight");
  });

  it("renders a flight with its carrier, segments and View flight", () => {
    render(<ResultRow offer={offer("flight")} href="/flights/flight-overnight" index={1} />);
    const row = screen.getByRole("article");
    expect(row).toHaveClass("result-row", "flight");
    expect(within(row).getByRole("heading", { name: "Island Connector" })).toBeInTheDocument();
    expect(within(row).getByText("Next day (+1)")).toBeInTheDocument();
    expect(within(row).getByText("Total fare with taxes")).toBeInTheDocument();
    expect(row.querySelector(".result-price .price")).toHaveTextContent(/^USD 291\.00$/);
    expect(within(row).getByRole("link", { name: /^View flight: Island Connector, Toronto to Belize City, departs Sat, Mar 13 · 22:30, Economy, USD\s291\.00$/ })).toBeInTheDocument();
    expect(within(row).queryByRole("img")).toBeNull();
  });

  it.each(["cruise"] as const)("renders a %s offer with the neutral fallback, never flight UI", (kind) => {
    const { container } = render(<ResultRow offer={offer(kind)} href={`/x/${kind}`} index={2} />);
    const row = screen.getByRole("article");
    expect(row).toHaveClass("no-media");
    expect(row).not.toHaveClass("flight");
    expect(container.querySelector(".flight-segments, .carrier, .result-media")).toBeNull();
    expect(screen.queryByText("SHOULD-NOT-RENDER")).toBeNull();
    expect(screen.queryByRole("link", { name: /^View flight/ })).toBeNull();
    expect(within(row).getByRole("link", { name: /^View details: Inside Passage, USD\s291\.00$/ })).toBeInTheDocument();
    expect(within(row).getByRole("heading", { name: offer(kind).title })).toBeInTheDocument();
  });

  it("labels an amount due later only for kinds that define one", () => {
    render(<ResultRow offer={offer("cruise", { propertyFeeMinor: 1500 })} href="/x/cruise" index={0} />);
    const row = screen.getByRole("article");
    expect(within(row).queryByText(/Pay at property/)).toBeNull();
    expect(row.querySelector(".price-split")).toBeNull();
  });

  it("renders a car with its own view and never flight UI", () => {
    const { container } = render(<ResultRow offer={offer("car")} href="/cars/car-refundable" index={0} />);
    const row = screen.getByRole("article");
    expect(row).toHaveClass("result-row", "car");
    expect(screen.getByRole("link", { name: /^View car: Kia Rio or similar from Maple Drive/ })).toHaveAttribute("href", "/cars/car-refundable");
    expect(container.querySelector(".flight-segments, .carrier")).toBeNull();
    expect(screen.queryByText("SHOULD-NOT-RENDER")).toBeNull();
  });
});

describe("CostBreakdown", () => {
  it("shows the hotel's nightly rate, pay-later split and stay total", () => {
    render(<CostBreakdown offer={offer("hotel")} />);
    const terms = screen.getAllByRole("term").map((node) => node.textContent);
    expect(terms).toEqual(["Nightly rate with taxes", "Room subtotal", "Taxes", "Pay now", "Pay at property", "Stay total"]);
    expect(plain(screen.getByText("Stay total").nextSibling?.textContent)).toBe("USD 303.00");
  });

  it("shows a flight's fare lines without hotel rows", () => {
    render(<CostBreakdown offer={offer("flight")} />);
    expect(screen.getAllByRole("term").map((node) => node.textContent)).toEqual(["Fare subtotal", "Taxes", "Flight total"]);
  });

  it("uses neutral labels for unknown kinds", () => {
    render(<CostBreakdown offer={offer("cruise", { propertyFeeMinor: 500 })} />);
    expect(screen.getAllByRole("term").map((node) => node.textContent)).toEqual(["Subtotal", "Taxes", "Total"]);
  });

  it("totals the stay when the offer has one, else the online total", () => {
    expect(offerTotal(offer("hotel"))).toBe(30300);
    expect(offerTotal(offer("flight"))).toBe(29100);
  });
});

describe("TripStatus", () => {
  it("labels a pending flight as awaiting its ticket and other kinds generically", () => {
    const { rerender } = render(<TripStatus trip={trip("flight", { status: "pending" })} />);
    expect(screen.getByText("Pending ticket issuance")).toBeInTheDocument();
    rerender(<TripStatus trip={trip("hotel", { status: "pending" })} />);
    expect(screen.getByText("Pending confirmation")).toBeInTheDocument();
    rerender(<TripStatus trip={trip("cruise", { status: "pending" })} />);
    expect(screen.getByText("Pending confirmation")).toBeInTheDocument();
  });
});

describe("trip facts", () => {
  it("lists hotel stay facts and flight passengers, and nothing kind-specific for unknown kinds", () => {
    const { container, rerender } = render(<dl><hotelView.TripFacts trip={trip("hotel")} /></dl>);
    expect(screen.getAllByRole("term").map((node) => node.textContent)).toEqual(["Check-in", "Check-out", "Room", "Guests"]);
    expect(screen.getByText("Check-in").nextSibling?.textContent).toBe("Sat, Feb 6, 2027");
    expect(container.textContent).not.toMatch(/\d{4}-\d{2}-\d{2}/);
    rerender(<dl><flightView.TripFacts trip={trip("flight")} /></dl>);
    expect(screen.getAllByRole("term").map((node) => node.textContent)).toEqual(["Passengers"]);
    rerender(<dl><fallbackView.TripFacts trip={trip("cruise")} /></dl>);
    expect(container.querySelector("dt")).toBeNull();
  });
});

describe("hotel trip dates", () => {
  it("shows check-in and check-out as human dates with the property's local times, never ISO", () => {
    const stay = trip("hotel", { details: { ...trip("hotel").details, localCheckInTime: "15:00", localCheckOutTime: "11:00" } });
    const { container } = render(<dl><hotelView.TripFacts trip={stay} /></dl>);
    expect(screen.getByText("Check-in").nextSibling?.textContent).toBe("Sat, Feb 6, 2027 · 15:00");
    expect(screen.getByText("Check-out").nextSibling?.textContent).toBe("Mon, Feb 8, 2027 · 11:00");
    expect(container.textContent).not.toMatch(/\d{4}-\d{2}-\d{2}/);
  });
});

describe("result link names", () => {
  it("are unique per result and start with the visible label", () => {
    const rooms = [offer("hotel"), offer("hotel", { id: "hotel-2", details: { ...offer("hotel").details, room: "Queen room" } })];
    const flights = [offer("flight"), offer("flight", { id: "f2", totalMinor: 51000 })];
    const names = [...rooms.map((item) => hotelView.linkName!(item)), ...flights.map((item) => flightView.linkName!(item))];
    expect(new Set(names).size).toBe(names.length);
    expect(names.slice(0, 2).every((name) => name.startsWith("View room: "))).toBe(true);
    expect(names.slice(2).every((name) => name.startsWith("View flight: "))).toBe(true);
  });
});

const hotelWith = (cancellation: Record<string, unknown> | undefined, extra: Record<string, unknown> = {}) => offer("hotel", {
  details: { ...offer("hotel").details, timeZone: "America/Belize", cancellationTimeZone: "America/Belize", cancellationDeadline: "2027-02-05T17:00:00",
    cancellationDeadlineAt: "2027-02-05T23:00:00.000Z", localCheckInTime: "15:00", cancellation, ...extra },
});
const hotelPolicy = () => screen.getByRole("heading", { name: "Cancellation terms" }).closest("section")!;

describe("hotel detail cancellation (contract v1.2.2)", () => {
  it("fee tier: the deadline in the property's zone, 24-hour, and the fee with its currency code", () => {
    render(<hotelView.DetailMain offer={hotelWith({ tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" })} />);
    const step = within(hotelPolicy()).getByText("Cancellation deadline").nextSibling!;
    expect(plain(step.textContent)).toBe("Fri, Feb 5, 2027 · 17:00 (Belize time). Cancelling before then costs USD 25.00");
  });

  it("free tier says free cancellation until the deadline", () => {
    render(<hotelView.DetailMain offer={hotelWith({ tier: "free", feeMinor: 0, deadlineAt: "2027-02-05T23:00:00.000Z" })} />);
    expect(within(hotelPolicy()).getByText("Free cancellation until").nextSibling).toHaveTextContent("Fri, Feb 5, 2027 · 17:00 (Belize time)");
  });

  it("after the deadline: no deadline step ahead from a stale status or from the booked terms; it reads as passed, and none says it closed", () => {
    vi.setSystemTime(new Date("2027-02-06T00:00:00.000Z"));
    const { unmount } = render(<hotelView.DetailMain offer={hotelWith({ tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" })} />);
    expect(within(hotelPolicy()).queryByText("Cancellation deadline")).toBeNull();
    expect(plain(hotelPolicy().querySelector('[data-tier="ended"]')?.textContent))
      .toBe("The cancellation deadline passed at Fri, Feb 5, 2027 · 17:00 (Belize time). Get a fresh quote to see the current terms.");
    unmount();
    const second = render(<hotelView.DetailMain offer={hotelWith(undefined)} />);
    expect(within(hotelPolicy()).queryByText("Cancellation deadline")).toBeNull();
    expect(within(hotelPolicy()).queryByText("Cancellation closed")).toBeNull();
    second.unmount();
    render(<hotelView.DetailMain offer={hotelWith({ tier: "none" })} />);
    expect(within(hotelPolicy()).getByText("Cancellation closed")).toBeInTheDocument();
  });

  it("without the field and before the deadline: the booked deadline, named by place", () => {
    render(<hotelView.DetailMain offer={hotelWith(undefined)} />);
    expect(within(hotelPolicy()).getByText("Cancellation deadline").nextSibling).toHaveTextContent("Fri, Feb 5, 2027 · 17:00 (Belize time)");
  });

  it("a nonrefundable rate says so", () => {
    render(<hotelView.DetailMain offer={offer("hotel", { capabilities: ["book"] })} />);
    expect(within(hotelPolicy()).getByText("No refund after booking")).toBeInTheDocument();
  });
});

describe("flight cancellation policy", () => {
  const flightWith = (cancellation?: Record<string, unknown>) => offer("flight", {
    details: { ...offer("flight").details, cancellationDeadline: "2027-03-13T20:30:00", cancellationTimeZone: "America/Toronto", cancellationDeadlineAt: "2027-03-14T00:30:00.000Z", cancellation },
  });
  it("words the tier with the deadline by place, and drops a passed deadline", () => {
    const { unmount } = render(<flightView.DetailMain offer={flightWith({ tier: "fee", feeMinor: 7500, deadlineAt: "2027-03-14T00:30:00.000Z" })} />);
    expect(plain(document.querySelector(".policy .cancel-tier")?.textContent)).toBe("Cancelling costs USD 75.00 until Sat, Mar 13, 2027 · 19:30 (Toronto time).");
    unmount();
    vi.setSystemTime(new Date("2027-03-14T01:00:00.000Z"));
    render(<flightView.DetailMain offer={flightWith()} />);
    // A passed deadline is never stated as ahead: it reads as passed (PM decisions 8 and 17 wording).
    expect(document.querySelector(".policy .cancel-tier")).toHaveAttribute("data-tier", "ended");
    expect(plain(document.querySelector(".policy .cancel-tier")?.textContent)).toMatch(/^The cancellation deadline passed at Sat, Mar 13, 2027 · 19:30 \(Toronto time\)\./);
    expect(document.querySelector(".policy")?.textContent).not.toMatch(/Deadline:|until Sat, Mar 13/);
  });
});

describe("result card tier line", () => {
  it("shows only the exceptions: a late window or a closed one, never a free deadline", () => {
    const car = (cancellation: Record<string, unknown>) => offer("car", { details: { ...offer("car").details, cancellation } });
    const { unmount } = render(<ResultRow offer={car({ tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" })} href="/cars/x" index={0} />);
    expect(plain(screen.getByRole("article").querySelector(".cancel-tier")?.textContent)).toBe("Free cancellation ended. Cancelling before pick-up costs USD 15.00.");
    unmount();
    render(<ResultRow offer={car({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} href="/cars/x" index={0} />);
    expect(screen.getByRole("article").querySelector(".cancel-tier")).toBeNull();
  });
});
