import { useCopy } from "#copy";
import type { Offer, Trip } from "@contract";
import { CabinSeat, BadgeCheck, Luggage, MapPin } from "@/components/icons";
import { AirlineLogo } from "@/features/flights/airline-logo";
import { FarePolicy } from "@/features/flights/fare-policy";
import { FareItinerary } from "@/features/flights/fare-itinerary";
import { FlightSegments } from "@/features/flights/flight-segments";
import { RateChips } from "@/features/hotels/rate-chips";
import { wallLabel } from "@/features/cars/car-format";
import { count, money, text } from "@/lib/format";
import { queryValue } from "@/lib/search";
import { productForKind } from "@/lib/products";
import { CancellationPolicy } from "./offer-parts";
import type { OfferView } from "./types";

function CarrierMark({ details }: { details: Record<string, unknown> }) {
  return <AirlineLogo code={text(details, "carrierCode")} />;
}

function ResultBody({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const legs = Array.isArray(offer.details.segments) ? offer.details.segments : [];
  const numbers = legs.flatMap(leg => Array.isArray(leg?.flights) ? leg.flights : [])
    .filter(part => part?.number && part.carrier).map(part => [part.carrier,part.number].join(" "));
  const cabin = text(offer.details, "cabin").replaceAll("_", " ");
  return <>
    <div className="carrier">
      <CarrierMark details={offer.details} />
      <div className="fare-owner"><h3 className="result-title">{offer.title}</h3>
        {numbers.length>0 && <span>{numbers.join(" · ")}</span>}
      </div>
      {cabin && <span className="fare-cabin"><CabinSeat size={17} aria-hidden /><span>{tx(cabin)}</span></span>}
    </div>
    <FareItinerary details={offer.details} />
  </>;
}

function ResultPrice({offer,total}:{offer:Offer;total:string}) {
  const tx = useCopy();
  const travelers = count(offer.details,"passengers");
  return <>
    {!!travelers && <span className="fare-party">{tx.msg(travelers === 1 ? "{0} passenger" : "{0} passengers",travelers)}</span>}
    <p className="price">
      {total.split(/([A-Z]{3})/).map((part,i)=>i%2?<small key={i}>{part}</small>:part)}
    </p>
  </>;
}

function DetailHead({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const rating = count(offer.details, "rating");
  return <div className="title-block">
    <div className="detail-head-copy">
      <div className="carrier"><CarrierMark details={offer.details} /><h1 className="page-title">{offer.title}</h1></div>
      <div className="title-row">
        <span><MapPin size={15} aria-hidden /> {tx(offer.subtitle)}</span>
        {rating !== undefined && <span className="rating"><b>{tx(rating.toFixed(1))}</b> {tx("Guest rating")}</span>}
      </div>
      <RateChips offer={offer} live />
    </div>
  </div>;
}

function DetailMain({ offer }: { offer: Offer }) {
  const tx=useCopy();
  return <>
    <section className="panel" aria-labelledby="itinerary-heading">
      <h2 className="section-title" id="itinerary-heading">{tx("Your itinerary")}</h2>
      <FlightSegments details={offer.details} />
      <dl className="fact-grid mt-5">
        <div><dt><BadgeCheck size={14} aria-hidden /> {tx("Fare family")}</dt><dd>{tx(text(offer.details, "cabin").replaceAll("_"," "))}</dd></div>
        <div><dt><Luggage size={14} aria-hidden /> {tx("Baggage")}</dt><dd>{tx(text(offer.details, "baggage", "Check with the airline"))}</dd></div>
      </dl>
    </section>
    <CancellationPolicy offer={offer} />
  </>;
}

function TripFacts({ trip }: { trip: Trip }) {
  const tx=useCopy();
  const passengers = count(trip.details, "passengers");
  return passengers === undefined ? null : <div><dt>{tx("Passengers")}</dt><dd>{passengers}</dd></div>;
}

function TripExtra({ trip }: { trip: Trip }) {
  return <div className="mt-5"><FlightSegments details={trip.details} /></div>;
}

function linkName(offer: Offer) {
  const segments = Array.isArray(offer.details.segments) ? offer.details.segments : [];
  const first = segments[0] && typeof segments[0] === "object" ? segments[0] as Record<string, unknown> : {};
  const route = [text(first, "originLabel"), text(first, "destinationLabel")].filter(Boolean).join(" to ");
  const departs = text(first, "departureLocal") ? `departs ${wallLabel(text(first, "departureLocal"))}` : "";
  return `View flight: ${[offer.title, route, departs, text(offer.details, "cabin").replaceAll("_"," "), money(offer.totalMinor, offer.currency)].filter(Boolean).join(", ")}`;
}

export const flightView: OfferView = {
  rowClass: "flight",
  linkName,
  ResultBody,
  ResultPrice,
  ResultPolicy: FarePolicy,
  priceNotes: (offer) => [productForKind(offer.kind).copy.priceNote],
  quoteFields: (details, query) => ({
    origin: text(details, "origin"), destination: text(details, "destination"), cabin: queryValue(query, "cabin") || undefined,
  }),
  SummaryFacts: FlightSegments,
  SummaryMark: CarrierMark,
  detailClass: "wrap page",
  DetailHead,
  DetailMain,
  TripFacts,
  TripExtra,
};
