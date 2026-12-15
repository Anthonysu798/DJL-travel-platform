// Car rentals (kind "car"). Everything shown comes from the server's CarDetails: the vehicle, both counters
// in their own zones, the deposit held at the counter (never charged online), fees already in the online
// total, and the cancellation deadline. No price or rule is computed in the browser.
import { useCopy } from "#copy";
import type { CancellationQuote, Offer, QuoteRequest, Trip } from "@contract";
import {
  AirVent, Airport, BadgeCheck, CalendarCheck, CalendarX, Car, CarSide, CarTransmission, Clock, CreditCard, DepositHold, Door, Fuel, IdCard,
  Key, Luggage, Minus, Seat, ShieldAlert, ShieldCheck, Shuttle, Speedometer,
} from "@/components/icons";
import { RateChips } from "@/features/hotels/rate-chips";
import {
  ageBandLabel, carQueryFromDetails, counterLabel, counterMoney, daysLabel, depositLabel, isOneWay, mileageLabel, rentalDays, transmissionLabel,
  vehicleClassLabel, wallLabel,
} from "@/features/cars/car-format";
import { count, money, plural, text, zoneSuffix } from "@/lib/format";
import { destinationPhotos } from "@/lib/places";
import { responsiveImage } from "@/lib/images";
import { fieldMessages } from "@/lib/field-messages";
import { rentalCounter } from "@/lib/rental-locations";
import { detailsDeadline } from "@/features/trips/cancellation-status";
import { LivePolicy, LiveTermsSteps } from "./live-terms";
import type { OfferView, TravelerField } from "./types";

/** The booking API's lead-driver rule (services/api/src/integrations/travel/kinds/car.mjs travelerRules). */
export const carDriverNameMax = 80;

const details = (offer: Offer | Trip) => offer.details;

function supplierInitials(name: string) {
  return name.split(" ").map((word) => word[0]).slice(0, 2).join("");
}

function CounterIcon({ value, size = 14 }: { value: string; size?: number }) {
  return value === "shuttle" ? <Shuttle size={size} aria-hidden /> : <Airport size={size} aria-hidden />;
}

/** Seats, bags, doors, gearbox and mileage, in the order travelers compare them. */
export function CarSpecs({ data, className = "car-specs" }: { data: Record<string, unknown>; className?: string }) {
  const tx=useCopy();
  const seats = count(data, "seats");
  const bags = count(data, "bags");
  const doors = count(data, "doors");
  return <ul className={className} aria-label={tx("Vehicle specifications")}>
    {seats !== undefined && <li><Seat size={16} aria-hidden /> {tx(plural(seats, "seat"))}</li>}
    {bags !== undefined && <li><Luggage size={16} aria-hidden /> {tx(plural(bags, "bag"))}</li>}
    {doors !== undefined && <li><Door size={16} aria-hidden /> {tx(plural(doors, "door"))}</li>}
    {text(data, "transmission") && <li><CarTransmission size={16} aria-hidden /> {tx(transmissionLabel(text(data, "transmission")))}</li>}
    <li><Speedometer size={16} aria-hidden /> {tx(mileageLabel(data))}</li>
  </ul>;
}

/** "YYZ Mon, Jan 11 · 10:00 → YYZ Thu, Jan 14 · 10:00". */
function RouteLine({ data }: { data: Record<string, unknown> }) {
  const tx=useCopy();
  return <p className="car-route">
    <span><b>{tx(text(data, "pickup"))}</b> {tx(wallLabel(text(data, "pickupLocal")))}</span>
    <span className="car-route-line" aria-hidden="true" />
    <span><b>{tx(text(data, "dropoff"))}</b> {tx(wallLabel(text(data, "dropoffLocal")))}</span>
    <span className="car-route-days">{tx(daysLabel(rentalDays(data)))}{tx(isOneWay(data) ? " · one way" : "")}</span>
  </p>;
}

