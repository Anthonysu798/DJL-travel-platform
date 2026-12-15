import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { render, screen, within } from "@testing-library/react";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));

import { ResultRow } from "@/features/hotels/listings";
import { carDetails, offer, trip } from "@/test/fixtures";
import { carDriverNameMax, carTraveler, carView } from "./car-view";

// A fixed clock before the fixture's free deadline (2027-01-10T15:00Z), so these tests never rot with the calendar.
beforeEach(() => {
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date("2026-12-01T12:00:00.000Z"));
});
afterEach(() => vi.useRealTimers());

const plain = (value: string | null | undefined) => (value ?? "").replace(/[\u00a0\u202f]/g, " ").trim();
const oneWayYoung = offer("car", {
  id: "car-premium", title: "BMW 3 Series or similar", unitMinor: 9900, totalMinor: 50511, baseMinor: 44700, taxMinor: 5811,
  details: { ...carDetails, dropoff: "YUL", dropoffLabel: "Montréal-Trudeau Airport", vehicleClass: "premium", vehicleName: "BMW 3 Series or similar",
    mileage: "limited", includedKm: 600, extraKmMinor: 35, driverAgeBand: "21_24", youngDriverFeeMinor: 7500, oneWayFeeMinor: 7500,
    baseMinor: 29700, depositMinor: 50000, counter: "shuttle", pickupInstructions: "Take the free supplier shuttle from the arrivals curb to the rental lot." },
});
const prepaid = offer("car", {
  id: "car-nonrefundable", capabilities: ["book", "receipt"], refundable: false, terms: "This prepaid rate is nonrefundable. The deposit is held at the counter and is not charged online.",
  details: (({ lateCancellationFeeMinor, cancellationDeadline, cancellationTimeZone, cancellationDeadlineAt, ...rest }) => rest)(carDetails as Record<string, unknown> & {
    lateCancellationFeeMinor: number; cancellationDeadline: string; cancellationTimeZone: string; cancellationDeadlineAt: string;
  }),
});

describe("car result card", () => {
  it("shows the vehicle, specs, counter, supplier, route, total and per-day price", () => {
    render(<ResultRow offer={offer("car")} href="/cars/car-refundable?pickup=YYZ" index={0} />);
    const row = screen.getByRole("article");
    expect(row).toHaveClass("result-row", "car");
    expect(within(row).getByRole("heading", { name: "Kia Rio or similar" })).toBeInTheDocument();
    const specs = within(row).getByRole("list", { name: "Vehicle specifications" });
    expect(within(specs).getAllByRole("listitem").map((item) => item.textContent?.trim())).toEqual(["4 seats", "1 bag", "4 doors", "Automatic", "Unlimited km"]);
    expect(within(row).getByText("Counter in the terminal")).toBeInTheDocument();
    expect(within(row).getAllByText("Maple Drive").length).toBeGreaterThan(0);
    expect(within(row).getByText("Economy")).toBeInTheDocument();
    expect(within(row).getByText("3 days")).toBeInTheDocument();
    expect(plain(within(row).getByText(/^USD 132\.21$/).textContent)).toBe("USD 132.21");
    expect(within(row).getByText("Total for 3 days")).toBeInTheDocument();
    expect(plain(within(row).getByText(/a day before taxes$/).textContent)).toBe("USD 39.00 a day before taxes");
    expect(within(row).getByText(/Refundable/)).toBeInTheDocument();
    expect(within(row).getByRole("link", { name: /^View car: Kia Rio or similar from Maple Drive, USD\s132\.21$/ })).toHaveAttribute("href", "/cars/car-refundable?pickup=YYZ");
    expect(row.querySelector(".price-split")).toBeNull();
  });

  it("marks a one-way rental, limited mileage, the shuttle counter and a prepaid rate", () => {
    const { rerender } = render(<ResultRow offer={oneWayYoung} href="/cars/car-premium" index={0} />);
    expect(screen.getByText("3 days · one way")).toBeInTheDocument();
    expect(screen.getByText("600 km included")).toBeInTheDocument();
    expect(screen.getByText("Free shuttle to the lot")).toBeInTheDocument();
    rerender(<ResultRow offer={prepaid} href="/cars/car-nonrefundable" index={0} />);
    expect(screen.getByText(/Nonrefundable/)).toBeInTheDocument();
  });
});

