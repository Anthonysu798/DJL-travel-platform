// Synthetic offers and trips for component tests. Values mirror the mock adapter's shapes.
import type { Offer, Trip } from "@contract";

type Kind = Offer["kind"] | "car" | "cruise";

/** CarDetails as GET /v1/cars returns them for car-refundable, YYZ 2027-01-11 10:00 to 2027-01-14 10:00. */
export const carDetails: Record<string, unknown> = {
  pickup: "YYZ", dropoff: "YYZ", pickupLabel: "Toronto Pearson Airport", dropoffLabel: "Toronto Pearson Airport",
  pickupLocal: "2027-01-11T10:00:00", dropoffLocal: "2027-01-14T10:00:00", pickupZone: "America/Toronto", dropoffZone: "America/Toronto",
  startDate: "2027-01-11", endDate: "2027-01-14", rentalDays: 3, vehicleClass: "economy", vehicleName: "Kia Rio or similar",
  seats: 4, bags: 1, doors: 4, transmission: "automatic", fuelPolicy: "full_to_full", airConditioning: true,
  mileage: "unlimited", includedKm: null, extraKmMinor: 0, counter: "in_terminal", supplier: "Maple Drive", supplierCode: "maple_drive",
  driverAgeBand: "25_69", drivers: 1, depositMinor: 20000, depositCurrency: "CAD", youngDriverFeeMinor: 0, oneWayFeeMinor: 0,
  baseMinor: 11700, taxMinor: 1521, feeMinor: 0, lateCancellationFeeMinor: 1500,
  pickupInstructions: "The rental counter is inside the arrivals hall. Bring the lead driver's licence and a card for the deposit.",
  cancellationDeadline: "2027-01-10T10:00:00", cancellationTimeZone: "America/Toronto", cancellationDeadlineAt: "2027-01-10T15:00:00.000Z",
  segments: [{ origin: "SHOULD-NOT-RENDER" }],
};

export function offer(kind: Kind, overrides: Partial<Offer> = {}): Offer {
  const base = {
    hotel: {
      id: "hotel-refundable", title: "Harbour House", subtitle: "Belize City, Belize", unitMinor: 14550, propertyFeeMinor: 1200,
      details: { nights: 2, stayTotalMinor: 30300, room: "King room", checkIn: "2027-02-06", checkOut: "2027-02-08", guests: 2, rating: 4.6, category: "waterfront", destination: "Belize City", photoPath: "/images/stays/harbourfront.webp" },
    },
    flight: {
      id: "flight-overnight", title: "Island Connector", subtitle: "Toronto to Belize City", unitMinor: 43850, propertyFeeMinor: 0,
      details: { carrier: "Island Connector", cabin: "Economy", baggage: "1 carry-on", origin: "YYZ", destination: "BZE", passengers: 2,
        segments: [{ origin: "YYZ", destination: "BZE", originLabel: "Toronto", destinationLabel: "Belize City", departureLocal: "2027-03-13T22:30:00", arrivalLocal: "2027-03-14T06:15:00", durationMinutes: 465, stops: 1, dayOffset: 1 }] },
    },
    car: {
      id: "car-refundable", title: "Kia Rio or similar", subtitle: "Maple Drive · Toronto Pearson Airport", unitMinor: 3900, propertyFeeMinor: 0,
      totalMinor: 13221, baseMinor: 11700, taxMinor: 1521, refundable: true,
      terms: "Free cancellation until 24 hours before pickup. After that, cancelling before pickup costs $15.00. The deposit is held at the counter and is not charged online.",
      capabilities: ["book", "receipt", "cancel", "refund"],
      details: carDetails,
    },
    cruise: {
      id: "cruise-1", title: "Inside Passage", subtitle: "Vancouver round trip", unitMinor: 90000, propertyFeeMinor: 0,
      details: { carrier: "Not a flight", segments: [{ origin: "SHOULD-NOT-RENDER" }] },
    },
  }[kind];
  return {
    kind: kind as Offer["kind"], currency: "USD", totalMinor: 29100, baseMinor: 26000, taxMinor: 3100,
    terms: "Free cancellation until the deadline, then a USD 25.00 fee.", capabilities: ["book", "cancel", "receipt"],
    ...base, ...overrides,
  };
}

export function trip(kind: Kind, overrides: Partial<Trip> = {}): Trip {
  const source = offer(kind);
  return {
    id: "6f1c2a7e-1111-4222-8333-944455556666", kind: kind as Trip["kind"], title: source.title, status: "confirmed",
    supplierStatus: "accepted", paymentStatus: "captured", riskStatus: "allow", currency: "USD", totalMinor: 29100,
    refundedMinor: 0, version: 1, terms: source.terms, details: { ...source.details, capabilities: ["cancel"] }, ...overrides,
  };
}
