"use client";
import { useCopy } from "#copy";
import { useState } from "react";
import type { RentalRate } from "@contract";
import { Armchair, CarTransmission, Check, MapPin } from "@/components/icons";
import { NativeSelect, NativeSelectOption } from "@/components/ui/native-select";
import { money } from "@/lib/format";
import { ReserveRental } from "./reserve-rental";
import { Vehicle } from "./vehicle";

function hasPrice(rate: RentalRate) {
  return Number.isSafeInteger(rate.totalMinor) && rate.totalMinor > 0 &&
    typeof rate.currency === "string" && /^[A-Z]{3}$/.test(rate.currency);
}

export function RateList({
  rates,
  title,
  signedIn,
  returnPath,
  allowReservation = false,
}: {
  rates: RentalRate[];
  title: string;
  signedIn: boolean;
  returnPath: string;
  allowReservation?: boolean;
}) {
  const tx=useCopy();
  const [sort, setSort] = useState("recommended");
  const [eligible, setEligible] = useState(false);
  const canReserve = (rate: RentalRate) => allowReservation && rate.paymentType === "postpaid" &&
    hasPrice(rate) &&
    typeof rate.rateKey === "string" && rate.rateKey.trim().length > 0;
  const rows = rates.map((rate, i) => ({ rate, i })).filter(({ rate }) => !eligible || canReserve(rate));
  if (sort === "price")
    rows.sort(({ rate: a }, { rate: b }) => hasPrice(a) && hasPrice(b)
      ? a.currency.localeCompare(b.currency) || a.totalMinor - b.totalMinor
      : Number(hasPrice(b)) - Number(hasPrice(a)));
  if (sort === "seats") rows.sort(({ rate: a }, { rate: b }) => b.seats - a.seats);
  if (sort === "recommended") rows.sort(({ rate: a }, { rate: b }) => Number(canReserve(b)) - Number(canReserve(a)));
  return (
    <section className="rates-section">
      <div className="journey-heading">
        <div>
          <h2>{tx(title)}</h2>
          <p aria-live="polite">{rows.length} {tx("rates for your dates. Vehicle images illustrate the category.")}</p>
        </div>
        <div className="rate-tools">
          {allowReservation && <button type="button" aria-pressed={eligible} onClick={() => setEligible(!eligible)}>
            {eligible && <Check size={16} />}{tx("Reservable only")}</button>}
          <NativeSelect aria-label={tx("Sort car rates")} value={sort} onChange={(e) => setSort(e.target.value)}>
            <NativeSelectOption value="recommended">{tx("Recommended")}</NativeSelectOption>
            <NativeSelectOption value="price">{tx("Lowest total")}</NativeSelectOption>
            <NativeSelectOption value="seats">{tx("Most seats")}</NativeSelectOption>
          </NativeSelect>
        </div>
      </div>
      {!rows.length && (
        <p className="no-rates">{tx("No matching cars. Try other dates, another location or a different filter.")}</p>
      )}
      {rows.map(({ rate, i }) => (
        <article className="rental-card" key={rate.rateKey || i} hidden={false}>
          <div className="rental-overview">
            <Vehicle category={rate.category} />
            <div className="vehicle-info">
              <span>
                <MapPin size={15} /> {rate.supplier}
              </span>
              <h3>{tx(rate.category.replaceAll("_", " ") || "Rental car")}</h3>
              <p>{tx(rate.vehicle)}</p>
              <div className="vehicle-spec">
                <span>
                  <Armchair size={17} />
                  {rate.seats} {tx("seats")}</span>
                <span>
                  <CarTransmission size={17} />
                  {tx(rate.transmission || "Not specified")}
                </span>
              </div>
            </div>
            <div className="rate-total">
              <small>{tx("Rental total")}</small>
              <strong>{hasPrice(rate) ? tx(money(rate.totalMinor, rate.currency)) : tx("Unavailable")}</strong>
              <span>
                {tx(rate.paymentType === "postpaid"
                  ? "Pay at the counter"
                  : rate.paymentType === "prepaid"
                    ? "Prepaid"
                    : "Card guarantee")}
              </span>
            </div>
          </div>
          {canReserve(rate) ? (
            <ReserveRental rateKey={rate.rateKey} signedIn={signedIn} returnPath={returnPath} />
          ) : (
            <div className="compare-only">{tx("Comparison only")}</div>
          )}
        </article>
      ))}
    </section>
  );
}