function ResultMedia({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  const supplier = text(data, "supplier");
  return <div className="car-media" data-class={text(data, "vehicleClass")}>
    <span className="car-media-class">{tx(vehicleClassLabel(text(data, "vehicleClass")))}</span>
    <CarSide className="car-media-icon" size={104} weight="light" aria-hidden />
    {supplier && <span className="car-media-supplier"><span aria-hidden="true">{tx(supplierInitials(supplier))}</span>{tx(supplier)}</span>}
  </div>;
}

function ResultBody({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  return <>
    <h3 className="result-title">{tx(offer.title)}</h3>
    <div className="result-meta">
      <span><Key size={14} aria-hidden /> {tx(text(data, "supplier"))}</span>
      <span><CounterIcon value={text(data, "counter")} /> {tx(counterLabel(text(data, "counter")))}</span>
    </div>
    <CarSpecs data={data} />
    <RouteLine data={data} />
  </>;
}

function priceNotes(offer: Offer) {
  const days = rentalDays(details(offer));
  return [`Total for ${daysLabel(days)}`, `${money(offer.unitMinor, offer.currency)} a day before taxes`];
}

function SummaryFacts({ details: data }: { details: Record<string, unknown> }) {
  const tx=useCopy();
  return <dl className="fact-grid">
    <div><dt><CalendarCheck size={14} aria-hidden /> {tx("Pick-up")}</dt><dd>{tx(wallLabel(text(data, "pickupLocal")))}<small className="fact-sub">{tx(text(data, "pickupLabel"))}</small></dd></div>
    <div><dt><CalendarX size={14} aria-hidden /> {tx("Drop-off")}</dt><dd>{tx(wallLabel(text(data, "dropoffLocal")))}<small className="fact-sub">{tx(text(data, "dropoffLabel"))}</small></dd></div>
    <div><dt><Clock size={14} aria-hidden /> {tx("Rental length")}</dt><dd>{tx(daysLabel(rentalDays(data)))}</dd></div>
    {text(data, "driverAgeBand") && <div><dt><IdCard size={14} aria-hidden /> {tx("Driver age")}</dt><dd>{tx(ageBandLabel(text(data, "driverAgeBand")))}</dd></div>}
  </dl>;
}

function DetailHead({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  return <div className="detail-head">
    <div className="detail-head-copy">
      <p className="detail-eyebrow"><span className="soft-badge peach">{tx(vehicleClassLabel(text(data, "vehicleClass")))} {tx("car")}</span><span>{tx("at")} {tx(text(data, "pickupLabel"))}</span></p>
      <h1 className="page-title">{tx(offer.title)}</h1>
      <div className="title-row">
        <span><Key size={15} aria-hidden /> {tx(text(data, "supplier"))}</span>
        <span><CounterIcon value={text(data, "counter")} size={15} /> {tx(counterLabel(text(data, "counter")))}</span>
      </div>
      <RateChips offer={offer} live />
    </div>
    <p className="detail-nightly"><strong>{tx(money(offer.unitMinor, offer.currency))}</strong><span>{tx("a day before taxes")}</span></p>
  </div>;
}

function DetailGallery({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  const counter = rentalCounter(text(data, "pickup"));
  const photo = counter && destinationPhotos[counter.city] ? `/images/destinations/${destinationPhotos[counter.city]}.webp` : "";
  const days = rentalDays(data);
  return <div className="detail-gallery car-gallery">
    <div className="gallery-main car-hero">
      <span className="car-hero-class">{tx(vehicleClassLabel(text(data, "vehicleClass")))}</span>
      <CarSide className="car-hero-icon" size={220} weight="light" aria-hidden />
      <div className="car-hero-copy">
        <strong>{tx(text(data, "vehicleName", offer.title))}</strong>
        <CarSpecs data={data} className="car-specs on-ink" />
      </div>
    </div>
    <figure className={photo ? "gallery-place" : "gallery-place no-photo"}>
      {/* eslint-disable-next-line @next/next/no-img-element */}
      {photo && <img {...responsiveImage(photo, "(max-width: 720px) 50vw, 25vw")} alt="" />}
      {!photo && <Airport className="gallery-place-icon" size={40} weight="light" aria-hidden />}
      <figcaption><strong>{tx(counter?.city ?? text(data, "pickup"))}</strong><small>{tx("Pick-up at")} {tx(text(data, "pickupLabel"))}</small></figcaption>
    </figure>
    <p className="gallery-note"><strong>{days}</strong><span>{tx(days === 1 ? "day" : "days")} · {tx(wallLabel(text(data, "pickupLocal")).split(" · ")[0])} {tx("to")} {tx(wallLabel(text(data, "dropoffLocal")).split(" · ")[0])}</span></p>
  </div>;
}

function RentalStrip({ data }: { data: Record<string, unknown> }) {
  const tx=useCopy();
  return <section className="stay-strip" aria-labelledby="rental-heading">
    <div className="stay-strip-head">
      <h2 id="rental-heading">{tx("Your rental at a glance")}</h2>
      <span>{tx("Times are local to each counter")}</span>
    </div>
    <dl className="stay-facts">
      <div><dt><CalendarCheck aria-hidden /> {tx("Pick-up")}</dt><dd>{tx(wallLabel(text(data, "pickupLocal")))}<small className="fact-sub">{tx(text(data, "pickupLabel"))}</small></dd></div>
      <div><dt><CalendarX aria-hidden /> {tx("Drop-off")}</dt><dd>{tx(wallLabel(text(data, "dropoffLocal")))}<small className="fact-sub">{tx(text(data, "dropoffLabel"))}</small></dd></div>
      <div><dt><Clock aria-hidden /> {tx("Rental length")}</dt><dd>{tx(daysLabel(rentalDays(data)))}</dd></div>
      <div><dt><IdCard aria-hidden /> {tx("Driver")}</dt><dd>{tx("One driver, age")} <span className="whitespace-nowrap">{tx(ageBandLabel(text(data, "driverAgeBand")))}</span></dd></div>
    </dl>
  </section>;
}

function Included({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  const young = count(data, "youngDriverFeeMinor") ?? 0;
  const oneWay = count(data, "oneWayFeeMinor") ?? 0;
  const extraKm = count(data, "extraKmMinor") ?? 0;
  // Paid at the counter, so in the counter currency (depositCurrency), never the offer currency.
  const extraKmPrice = counterMoney(data, "extraKmMinor");
  const limited = text(data, "mileage") === "limited";
  const included = [
    `${daysLabel(rentalDays(data))} of rental`,
    mileageLabel(data),
    "One driver",
    ...(data.airConditioning === true ? ["Air conditioning"] : []),
    "Taxes",
    ...(young > 0 ? [`Young driver fee, ${money(young, offer.currency)}`] : []),
    ...(oneWay > 0 ? [`One-way fee, ${money(oneWay, offer.currency)}`] : []),
  ];
  const excluded = [
    "Fuel: pick up full, return full",
    ...(limited && extraKm > 0 ? [extraKmPrice ? `Extra kilometres, ${extraKmPrice} per km at the counter` : "Extra kilometres, charged per km at the counter"] : []),
    "Additional drivers",
    "Child seats",
    "Protection add-ons",
  ];
  return <section className="detail-section" aria-labelledby="included-heading">
    <h2 className="detail-section-title" id="included-heading">{tx("What the price covers")}</h2>
    <div className="car-included">
      <div>
        <h3>{tx("Included online")}</h3>
        <ul className="car-list yes">{included.map((item) => <li key={item}><BadgeCheck size={16} aria-hidden /> {tx(item)}</li>)}</ul>
      </div>
      <div>
        <h3>{tx("Not included")}</h3>
        <ul className="car-list no">{excluded.map((item) => <li key={item}><Minus size={16} aria-hidden /> {tx(item)}</li>)}</ul>
      </div>
    </div>
  </section>;
}

function VehicleTiles({ data }: { data: Record<string, unknown> }) {
  const tx=useCopy();
  const tiles = [
    { icon: Seat, label: plural(count(data, "seats"), "seat") },
    { icon: Luggage, label: plural(count(data, "bags"), "bag") },
    { icon: Door, label: plural(count(data, "doors"), "door") },
    { icon: CarTransmission, label: transmissionLabel(text(data, "transmission")) },
    { icon: Speedometer, label: mileageLabel(data) },
    { icon: Fuel, label: "Full to full fuel" },
    ...(data.airConditioning === true ? [{ icon: AirVent, label: "Air conditioning" }] : []),
  ];
  return <section className="detail-section" aria-labelledby="vehicle-heading">
    <h2 className="detail-section-title" id="vehicle-heading">{tx("The car")}</h2>
    <ul className="amenity-tiles" aria-label={tx("Vehicle features")}>
      {tiles.map(({ icon: Icon, label }) => <li key={label}><Icon size={30} weight="light" aria-hidden /><span>{tx(label)}</span></li>)}
    </ul>
  </section>;
}

/** The deposit and pick-up steps: everything that happens at the counter rather than online. */
export function CounterNotes({ data, heading = "At the counter", confirmed = false }: {
  data: Record<string, unknown>; heading?: string; confirmed?: boolean;
}) {
  const tx=useCopy();
  const deposit = depositLabel(data);
  return <section className="detail-section car-counter" aria-labelledby="counter-heading">
    <h2 className="detail-section-title" id="counter-heading">{tx(heading)}</h2>
    <ul className="car-steps">
      {deposit && <li><DepositHold size={22} aria-hidden /><div><strong>{tx(deposit)} {tx("deposit hold")}</strong><span>{tx("Held on a card at pick-up and released after the car is returned. It is never charged online.")}</span></div></li>}
      <li><CounterIcon value={text(data, "counter")} size={22} /><div><strong>{tx(counterLabel(text(data, "counter")))}</strong><span>{tx(text(data, "pickupInstructions"))}</span></div></li>
      <li><IdCard size={22} aria-hidden /><div><strong>{tx("Bring the lead driver's licence")}</strong><span>{tx("The name must match the booking. Counters open 07:00–23:00 local time.")}</span></div></li>
      {confirmed && data.fuelPolicy === "full_to_full" && data.dropoffLocal && data.dropoffLabel
        ? <li><Fuel size={22} aria-hidden /><div><strong>{tx("Drop-off")}</strong><span>{tx("Return the car with a full tank at the drop-off location and local time shown above.")}</span></div></li>
        : null}
    </ul>
  </section>;
}

/**
 * The detail page's cancellation steps. The tier and its fee come from the server's details.cancellation
 * (computed for now from the counter-local pick-up); a free deadline that has passed is never shown as ahead, and
 * one that passes while the page is open is replaced by the "ended" step, announced politely. While the tier is
 * late, none or ended the generic terms sentence is left out: the tier step alone explains the fee.
 */
function CancellationTimeline({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  return <LivePolicy offer={offer} layout="timeline">
    <ol className="timeline">
      <li><CreditCard size={18} aria-hidden /><div><strong>{tx("When you book")}</strong><span>{tx(money(offer.totalMinor, offer.currency))} {tx("paid online")}</span></div></li>
      <LiveTermsSteps offer={offer} />
      <li><Car size={18} aria-hidden /><div><strong>{tx("Pick-up")}</strong><span>{tx(wallLabel(text(data, "pickupLocal")))}{tx(zoneSuffix(text(data, "pickupZone")))}</span></div></li>
    </ol>
  </LivePolicy>;
}

function DetailMain({ offer }: { offer: Offer }) {
  return <>
    <RentalStrip data={details(offer)} />
    <VehicleTiles data={details(offer)} />
    <Included offer={offer} />
    <CounterNotes data={details(offer)} />
    <CancellationTimeline offer={offer} />
  </>;
}

/** Price card rows: the daily rate times the days, fees already in the total, taxes, then the counter hold. */
function PriceBreakdown({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const data = details(offer);
  const days = rentalDays(data);
  const young = count(data, "youngDriverFeeMinor") ?? 0;
  const oneWay = count(data, "oneWayFeeMinor") ?? 0;
  const deposit = depositLabel(data);
  return <dl className="costs">
    <div><dt>{tx(money(offer.unitMinor, offer.currency))} × {tx(daysLabel(days))}</dt><dd>{tx(money(count(data, "baseMinor") ?? offer.unitMinor * days, offer.currency))}</dd></div>
    {young > 0 && <div><dt>{tx("Young driver fee")}</dt><dd>{tx(money(young, offer.currency))}</dd></div>}
    {oneWay > 0 && <div><dt>{tx("One-way fee")}</dt><dd>{tx(money(oneWay, offer.currency))}</dd></div>}
    <div><dt>{tx("Taxes")}</dt><dd>{tx(money(offer.taxMinor, offer.currency))}</dd></div>
    <div className="total"><dt>{tx("Rental total")}</dt><dd>{tx(money(offer.totalMinor, offer.currency))}</dd></div>
    {deposit && <div className="hold"><dt>{tx("Deposit held at the counter")}</dt><dd>{tx(deposit)}</dd></div>}
  </dl>;
}

const tripRows = (data: Record<string, unknown>) => [
  ["Pick-up", `${wallLabel(text(data, "pickupLocal"))}, ${text(data, "pickupLabel")}`],
  ["Drop-off", `${wallLabel(text(data, "dropoffLocal"))}, ${text(data, "dropoffLabel")}`],
  ["Rental length", daysLabel(rentalDays(data))],
  ["Vehicle", `${text(data, "vehicleName")} (${vehicleClassLabel(text(data, "vehicleClass"))})`],
  ["Rental company", text(data, "supplier")],
  ["Driver age", ageBandLabel(text(data, "driverAgeBand"))],
] as const;

function TripFacts({ trip }: { trip: Trip }) {
  const tx=useCopy();
  return <>{tripRows(trip.details).map(([label, value]) => <div key={label}><dt>{tx(label)}</dt><dd>{tx(value)}</dd></div>)}</>;
}

function TripExtra({ trip }: { trip: Trip }) {
  const tx=useCopy();
  return <div className="mt-5 grid gap-4">
    <CarSpecs data={trip.details} />
    <CounterNotes data={trip.details} heading={tx("Pick-up and deposit")}
      confirmed={trip.status === "confirmed" && trip.supplierStatus === "accepted"} />
  </div>;
}

/**
 * The cancellation tier beside the trip's cancel controls, for a trip without details.cancellation. Before a
 * quote it states both tiers from the booked terms; with a quote it names the tier the server applied
 * (quote.tier, never the fee amount alone), so the fee is clear before confirming.
 */
function CancellationTier({ trip, quote }: { trip: Trip; quote: CancellationQuote | null }) {
  const tx=useCopy();
  const data = trip.details;
  const late = count(data, "lateCancellationFeeMinor");
  if (quote) {
    if (quote.tier === "free" && quote.feeMinor === 0) {
      return <p className="cancel-tier free" role="status"><ShieldCheck size={18} aria-hidden /><span><strong>{tx("Free cancellation")}</strong> {tx("You are more than 24 hours before pick-up, so there is no fee.")}</span></p>;
    }
    if (quote.tier === "late") {
      return <p className="cancel-tier late" role="status"><ShieldAlert size={18} aria-hidden /><span><strong>{tx("Late cancellation")}</strong> {tx.msg("Pick-up is less than 24 hours away, so a {0} fee applies.", money(quote.feeMinor, quote.currency))}</span></p>;
    }
    return <p className="cancel-tier late" role="status"><ShieldAlert size={18} aria-hidden /><span><strong>{tx("Cancellation fee")}</strong> {tx.msg("A {0} fee applies to this cancellation.", money(quote.feeMinor, quote.currency))}</span></p>;
  }
  // The server's deadline instant decides whether the free window is already over (never "Free until" a past time).
  const deadlineAt = text(data, "cancellationDeadlineAt");
  const at = Date.parse(deadlineAt);
  if (!Number.isFinite(at)) return null;
  const deadline = detailsDeadline(data, deadlineAt);
  if (at <= Date.now()) {
    return <p className="cancel-tier"><ShieldAlert size={18} aria-hidden /><span>{tx("Free cancellation ended")} <strong>{tx(deadline)}</strong>.{late !== undefined ? " " + tx.msg("Cancelling before pick-up now costs {0}.", money(late, trip.currency)) : ""}</span></p>;
  }
  return <p className="cancel-tier"><Clock size={18} aria-hidden /><span>{tx("Free cancellation until")} <strong>{tx(deadline)}</strong>.{late !== undefined ? " " + tx.msg("After that, cancelling before pick-up costs {0}.", money(late, trip.currency)) : ""}</span></p>;
}

export const carTraveler: TravelerField = {
  label: "Lead driver's name",
  hint: "Exactly as written on their driving licence",
  required: true,
  maxLength: carDriverNameMax,
  // The API's wording (kinds/car.mjs travelerRules) for every refusal, too long included (PM decision 40).
  missing: fieldMessages.leadDriverMissing,
  tooLong: fieldMessages.leadDriverInvalid,
  invalid: fieldMessages.leadDriverInvalid,
  refused: fieldMessages.leadDriverInvalid,
};

export const carView: OfferView = {
  rowClass: "car",
  linkName: (offer) => {
    const supplier = text(offer.details, "supplier");
    return `View car: ${text(offer.details, "vehicleName", offer.title)}${supplier ? ` from ${supplier}` : ""}, ${money(offer.totalMinor, offer.currency)}`;
  },
  ResultMedia,
  ResultBody,
  priceNotes,
  quoteFields: (data) => {
    const query = carQueryFromDetails(data);
    return Object.fromEntries(Object.entries(query).filter(([, value]) => !!value)) as Partial<QuoteRequest>;
  },
  SummaryFacts,
  detailClass: "detail-page car-detail wrap page",
  detailCrumbs: (offer, back) => {
    const counter = rentalCounter(text(offer.details, "pickup"));
    return counter ? [{ label: counter.city, href: back }] : [];
  },
  DetailHead,
  DetailGallery,
  DetailMain,
  TripFacts,
  TripExtra,
  PriceBreakdown,
  detailAssurance: (offer) => depositLabel(offer.details) ? `The ${depositLabel(offer.details)} deposit is held at the counter, never charged online.` : undefined,
  traveler: carTraveler,
  checkoutNote: (offer) => depositLabel(offer.details)
    ? `A ${depositLabel(offer.details)} deposit is held on a card at the counter. It is not part of this payment and is never charged online.`
    : undefined,
  CancellationTier,
};