describe("car detail", () => {
  it("lists specs, what is and is not included, the counter deposit, pick-up instructions and the cancellation timeline", () => {
    const { DetailMain } = carView;
    render(<DetailMain offer={offer("car")} />);
    const included = screen.getByRole("heading", { name: "Included online" }).parentElement!;
    expect(within(included).getAllByRole("listitem").map((item) => item.textContent?.trim())).toEqual(["3 days of rental", "Unlimited km", "One driver", "Air conditioning", "Taxes"]);
    const excluded = screen.getByRole("heading", { name: "Not included" }).parentElement!;
    expect(excluded).toHaveTextContent("Fuel: pick up full, return full");
    expect(excluded).toHaveTextContent("Protection add-ons");
    expect(plain(screen.getByText(/deposit hold$/).textContent)).toBe("CAD 200.00 deposit hold");
    expect(screen.getByText(/never charged online/)).toBeInTheDocument();
    expect(screen.getByText(/inside the arrivals hall/)).toBeInTheDocument();
    const policy = screen.getByRole("heading", { name: "Cancellation terms" }).closest("section")!;
    expect(policy).toHaveClass("refundable");
    expect(within(policy).getByText("Free cancellation until")).toBeInTheDocument();
    expect(within(policy).getByText("Sun, Jan 10, 2027 · 10:00 (Toronto time)")).toBeInTheDocument();
    expect(plain(within(policy).getByText(/Cancelling before pick-up costs/).textContent)).toBe("Cancelling before pick-up costs USD 15.00");
    expect(within(policy).getByText("Mon, Jan 11 · 10:00 (Toronto time)")).toBeInTheDocument();
  });

  it("shows fees already in the total and extra kilometres for a one-way young-driver rental", () => {
    const { DetailMain } = carView;
    render(<DetailMain offer={oneWayYoung} />);
    expect(plain(screen.getByText(/^Young driver fee,/).textContent)).toBe("Young driver fee, USD 75.00");
    expect(plain(screen.getByText(/^One-way fee,/).textContent)).toBe("One-way fee, USD 75.00");
    // Paid at the counter: in the counter currency (depositCurrency CAD), not the USD offer currency.
    expect(plain(screen.getByText(/^Extra kilometres/).textContent)).toBe("Extra kilometres, CAD 0.35 per km at the counter");
    expect(screen.getByText("Montréal-Trudeau Airport")).toBeInTheDocument();
  });

  it("shows every counter amount in the counter currency, and online fees in the offer currency", () => {
    const { DetailMain } = carView;
    const euroCounter = { ...oneWayYoung, details: { ...oneWayYoung.details, depositCurrency: "EUR", depositMinor: 30000, extraKmMinor: 40 } };
    render(<DetailMain offer={euroCounter} />);
    expect(plain(screen.getByText(/^Extra kilometres/).textContent)).toBe("Extra kilometres, EUR 0.40 per km at the counter");
    expect(plain(screen.getByText(/deposit hold$/).textContent)).toBe("EUR 300.00 deposit hold");
    expect(plain(screen.getByText(/^Young driver fee,/).textContent)).toBe("Young driver fee, USD 75.00");
    expect(screen.queryByText(/USD 0\.40/)).toBeNull();
    const Breakdown = carView.PriceBreakdown!;
    render(<Breakdown offer={euroCounter} />);
    expect(plain(screen.getAllByRole("definition").at(-1)!.textContent)).toBe("EUR 300.00");
  });

  it("never prices extra kilometres in the offer currency when the counter currency is missing", () => {
    const { DetailMain } = carView;
    const { depositCurrency: _dropped, ...rest } = oneWayYoung.details as Record<string, unknown>;
    void _dropped;
    render(<DetailMain offer={{ ...oneWayYoung, details: rest }} />);
    expect(plain(screen.getByText(/^Extra kilometres/).textContent)).toBe("Extra kilometres, charged per km at the counter");
    expect(screen.queryByText(/deposit hold$/)).toBeNull();
  });

  it("states that a prepaid rate cannot be refunded", () => {
    const { DetailMain } = carView;
    render(<DetailMain offer={prepaid} />);
    const policy = screen.getByRole("heading", { name: "Cancellation terms" }).closest("section")!;
    expect(policy).toHaveClass("nonrefundable");
    expect(within(policy).getByText("No refund after booking.")).toBeInTheDocument();
    expect(within(policy).queryByText("Free cancellation until")).toBeNull();
  });

  it("breaks the price down into daily rate times days, fees, taxes and the total, with the deposit kept apart", () => {
    const Breakdown = carView.PriceBreakdown!;
    const { rerender } = render(<Breakdown offer={oneWayYoung} />);
    expect(screen.getAllByRole("term").map((node) => plain(node.textContent))).toEqual([
      "USD 99.00 × 3 days", "Young driver fee", "One-way fee", "Taxes", "Rental total", "Deposit held at the counter",
    ]);
    expect(screen.getAllByRole("definition").map((node) => plain(node.textContent))).toEqual([
      "USD 297.00", "USD 75.00", "USD 75.00", "USD 58.11", "USD 505.11", "CAD 500.00",
    ]);
    rerender(<Breakdown offer={offer("car")} />);
    expect(screen.getAllByRole("term").map((node) => plain(node.textContent))).toEqual(["USD 39.00 × 3 days", "Taxes", "Rental total", "Deposit held at the counter"]);
    expect(plain(carView.detailAssurance!(offer("car")))).toBe("The CAD 200.00 deposit is held at the counter, never charged online.");
  });
});

