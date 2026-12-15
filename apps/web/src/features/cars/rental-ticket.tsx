import { useCopy } from "#copy";
import { CalendarDays, MapPin, Car, ChevronDown, ReceiptText, UserRound } from "@/components/icons";
import { humanDate, money } from "@/lib/format";
import type { RentalReservation } from "@contract";
import type { ReactNode } from "react";
import { Vehicle } from "./vehicle";

// Only draw a chart when all fee rows explain the exact quote in the same currency.
export function costParts(rental: RentalReservation) {
  const digits =
    new Intl.NumberFormat("en-CA", { style: "currency", currency: rental.currency }).resolvedOptions()
      .maximumFractionDigits ?? 2;
  const rows = rental.terms.flatMap((term) => {
    const m = /^(.+?)\s+(?:·\s+)?([A-Z]{3})\s+(\d+(?:\.\d+)?)$/.exec(term);
    if (!m || m[2] !== rental.currency) return [];
    return [{ term, label: m[1], amount: Math.round(Number(m[3]) * 10 ** digits) }];
  });
  return rows.length > 1 &&
    rental.totalMinor > 0 &&
    rows.reduce((total, r) => total + r.amount, 0) === rental.totalMinor
    ? rows
    : [];
}
export function RentalTicket({
  rental,
  children,
  booking = false,
  expanded,
}: {
  rental: RentalReservation;
  children?: ReactNode;
  booking?: boolean;
  expanded?: boolean;
}) {
  const tx=useCopy();
  const confirmed = rental.confirmedAt ? new Date(rental.confirmedAt) : null;
  const parts = costParts(rental);
  const destination = rental.terms.find((t) => t.startsWith("Return · "))?.slice(9) || rental.location;
  const conditions = rental.terms.filter((t) => !t.startsWith("Return · ") && !parts.some((p) => p.term === t));
  const category = conditions.find((t) => t.includes(" seats"))?.split(" · ")[0] || "standard";
  const closed = ["cancelled", "failed"].includes(rental.status);
  const nights = (Date.parse(rental.dropoffDate) - Date.parse(rental.pickupDate)) / 86400000;
  const total = money(rental.totalMinor, rental.currency);
  const detail = (
    <div className="rental-detail">
      <section>
        <h4>
          <MapPin size={18} />{tx("Rental itinerary")}</h4>
        <div className="rental-timeline">
          {[rental.location, destination].map((place, i) => (
            <div key={i}>
              <small>{tx(i ? "Return" : "Pick-up")}</small>
              <b>{tx(humanDate(i ? rental.dropoffDate : rental.pickupDate))} {tx("· 10 am")}</b>
              <p>{tx(place)}</p>
            </div>
          ))}
        </div>
        <p className="driver-facts">
          <UserRound size={16} />
          {rental.driverName && rental.driverName + ", "}{tx("Age")} {rental.age} {tx("at pick-up, resident of")}{tx(" ")}
          {rental.residence}
        </p>
        {/* Short UTC names can differ between server and browser ICU versions. */}
        {confirmed && Number.isFinite(confirmed.getTime()) && (
          <p className="caption">
            {tx("Confirmed")} <time dateTime={rental.confirmedAt}>
              {tx.locale === "en" ? confirmed.toUTCString() :
                tx(humanDate(confirmed.toISOString())) + " · " + confirmed.toISOString().slice(11, 19) + " UTC"}
            </time>
          </p>
        )}
      </section>
      <section>
        <h4>
          <ReceiptText size={18} />{tx("Price breakdown")}</h4>
        {parts.length > 0 && (
          <div className="cost-bar" aria-hidden>
            {parts.map((p, i) => (
              <span key={i} style={{ width: (100 * p.amount) / rental.totalMinor + "%" }} />
            ))}
          </div>
        )}
        <dl className="cost-lines">
          {parts.map((p, i) => (
            <div key={i}>
              <dt>
                <i aria-hidden />
                {tx(p.label)}
              </dt>
              <dd>{tx(money(p.amount, rental.currency))}</dd>
            </div>
          ))}
          <div>
            <dt>{tx(closed ? "Original total" : "Rental total")}</dt>
            <dd>{tx(total)}</dd>
          </div>
        </dl>
        <p className="caption">
          {tx(closed ? "No online payment taken." : "Pay at the counter. Times are local to the rental location.")}
        </p>
      </section>
      <section className="rental-terms">
        <h4>{tx("Rental terms")}</h4>
        {conditions.map((t, i) => (
          <p key={i}>{tx(t)}</p>
        ))}
        {children}
      </section>
    </div>
  );
  return (
    <div className="rental-ticket" data-state={rental.status}>
      <div className="ticket-summary">
        {!booking && <Vehicle category={category} />}
        <div className="ticket-info">
          <div className="trip-meta">
            <span>
              <Car size={16} />
              {rental.supplier}
            </span>
            <span className="booking-state" role="status">
              {tx(rental.status === "quoted" ? "Review your rental" : `Reservation · ${rental.status}`)}
            </span>
          </div>
          <h3>{rental.vehicle}</h3>
          <div className="ticket-dates">
            <CalendarDays size={16} />
            <span>{tx(humanDate(rental.pickupDate))}</span>
            <span className="ticket-journey" aria-hidden>
              <Car size={17} />
            </span>
            <span className="sr-only">{tx("to")} </span>
            <span>{tx(humanDate(rental.dropoffDate))}</span>
          </div>
          {rental.confirmation && <small>{tx("Confirmation ·")} {rental.confirmation}</small>}
        </div>
        <div className="ticket-amount">
          <small>
            {nights} {tx(nights === 1 ? "day" : "days")}
          </small>
          <b>{tx(total)}</b>
          <span>{tx(closed ? "Original total" : "Pay at the counter")}</span>
        </div>
      </div>
      {booking ? (
        detail
      ) : (
        <details open={expanded}>
          <summary>{tx("Itinerary and costs")} <ChevronDown size={18} />
          </summary>
          {detail}
        </details>
      )}
    </div>
  );
}
