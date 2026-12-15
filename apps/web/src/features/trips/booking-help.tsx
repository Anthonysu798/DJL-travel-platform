import type { Trip } from "@contract";
import { useCopy } from "#copy";
import { Car, Clock, CreditCard, Plane, Plus, ReceiptText, CalendarX } from "@/components/icons";
import topics from "../../../../../packages/i18n/booking-help.json";
import "./booking-help.css";

const icons = {
  receipt: ReceiptText,
  cancellation: CalendarX,
  pending: Clock,
  refund: CreditCard,
  checkIn: Plane,
  carReturn: Car,
} as const;
const keys = Object.keys(icons) as (keyof typeof topics)[];

// A topic explains the owner's existing receipt. It cannot change a trip.
export function receiptTopic(trip: Trip) {
  if (["cancelled", "refund_pending"].includes(trip.status) ||
      trip.details.refundStatus === "pending" || trip.refundedMinor > 0) return topics.refund;
  if (["pending", "held", "recovery_required", "cancelling", "cancellation_pending"].includes(trip.status)) {
    return topics.pending;
  }
  const byProduct = {
    flight: trip.status === "ticketed" ? topics.checkIn : topics.receipt,
    car: trip.status === "confirmed" ? topics.carReturn : topics.receipt,
    hotel: topics.receipt,
  };
  return Object.hasOwn(byProduct, trip.kind) ? byProduct[trip.kind as keyof typeof byProduct] : topics.receipt;
}

export function BookingQuestions() {
  const tx = useCopy();
  return <div className="booking-questions">
    {keys.map(key => {
      const Icon = icons[key];
      return <details key={key} id={'help-'+key}>
        <summary>
          <Icon size={21} aria-hidden />
          <span>{tx(topics[key].title)}</span>
          <Plus size={18} aria-hidden />
        </summary>
        <p>{tx(topics[key].body)}</p>
      </details>;
    })}
  </div>;
}