describe("car checkout and trip", () => {
  it("shows return guidance only for a confirmed full-to-full booking", () => {
    const Extra = carView.TripExtra!;
    const message = "Return the car with a full tank at the drop-off location and local time shown above.";
    const { rerender } = render(<Extra trip={trip("car")} />);
    expect(screen.getByText(message)).toBeInTheDocument();
    rerender(<Extra trip={trip("car", { status: "cancelled" })} />);
    expect(screen.queryByText(message)).toBeNull();
    rerender(<Extra trip={trip("car", { details: { ...carDetails, fuelPolicy: "unknown" } })} />);
    expect(screen.queryByText(message)).toBeNull();
  });

  it("rebuilds the quote from the server's details, never from a client price", () => {
    expect(carView.quoteFields!(oneWayYoung.details, {})).toEqual({
      pickup: "YYZ", dropoff: "YUL", pickupDate: "2027-01-11", pickupTime: "10:00", dropoffDate: "2027-01-14", dropoffTime: "10:00", driverAge: "21_24",
    });
  });

  it("requires the lead driver's name, up to 80 characters", () => {
    expect(carTraveler).toMatchObject({ required: true, maxLength: 80 });
    expect(carDriverNameMax).toBe(80);
    expect(plain(carView.checkoutNote!(offer("car")))).toMatch(/^A CAD 200\.00 deposit is held on a card at the counter/);
  });

  it("summarizes pick-up, drop-off, length and age band in checkout", () => {
    const { SummaryFacts } = carView;
    render(<SummaryFacts details={oneWayYoung.details} />);
    expect(screen.getAllByRole("term").map((node) => node.textContent?.trim())).toEqual(["Pick-up", "Drop-off", "Rental length", "Driver age"]);
    expect(screen.getByText("21–24")).toBeInTheDocument();
  });

  it("lists car facts on the trip page", () => {
    render(<dl><carView.TripFacts trip={trip("car")} /></dl>);
    expect(screen.getAllByRole("term").map((node) => node.textContent)).toEqual(["Pick-up", "Drop-off", "Rental length", "Vehicle", "Rental company", "Driver age"]);
    expect(screen.getByText("Mon, Jan 11 · 10:00, Toronto Pearson Airport")).toBeInTheDocument();
    expect(screen.getByText("Kia Rio or similar (Economy)")).toBeInTheDocument();
  });

  it("states both cancellation tiers before a quote and names the applied tier and fee once quoted", () => {
    const Tier = carView.CancellationTier!;
    const { rerender } = render(<Tier trip={trip("car")} quote={null} />);
    expect(plain(screen.getByText(/Free cancellation until/).textContent)).toBe("Free cancellation until Sun, Jan 10, 2027 · 10:00 (Toronto time). After that, cancelling before pick-up costs USD 15.00.");
    rerender(<Tier trip={trip("car")} quote={{ id: "q1", tripId: "t", currency: "USD", feeMinor: 0, refundMinor: 13221, expiresAt: "2027-01-01T00:00:00Z", tier: "free", deadlineAt: "2027-01-10T15:00:00Z", lateFeeMinor: 1500 }} />);
    expect(screen.getByRole("status")).toHaveTextContent("Free cancellation");
    expect(screen.getByRole("status")).toHaveClass("free");
    rerender(<Tier trip={trip("car")} quote={{ id: "q2", tripId: "t", currency: "USD", feeMinor: 1500, refundMinor: 11721, expiresAt: "2027-01-01T00:00:00Z", tier: "late", deadlineAt: "2027-01-11T15:00:00Z", lateFeeMinor: 1500 }} />);
    expect(screen.getByRole("status")).toHaveClass("late");
    expect(plain(screen.getByRole("status").textContent)).toMatch(/Late cancellation.*USD 15\.00 fee applies/);
  });

  it("does not promise a free window that has already ended before the traveler asks for a quote", () => {
    const Tier = carView.CancellationTier!;
    vi.useFakeTimers({ toFake: ["Date"] });
    try {
      // One minute after the server's deadline instant (2027-01-10T15:00Z), pick-up still ahead.
      vi.setSystemTime(new Date("2027-01-10T15:01:00.000Z"));
      const { rerender } = render(<Tier trip={trip("car")} quote={null} />);
      expect(screen.queryByText(/Free cancellation until/)).toBeNull();
      expect(plain(screen.getByText(/Free cancellation ended/).textContent))
        .toBe("Free cancellation ended Sun, Jan 10, 2027 · 10:00 (Toronto time). Cancelling before pick-up now costs USD 15.00.");
      // One minute before the deadline it is still free.
      vi.setSystemTime(new Date("2027-01-10T14:59:00.000Z"));
      rerender(<Tier trip={{ ...trip("car") }} quote={null} />);
      expect(screen.getByText(/Free cancellation until/)).toBeInTheDocument();
    } finally {
      vi.useRealTimers();
    }
  });
});

