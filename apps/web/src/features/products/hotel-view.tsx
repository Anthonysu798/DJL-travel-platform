import { useCopy } from "#copy";
import type { Offer, Trip } from "@contract";
import { AirVent, BedDouble, CalendarCheck, Check, CreditCard, MapPin, Star, Waves, Wifi } from "@/components/icons";
import { HotelFacts } from "@/features/hotels/hotel-facts";
import { photoFor } from "@/features/hotels/photo";
import { PropertyImage } from "@/features/hotels/property-image";
import { RateChips } from "@/features/hotels/rate-chips";
import { categoryLabel } from "@/lib/categories";
import { count, dateOnly, humanDate, money, strings, text } from "@/lib/format";
import { placePhoto } from "@/lib/places";
import { responsiveImage } from "@/lib/images";
import { LivePolicy, LiveTermsSteps } from "./live-terms";
import { offerTotal } from "./offer-parts";
import type { OfferView } from "./types";

function ResultMedia({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const category = categoryLabel(text(offer.details, "category"));
  return <div className="result-media">
    <PropertyImage path={photoFor(offer)} alt={tx.msg("Interior of {0}",offer.title)} sizes="(max-width: 720px) 100vw, 280px" />
    {category && <span className="result-tag">{tx(category)}</span>}
  </div>;
}

function ResultBody({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const rating = count(offer.details, "rating");
  return <>
    <h3 className="result-title">{tx(offer.title)}</h3>
    <div className="result-meta">
      <span><MapPin size={14} aria-hidden /> {tx(offer.subtitle)}</span>
      {rating !== undefined && <span className="rating"><b><Star weight="fill" size={12} aria-hidden />{rating.toLocaleString(tx.locale,{minimumFractionDigits:1,maximumFractionDigits:1})}</b> {tx("Guest rating")}</span>}
    </div>
    <p className="m-0 text-[.9375rem]">{tx(text(offer.details, "room"))} · {[dateOnly(text(offer.details, "checkIn")), dateOnly(text(offer.details, "checkOut"))].filter(Boolean).map(d=>tx(d)).join(" "+tx("to")+" ")}</p>
  </>;
}

function priceNotes(offer: Offer) {
  const nights = count(offer.details, "nights") ?? 1;
  return [nights > 1 ? `Total for ${nights} nights` : "Stay total", `${money(offer.unitMinor, offer.currency)} per night`];
}

function DetailHead({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const category = categoryLabel(text(offer.details, "category"));
  const area = text(offer.details, "destination");
  return <div className="detail-head">
    <div className="detail-head-copy">
      {category && <p className="detail-eyebrow"><span className="soft-badge peach">{tx(category)} {tx("stay")}</span>{area && <span>{tx("in")} {tx(area)}</span>}</p>}
      <h1 className="page-title">{tx(offer.title)}</h1>
      <div className="title-row">
        <span><MapPin size={15} aria-hidden /> {tx(offer.subtitle)}</span>
      </div>
      <RateChips offer={offer} live />
    </div>
    <p className="detail-nightly"><strong>{tx(money(offer.unitMinor, offer.currency))}</strong><span>{tx("a night with taxes")}</span></p>
  </div>;
}

function DetailGallery({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const area = text(offer.details, "destination");
  const rating = count(offer.details, "rating");
  const place = responsiveImage(placePhoto({ destination: area, category: text(offer.details, "category"), kind: "hotels" }), "(max-width: 720px) 50vw, 25vw");
  return <div className="detail-gallery">
    <PropertyImage className="gallery-main" path={photoFor(offer)} alt={tx.msg("Interior of {0}",offer.title)} sizes="(max-width: 720px) 100vw, 60vw" eager />
    <figure className="gallery-place">
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img {...place} alt="" />
      <figcaption><strong>{tx(area || offer.subtitle.split(",")[0])}</strong><small>{tx(offer.subtitle)}</small></figcaption>
    </figure>
    {rating !== undefined
      ? <p className="gallery-note"><span className="gallery-stars" aria-hidden>{[0, 1, 2, 3, 4].map((star) => <Star key={star} weight={star < Math.round(rating) ? "fill" : "regular"} size={16} />)}</span><strong>{rating.toLocaleString(tx.locale,{minimumFractionDigits:1,maximumFractionDigits:1})}</strong><span>{tx("Guest rating")}</span></p>
      : <p className="gallery-note"><BedDouble size={30} weight="light" aria-hidden /><strong className="gallery-room">{tx(text(offer.details, "room", "Room details"))}</strong></p>}
  </div>;
}

const amenityIcons: Record<string, typeof Check> = { "Wi-Fi": Wifi, "Air conditioning": AirVent, Pool: Waves };

function DetailMain({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const amenities = strings(offer.details, "amenities");
  const room = text(offer.details, "room", "Room details");
  return <>
    <section className="stay-strip" aria-labelledby="room-heading">
      <div className="stay-strip-head">
        <h2 id="room-heading">{tx(room)}</h2>
        <span>{tx("Your stay at a glance")}</span>
      </div>
      <HotelFacts details={offer.details} className="stay-facts" showRoom={false} />
    </section>
    {amenities.length > 0 && <section className="detail-section" aria-labelledby="amenities-heading">
      <h2 className="detail-section-title" id="amenities-heading">{tx("What the room includes")}</h2>
      <ul className="amenity-tiles" aria-label={tx("Amenities")}>
        {amenities.map((item) => { const Icon = amenityIcons[item] ?? Check; return <li key={item}><Icon size={30} weight="light" aria-hidden /><span>{tx(item)}</span></li>; })}
      </ul>
    </section>}
    <CancellationTimeline offer={offer} />
  </>;
}

// The detail page shows the same terms as CancellationPolicy, laid out on the stay's own dates. The tier and
// deadline come from the server's details.cancellation; a passed deadline is never shown (one that passes while
// the page is open turns into the "ended" step), and a late or none tier leaves out the generic terms sentence.
function CancellationTimeline({ offer }: { offer: Offer }) {
  const tx=useCopy();
  const checkIn = [humanDate(text(offer.details, "checkIn")), text(offer.details, "localCheckInTime")].filter(Boolean).join(" · ");
  return <LivePolicy offer={offer} layout="timeline">
    <ol className="timeline">
      <li><CreditCard size={18} aria-hidden /><div><strong>{tx("When you book")}</strong><span>{tx(money(offer.totalMinor, offer.currency))} {tx("paid online")}{offer.propertyFeeMinor > 0 ? `, ${money(offer.propertyFeeMinor, offer.currency)} at the property` : ""}</span></div></li>
      <LiveTermsSteps offer={offer} />
      {checkIn && <li><CalendarCheck size={18} aria-hidden /><div><strong>{tx("Check-in")}</strong><span>{tx(checkIn)}</span></div></li>}
    </ol>
  </LivePolicy>;
}

/** "Sat, Feb 6, 2027 · 15:00": the stay's local date and the property's local time. */
const stayDay = (date: string, time: string) => [humanDate(date), time].filter(Boolean).join(" · ");

function TripFacts({ trip }: { trip: Trip }) {
  const tx=useCopy();
  const data = trip.details;
  const guests = count(data, "guests");
  const rows = [
    ["Check-in", stayDay(text(data, "checkIn"), text(data, "localCheckInTime"))],
    ["Check-out", stayDay(text(data, "checkOut"), text(data, "localCheckOutTime"))],
    ["Room", text(data, "room")],
    ["Guests", guests === undefined ? "" : String(guests)],
  ];
  return <>{rows.filter(([, value]) => value).map(([label, value]) => <div key={label}><dt>{tx(label)}</dt><dd>{value}</dd></div>)}</>;
}

export const hotelView: OfferView = {
  linkName: (offer) => {
    const room = text(offer.details, "room");
    return `View room: ${room ? `${room} at ` : ""}${offer.title}, ${money(offerTotal(offer), offer.currency)}`;
  },
  ResultMedia,
  ResultBody,
  priceNotes,
  summaryPhoto: photoFor,
  SummaryFacts: HotelFacts,
  detailClass: "detail-page wrap page",
  detailCrumbs: (offer, back) => {
    const area = text(offer.details, "destination");
    return area ? [{ label: area, href: back }] : [];
  },
  DetailHead,
  DetailGallery,
  DetailMain,
  TripFacts,
};
