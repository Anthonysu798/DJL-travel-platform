// Regression guard for traveler-facing text: a time zone is always named by place ("Toronto time"), never as
// an IANA id such as "(America/Toronto)" or as "(UTC)", and times use the 24-hour clock.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { cleanup, render } from "@testing-library/react";
import type { ReactNode } from "react";

vi.mock("@/lib/server-http", () => ({ serverClient: vi.fn(), getSession: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ push: vi.fn(), refresh: vi.fn() }) }));
// PM decision 27: the real motion module starts a ScrollTrigger interval that outlives jsdom; use the pass-through.
vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));
vi.mock("@/lib/http", async (original) => ({
  ...(await original<typeof import("@/lib/http")>()),
  client: { trip: vi.fn(), cancellationQuote: vi.fn(), cancel: vi.fn() },
}));

import type { Offer, Trip } from "@contract";
import { ResultRow } from "@/features/hotels/listings";
import { TripReceipt } from "@/features/trips/trip-receipt";
import { carDetails, offer, trip } from "@/test/fixtures";
import { carView } from "./car-view";
import { flightView } from "./flight-view";
import { hotelView } from "./hotel-view";

const ianaInParens = /\([A-Z][a-z]+\/[A-Za-z_]+\)/;
const bareIana = /\b(America|Europe|Asia|Africa|Australia|Pacific|Atlantic)\/[A-Z][A-Za-z_]+/;

function expectPlaceNamedZones(node: ReactNode) {
  render(<>{node}</>);
  const text = document.body.textContent ?? "";
  expect(text).not.toMatch(ianaInParens);
  expect(text).not.toMatch(bareIana);
  expect(text).not.toContain("(UTC)");
  expect(text).not.toMatch(/\d(:\d{2})? ?[ap]\.m\./);
  cleanup();
}

const hotelZones = { timeZone: "America/Belize", cancellationTimeZone: "America/Belize", cancellationDeadline: "2027-02-05T17:00:00", cancellationDeadlineAt: "2027-02-05T23:00:00.000Z", localCheckInTime: "15:00", localCheckOutTime: "11:00" };
const flightZones = {
  cancellationDeadline: "2027-03-13T20:30:00", cancellationTimeZone: "America/Toronto", cancellationDeadlineAt: "2027-03-14T01:30:00.000Z",
  segments: [{ origin: "YYZ", destination: "BZE", originLabel: "Toronto", destinationLabel: "Belize City", departureLocal: "2027-03-13T22:30:00", arrivalLocal: "2027-03-14T06:15:00",
    departureTimeZone: "America/Toronto", arrivalTimeZone: "America/Belize", durationMinutes: 465, stops: 1, dayOffset: 1 }],
};
const withDetails = <T extends Offer | Trip>(item: T, details: Record<string, unknown>): T => ({ ...item, details: { ...item.details, ...details } });

const offers: Offer[] = [
  offer("car"),
  withDetails(offer("car"), { cancellation: { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" } }),
  withDetails(offer("car"), { cancellationTimeZone: undefined, pickupZone: undefined }),
  withDetails(offer("hotel"), hotelZones),
  withDetails(offer("hotel"), { ...hotelZones, cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" } }),
  withDetails(offer("flight"), flightZones),
];
const trips: Trip[] = [
  trip("car", { totalMinor: 13221 }),
  withDetails(trip("car"), { cancellation: { tier: "free", feeMinor: 0, deadlineAt: "2027-01-10T15:00:00.000Z", lateFeeMinor: 1500 } }),
  withDetails(trip("car"), { cancellation: { tier: "late", feeMinor: 1500, deadlineAt: "2027-01-11T15:00:00.000Z" } }),
  withDetails(trip("hotel"), { ...hotelZones, cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" } }),
  withDetails(trip("hotel"), { cancellation: { tier: "fee", feeMinor: 2500, deadlineAt: "2027-02-05T23:00:00.000Z" } }),
  withDetails(trip("flight"), { ...flightZones, cancellation: { tier: "free", feeMinor: 0, deadlineAt: "2027-03-14T01:30:00.000Z" } }),
];

beforeEach(() => vi.useFakeTimers({ toFake: ["Date"], shouldAdvanceTime: true }));
afterEach(() => vi.useRealTimers());

describe("traveler text names time zones by place", () => {
  for (const at of ["2026-12-01T12:00:00Z", "2027-01-10T20:00:00Z", "2027-03-20T12:00:00Z"]) {
    it(`detail pages and result cards (${at})`, () => {
      vi.setSystemTime(new Date(at));
      for (const item of offers) {
        const view = item.kind === "car" ? carView : item.kind === "hotel" ? hotelView : flightView;
        const { DetailHead, DetailGallery, DetailMain, SummaryFacts, PriceBreakdown } = view;
        expectPlaceNamedZones(<>
          <DetailHead offer={item} />
          {DetailGallery && <DetailGallery offer={item} />}
          <DetailMain offer={item} />
          <SummaryFacts details={item.details} />
          {PriceBreakdown && <PriceBreakdown offer={item} />}
          <ResultRow offer={item} href="/x" index={0} />
        </>);
      }
    });

    it(`trip receipts and car tier lines (${at})`, () => {
      vi.setSystemTime(new Date(at));
      for (const item of trips) expectPlaceNamedZones(<TripReceipt initial={item} />);
      const Tier = carView.CancellationTier!;
      expectPlaceNamedZones(<Tier trip={trip("car")} quote={null} />);
      expectPlaceNamedZones(<Tier trip={withDetails(trip("car"), { cancellationTimeZone: undefined, pickupZone: undefined })} quote={null} />);
    });
  }

  it("the regex catches the old wording (guard against a vacuous test)", () => {
    expect("Free until Sun, Jan 10 · 10:00 (America/Toronto)").toMatch(ianaInParens);
    expect("Quote valid until Dec 7, 2026, 4:28 p.m. (UTC)").toContain("(UTC)");
    expect({ ...carDetails }.pickupZone).toBe("America/Toronto");
  });
});
