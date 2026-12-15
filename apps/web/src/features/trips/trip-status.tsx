import { useCopy } from "#copy";
import type { Trip } from "@contract";
import { Badge } from "@/components/ui/badge";
import { humanDate, text } from "@/lib/format";
import { productForKind } from "@/lib/products";

/** Shown for any status this build does not know. Raw machine values are never printed. */
export const unknownStatus = "Unknown status";

const tripLabels: Record<string, string> = {
  pending: "Pending confirmation",
  held: "Under review",
  confirmed: "Confirmed",
  ticketed: "Ticketed",
  cancelled: "Cancelled",
  cancelling: "Cancellation pending",
  cancellation_pending: "Cancellation pending",
  refund_pending: "Refund pending",
  recovery_required: "Action needed",
  failed: "Booking failed",
  declined: "Declined",
};

// Trip.paymentStatus (contract PaymentStatus).
const paymentLabels: Record<string, string> = {
  not_started: "Not charged yet",
  authorized: "Payment authorized",
  captured: "Payment captured",
  voided: "Authorization released",
  refunded: "Refunded",
  declined: "Payment declined",
};

// Trip.supplierStatus (contract SupplierStatus).
const supplierLabels: Record<string, string> = {
  not_started: "Not yet sent to the supplier",
  unknown: "Waiting for the supplier to confirm",
  accepted: "Confirmed by the supplier",
  unavailable: "Not available from the supplier",
  cancelled: "Cancelled with the supplier",
};

// Trip.details.refundStatus.
const refundLabels: Record<string, string> = {
  pending: "Refund pending",
  settled: "Refunded",
  rejected: "Refund not approved",
};

const lookup = (labels: Record<string, string>, value: unknown) =>
  typeof value === "string" && Object.hasOwn(labels, value) ? labels[value] : unknownStatus;

export const tripStatusLabel = (value: unknown) => lookup(tripLabels, value);
export const paymentStatusLabel = (value: unknown) => lookup(paymentLabels, value);
export const supplierStatusLabel = (value: unknown) => lookup(supplierLabels, value);
export const refundStatusLabel = (value: unknown) => lookup(refundLabels, value);

/** The accessible name of a trip's "View trip" link: what the trip is, when, and its reference, so each link is unique. */
export function tripLinkName(trip: Trip) {
  const product = productForKind(trip.kind);
  const day = humanDate(text(trip.details, "startDate"));
  return `View trip: ${[trip.title, [product.tripLabel, day].filter(Boolean).join(" on "), `reference ${trip.id.slice(0, 8)}`].join(", ")}`;
}

export function TripStatus({ trip }: {trip: Trip}) {
  const tx=useCopy();
  const refund = text(trip.details, "refundStatus");
  const pending = productForKind(trip.kind).copy.pendingStatus;
  const status = trip.status === "pending" && pending ? pending : tripStatusLabel(trip.status);
  return <div className="flex flex-wrap items-center gap-2">
    <Badge className="status" data-status={trip.status}>{tx(status)}</Badge>
    {refund && <Badge className="status" data-status={refund}>{tx(refundStatusLabel(refund))}</Badge>}
  </div>;
}
