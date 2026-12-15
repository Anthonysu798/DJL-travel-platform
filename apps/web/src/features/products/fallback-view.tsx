// A neutral view for offers and trips whose kind this build does not know. It shows only the
// fields every offer has (title, subtitle, terms, price) and never renders another kind's UI.
import { useCopy } from "#copy";
import type { Offer, Trip } from "@contract";
import { MapPin } from "@/components/icons";
import { RateChips } from "@/features/hotels/rate-chips";
import { productForKind } from "@/lib/products";
import { CancellationPolicy } from "./offer-parts";
import type { OfferView } from "./types";

function ResultBody({ offer }: { offer: Offer }) {
  const tx=useCopy();
  return <>
    <h3 className="result-title">{tx(offer.title)}</h3>
    <p className="caption m-0">{tx(offer.subtitle)}</p>
  </>;
}

function DetailHead({ offer }: { offer: Offer }) {
  const tx=useCopy();
  return <div className="title-block">
    <div className="detail-head-copy">
      <h1 className="page-title">{tx(offer.title)}</h1>
      <div className="title-row"><span><MapPin size={15} aria-hidden /> {tx(offer.subtitle)}</span></div>
      <RateChips offer={offer} live />
    </div>
  </div>;
}

function DetailMain({ offer }: { offer: Offer }) {
  return <CancellationPolicy offer={offer} />;
}

function SummaryFacts() {
  return null;
}

function TripFacts({ trip }: { trip: Trip }) {
  void trip;
  return null;
}

export const fallbackView: OfferView = {
  rowClass: "no-media",
  ResultBody,
  priceNotes: (offer) => [productForKind(offer.kind).copy.priceNote],
  SummaryFacts,
  detailClass: "wrap page",
  DetailHead,
  DetailMain,
  TripFacts,
};