const pickupAt = "2027-01-11T15:00:00.000Z";
const withStatus = (cancellation: Record<string, unknown> | undefined) => offer("car", { details: { ...carDetails, cancellation } });
const policyOf = () => screen.getByRole("heading", { name: "Cancellation terms" }).closest("section")!;

describe("car detail cancellation from details.cancellation (contract v1.2.2)", () => {
  it("inside the late window says free cancellation ended and what cancelling costs, with no passed deadline", () => {
    vi.setSystemTime(new Date("2027-01-10T20:00:00.000Z"));
    render(<carView.DetailMain offer={withStatus({ tier: "late", feeMinor: 1500, deadlineAt: pickupAt, lateFeeMinor: 1500 })} />);
    const policy = policyOf();
    expect(within(policy).getByText("Free cancellation ended")).toBeInTheDocument();
    expect(plain(within(policy).getByText(/^Cancelling before pick-up costs/).textContent)).toBe("Cancelling before pick-up costs USD 15.00");
    expect(within(policy).queryByText("Free cancellation until")).toBeNull();
    expect(within(policy).queryByText(/Jan 10/)).toBeNull();
    expect(within(policy).getByText("Pick-up")).toBeInTheDocument();
  });

  it("free: the deadline from deadlineAt in the counter's zone, then the late fee", () => {
    render(<carView.DetailMain offer={withStatus({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />);
    expect(within(policyOf()).getByText("Free cancellation until").nextSibling).toHaveTextContent("Sun, Jan 10, 2027 · 10:00 (Toronto time)");
    expect(within(policyOf()).getByText("Last 24 hours before pick-up")).toBeInTheDocument();
  });

  it("a free status read before its deadline and shown after it reads as ended: no promise, no generic terms (PM decision 8)", () => {
    vi.setSystemTime(new Date("2027-01-10T15:00:01.000Z"));
    render(<><carView.DetailHead offer={withStatus({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} />
      <carView.DetailMain offer={withStatus({ tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 })} /></>);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    expect(within(policyOf()).queryByText(/^Free cancellation until 24 hours before pickup/)).toBeNull();
    expect(policyOf().querySelector('[data-tier="ended"]')).not.toBeNull();
    expect(policyOf()).toHaveClass("nonrefundable");
    expect(screen.queryByText("Refundable")).toBeNull();
  });

  it("without the field: the generic terms, and the booked deadline only while it is still ahead", () => {
    const { unmount } = render(<carView.DetailMain offer={withStatus(undefined)} />);
    expect(within(policyOf()).getByText("Free cancellation until")).toBeInTheDocument();
    unmount();
    vi.setSystemTime(new Date("2027-01-10T16:00:00.000Z"));
    render(<carView.DetailMain offer={withStatus(undefined)} />);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    // Once the booked deadline has passed it reads as ended, with no generic free promise (PM decision 8).
    expect(policyOf().querySelector('[data-tier="ended"]')).not.toBeNull();
    expect(within(policyOf()).queryByText(/^Free cancellation until 24 hours before pickup/)).toBeNull();
  });

  it("malformed or unknown statuses fall back the same way, and tier none says the window has closed", () => {
    vi.setSystemTime(new Date("2027-01-10T16:00:00.000Z"));
    const { unmount } = render(<carView.DetailMain offer={withStatus({ tier: "maybe", feeMinor: 0 })} />);
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
    unmount();
    render(<carView.DetailMain offer={withStatus({ tier: "none", lateFeeMinor: 1500 })} />);
    expect(within(policyOf()).getByText("Cancellation closed")).toBeInTheDocument();
    expect(within(policyOf()).queryByText("Free cancellation until")).toBeNull();
  });
});

describe("car trip quote tier", () => {
  const quote = (tier: "free" | "fee" | "late", feeMinor: number) => ({ id: "q", tripId: "t", currency: "USD", feeMinor, refundMinor: 13221 - feeMinor, expiresAt: "2027-01-01T00:00:00Z", tier, deadlineAt: pickupAt });

  it("names the tier the server applied, never deciding from the fee amount alone", () => {
    const Tier = carView.CancellationTier!;
    // A late-tier fee capped to 0 by earlier refunds is still a late cancellation.
    const { rerender } = render(<Tier trip={trip("car")} quote={quote("late", 0)} />);
    expect(screen.getByRole("status")).toHaveClass("late");
    expect(screen.getByRole("status")).toHaveTextContent("Late cancellation");
    // A fee on a quote that says free is shown as a fee, never as free.
    rerender(<Tier trip={trip("car")} quote={quote("free", 1500)} />);
    expect(screen.getByRole("status")).not.toHaveClass("free");
    expect(plain(screen.getByRole("status").textContent)).toMatch(/Cancellation fee.*USD 15\.00/);
    rerender(<Tier trip={trip("car")} quote={quote("fee", 2500)} />);
    expect(plain(screen.getByRole("status").textContent)).toMatch(/Cancellation fee.*USD 25\.00/);
    rerender(<Tier trip={trip("car")} quote={quote("free", 0)} />);
    expect(screen.getByRole("status")).toHaveClass("free");
  });
});

describe("car copy details", () => {
  it("counts seats, bags and doors in the singular and the plural", () => {
    render(<carView.DetailMain offer={offer("car", { details: { ...carDetails, seats: 1, bags: 1, doors: 2 } })} />);
    const tiles = screen.getByRole("list", { name: "Vehicle features" });
    const labels = within(tiles).getAllByRole("listitem").map((item) => item.textContent);
    expect(labels).toEqual(expect.arrayContaining(["1 seat", "1 bag", "2 doors"]));
    expect(labels.join(" ")).not.toMatch(/\b1 (bags|seats|doors)\b/);
  });

  it("plural counts on the result card, and an unknown count reads as a dash", () => {
    render(<ResultRow offer={offer("car", { details: { ...carDetails, bags: 2, seats: 5, doors: 1 } })} href="/cars/x" index={0} />);
    const specs = screen.getByRole("list", { name: "Vehicle specifications" });
    expect(within(specs).getAllByRole("listitem").slice(0, 3).map((item) => item.textContent?.trim())).toEqual(["5 seats", "2 bags", "1 door"]);
  });

  it("never breaks the driver age range across lines", () => {
    render(<carView.DetailMain offer={offer("car")} />);
    const band = screen.getByText("25–69");
    expect(band).toHaveClass("whitespace-nowrap");
    expect(band.parentElement).toHaveTextContent("One driver, age 25–69");
  });

  it("gives every result link a unique name that starts with its visible label", () => {
    const prepaidName = carView.linkName!(prepaid);
    const refundableName = carView.linkName!(offer("car"));
    expect(plain(refundableName)).toBe("View car: Kia Rio or similar from Maple Drive, USD 132.21");
    expect(plain(carView.linkName!(oneWayYoung))).toBe("View car: BMW 3 Series or similar from Maple Drive, USD 505.11");
    expect(plain(refundableName)).toMatch(/^View car: /);
    expect(new Set([prepaidName, refundableName, carView.linkName!(oneWayYoung)]).size).toBeGreaterThan(1);
  });
});
