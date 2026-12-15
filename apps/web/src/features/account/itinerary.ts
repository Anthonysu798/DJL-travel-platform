import type { RentalReservation, Trip } from "@contract";
import { dateOnly, money, text } from "@/lib/format";
import { productForKind } from "@/lib/products";
import { refundStatusLabel, tripLinkName, tripStatusLabel } from "@/features/trips/trip-status";
import { routePhoto } from "@/features/journey/route-board";

// Only the summary goes to the interactive dashboard. The receipt stays on the trip route.
export function itinerary(trips: Trip[], rentals: RentalReservation[], today: string) {
  const bookings = trips.map((trip) => {
    const date = text(trip.details, "startDate").slice(0, 10);
    const to = text(trip.details, "destination");
    const from = text(trip.details, "origin");
    const refund = text(trip.details, "refundStatus");
    const photo = text(trip.details, "origin") && to ? routePhoto(to) : text(trip.details, "photoPath");
    return {
      id: trip.id,
      title: from && to ? from + " → " + to + " · " + trip.title : trip.title,
      kind: trip.kind,
      product: productForKind(trip.kind).tripLabel,
      date,
      end: text(trip.details, "endDate").slice(0, 10) || date,
      photo: photo.startsWith("/images/") ? photo : "",
      linkName: tripLinkName(trip),
      href: "/trips/" + encodeURIComponent(trip.id),
      status: trip.status as string,
      label: [tripStatusLabel(trip.status), refund ? refundStatusLabel(refund) : ""].filter(Boolean).join(" · "),
      amount: money(trip.totalMinor, trip.currency),
    };
  });
  for (const r of rentals) {
    bookings.push({
      id: r.id,
      title: r.vehicle,
      product: "Car rental",
      kind: "car",
      date: r.pickupDate,
      end: r.dropoffDate,
      photo: "/images/journey/drive.webp",
      linkName: "View rental: " + r.vehicle + " · " + dateOnly(r.pickupDate),
      href: "/trips?rental=" + encodeURIComponent(r.id),
      status: r.status,
      label: r.status.replaceAll("_", " ").replace(/^./, (s) => s.toUpperCase()),
      amount: money(r.totalMinor, r.currency),
    });
  }
  const refunds = new Map<string, number>();
  for (const t of trips)
    if (t.refundedMinor) refunds.set(t.currency, (refunds.get(t.currency) || 0) + t.refundedMinor);
  const rows = bookings
    .map((b) => {
      const confirmed = ["confirmed", "ticketed"].includes(b.status);
      const closed = ["cancelled", "failed", "declined"].includes(b.status);
      return { ...b, confirmed, closed, upcoming: confirmed && b.date >= today };
    })
    .sort(
      (a, b) =>
        Number(b.upcoming) - Number(a.upcoming) ||
        (a.upcoming ? a.date.localeCompare(b.date) : b.date.localeCompare(a.date)),
    );
  return { rows, refunds: Array.from(refunds, ([currency, n]) => money(n, currency)) };
}
export type Booking = ReturnType<typeof itinerary>["rows"][number];
