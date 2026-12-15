import type { ComponentType } from "react";
import type { CancellationQuote, Offer, QuoteRequest, Trip } from "@contract";
import type { SearchQuery } from "@/lib/search";

export type Crumb = { label: string; href?: string };

/** The checkout's traveler-name field for a kind. Plain data, so a server page can pass it to the client form. */
export type TravelerField = {
  label: string;
  hint?: string;
  required: boolean;
  maxLength: number;
  /** Shortest name accepted when one is given (checked on the trimmed name). */
  minLength?: number;
  missing?: string;
  /** Shown for a name shorter than minLength. */
  short?: string;
  tooLong?: string;
  /** Shown for line breaks or hidden characters, which the booking API refuses. */
  invalid?: string;
  /** Shown when the server refuses the name for a reason the client rules did not find; the server's message when omitted. */
  refused?: string;
};

/**
 * How one product kind renders. Each kind module (hotel-view, flight-view, car-view)
 * exports one of these and registers it in ./registry. Shared layout stays in the pages.
 */
export type OfferView = {
  /** Extra class on a result row, e.g. "flight". */
  rowClass?: string;
  /** Photo column on a result row. Kinds without photos leave it out. */
  ResultMedia?: ComponentType<{ offer: Offer }>;
  /** Title, facts and itinerary inside a result row. */
  ResultBody: ComponentType<{ offer: Offer }>;
  /** Optional product-specific disclosure in place of the standard rate chips and terms. */
  ResultPolicy?: ComponentType<{ offer: Offer }>;
  ResultPrice?: ComponentType<{ offer: Offer; total: string }>;
  /**
   * The accessible name of the result's call to action. It starts with the visible label ("View car") and adds
   * what makes this result different from its neighbours, e.g. "View car: Kia Rio or similar from Maple Drive, USD 132.21".
   */
  linkName?: (offer: Offer) => string;
  /** Notes under the result price, e.g. ["Total for 2 nights", "USD 120.00 per night"]. */
  priceNotes: (offer: Offer) => string[];
  /** Thumbnail photo for the checkout summary, when the kind has one. */
  summaryPhoto?: (offer: Offer) => string | undefined;
  /** Kind-specific quote fields taken from the offer details (and the search for choices like cabin). */
  quoteFields?: (details: Record<string, unknown>, query: SearchQuery) => Partial<QuoteRequest>;
  /** A product-specific mark in place of the default checkout thumbnail. */
  SummaryMark?: ComponentType<{ details: Record<string, unknown> }>;
  /** Facts in the checkout summary. */
  SummaryFacts: ComponentType<{ details: Record<string, unknown> }>;
  /** Detail page wrapper class. */
  detailClass: string;
  /** Breadcrumbs between the collection and the offer title. */
  detailCrumbs?: (offer: Offer, back: string) => Crumb[];
  /** Detail page header: title, subtitle, rate chips and any kind-specific extras. */
  DetailHead: ComponentType<{ offer: Offer }>;
  DetailGallery?: ComponentType<{ offer: Offer }>;
  /** Main column of the detail page above the shared notes. */
  DetailMain: ComponentType<{ offer: Offer }>;
  /** Rows inside the trip page's facts list (<div><dt/><dd/></div> items). */
  TripFacts: ComponentType<{ trip: Trip }>;
  /** Content after the trip facts, e.g. flight segments. */
  TripExtra?: ComponentType<{ trip: Trip }>;
  /** Price card rows on the detail page; the shared CostBreakdown when omitted. */
  PriceBreakdown?: ComponentType<{ offer: Offer }>;
  /** An extra line in the price card's assurance list. */
  detailAssurance?: (offer: Offer) => string | undefined;
  /** The checkout's traveler-name field; an optional name when omitted. */
  traveler?: TravelerField;
  /** A note under the checkout's final price, e.g. a counter deposit that is not charged online. */
  checkoutNote?: (offer: Offer) => string | undefined;
  /** Which cancellation tier applies, shown beside the trip's cancellation controls. */
  CancellationTier?: ComponentType<{ trip: Trip; quote: CancellationQuote | null }>;
};
