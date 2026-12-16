import { isSearchKind, productRegistry } from "@/lib/products";
import topics from "../../../../../packages/i18n/booking-help.json";
import { guideSections } from "./content";

// The public travel guides (/guides/<slug>), in English source copy; pages translate every string with tx().
// Each guide answers one traveler question first (summary, 40–60 words), then the follow-up questions.
// Rules: only facts the product does today (PRODUCT.md, docs/integrations/car-rentals-spec.md, the product
// registry). No amounts from synthetic fixtures, no rankings, no comparisons with other sites. A guide about
// one product exists only while that product is offered; sections about one product follow the same rule.

type Route = "hotels" | "flights" | "cars";

export type GuideSection = {
  question: string;
  paragraphs?: string[];
  steps?: string[];
  bullets?: string[];
  /** Shown only while this product is offered. */
  product?: Route;
};

export type Guide = {
  slug: string;
  title: string;
  description: string;
  /** The direct answer at the top of the page, quotable on its own. */
  summary: string;
  sections: GuideSection[];
  related: string[];
  /** The guide exists only while this product is offered. */
  product?: Route;
};

/** The date the guides were last checked against the product, shown on each page and in its JSON-LD. */
export const guidesUpdated = "2026-12-15";

export const guidesTitle = "Travel booking guides";
export const guidesDescription =
  "Plain answers about booking hotels, flights and rental cars on DJL Travel: prices, cancellation, refunds, deposits and booking status.";
export const guidesLead = "Step-by-step guides and plain answers about how booking works on DJL Travel.";

const explainer = (route: Route) => productRegistry.find((product) => product.route === route)!.copy.priceExplainer;
const steps = (id: string) => guideSections().find((section) => section.id === id)?.steps ?? [];
const payStep = "Pay at checkout. The price is checked again first, and the total you accept is the amount charged.";

const all: Guide[] = [
  {
    slug: "book-a-hotel",
    product: "hotels",
    title: "How to book a hotel on DJL Travel",
    description: "Book a hotel step by step: search by city and dates, compare stay totals with taxes, check the cancellation terms and pay.",
    summary:
      "Search by city, dates and guests, compare stay totals that already include taxes, and open a room to check its cancellation terms and any amount due at the property. Then sign in and pay. The booking and its receipt appear in My Trips.",
    sections: [
      {
        question: "What do I need before I book a hotel?",
        paragraphs: ["A city, check-in and check-out dates, the number of guests, and an account to check out. You can search and compare without signing in."],
      },
      { question: "How do I book a hotel, step by step?", steps: steps("hotels") },
      { question: "What does the stay total include?", paragraphs: [explainer("hotels")] },
      {
        question: "Can I cancel a hotel booking?",
        paragraphs: ["Each rate shows its cancellation terms before you book: refundable until a deadline, sometimes less a stated fee, or nonrefundable."],
      },
    ],
    related: ["hotel-property-fees", "refundable-or-nonrefundable", "cancellation-and-refunds"],
  },
  {
    slug: "book-a-flight",
    product: "flights",
    title: "How to book a flight on DJL Travel",
    description: "Book a flight step by step: choose airports and a date, compare fares with taxes included, enter each passenger and pay.",
    summary:
      "Choose the departure and arrival airports, a date, the passengers and the cabin, and compare fares with taxes included. Then sign in, enter each passenger and pay. The trip shows Pending ticket issuance until the airline issues the ticket.",
    sections: [
      { question: "How do I book a flight, step by step?", steps: [...steps("flights").slice(0, 3), payStep] },
      { question: "What does the fare total include?", paragraphs: [explainer("flights")] },
      {
        question: "When can I check in for my flight?",
        paragraphs: ["Once the ticket is issued, use the airline booking reference on your receipt to check in on the airline's website or app. The airline handles check-in and boarding passes."],
      },
      {
        question: "Can I cancel a flight?",
        paragraphs: ["Each fare shows its cancellation terms before you book. When the fare allows it, open the trip in My Trips and choose Review cancellation."],
      },
    ],
    related: ["booking-status", "total-price", "cancellation-and-refunds"],
  },
  {
    slug: "rent-a-car",
    product: "cars",
    title: "How to rent a car on DJL Travel",
    description: "Rent a car at an airport counter step by step: choose times and the driver's age band, compare rental totals, pay online and pick up.",
    summary:
      "Choose a pick-up counter, dates and times and the driver's age band, compare rental totals with taxes included, then sign in and pay online. At pick-up, the counter holds a refundable deposit on a card; it is never charged online.",
    sections: [
      { question: "How do I rent a car, step by step?", steps: steps("cars") },
      {
        question: "What are the rental rules?",
        bullets: [
          "A rental lasts 1 to 30 days and has one driver.",
          "Pick-up and drop-off times must fall within the counter's opening hours.",
          "A one-way rental must return the car in the same country as pick-up.",
          "Driver age bands are 21–24, 25–69, and 70 and over. Drivers under 21 cannot book.",
        ],
      },
      { question: "What does the rental total include?", paragraphs: [explainer("cars")] },
      {
        question: "Can I cancel a car rental?",
        paragraphs: ["A flexible rate can be cancelled free until 24 hours before pick-up. After that, a stated fee applies until pick-up. A prepaid rate is nonrefundable. Each car shows its terms and fee before you book."],
      },
    ],
    related: ["car-rental-deposit", "young-driver-and-one-way-fees", "cancellation-and-refunds"],
  },
  {
    slug: "total-price",
    title: "What the total price includes",
    description: "What DJL Travel totals include for hotels, flights and rental cars, and which amounts are paid later at the property or counter.",
    summary:
      "Every total includes taxes and is the amount charged when you pay. Anything collected later, such as an amount paid at a hotel or a car deposit held at the counter, is listed separately before you book. Prices stay in the currency they are offered in.",
    sections: [
      {
        question: "Is the price I see the price I pay?",
        paragraphs: ["Yes. The total is checked again at checkout. If it changed, you see the new total and approve it before you pay, and the total you accept is the amount charged."],
      },
      { question: "What does a hotel stay total include?", paragraphs: [explainer("hotels")], product: "hotels" },
      { question: "What does a flight total include?", paragraphs: [explainer("flights")], product: "flights" },
      { question: "What does a rental car total include?", paragraphs: [explainer("cars")], product: "cars" },
      {
        question: "Are prices converted to my currency?",
        paragraphs: ["No. Prices stay in the currency they are offered in. Your card issuer may convert the charge into your own currency."],
      },
    ],
    related: ["cancellation-and-refunds", "hotel-property-fees", "car-rental-deposit"],
  },
  {
    slug: "cancellation-and-refunds",
    title: "Cancellation and refunds",
    description: "How to cancel a booking on DJL Travel, what the cancellation fee depends on, and how to follow a refund.",
    summary:
      "Each option shows its cancellation terms before you book. To cancel, open the trip in My Trips and choose Review cancellation: you see the deadline, fee, currency and refund before you confirm. A refund goes back to the original payment method.",
    sections: [
      { question: "How do I cancel a booking?", paragraphs: [topics.cancellation.body] },
      {
        question: "How much does cancelling cost?",
        paragraphs: ["It depends on the rate. Before a free cancellation deadline it costs nothing. After it, a stated fee may apply, and a nonrefundable rate cannot be refunded. The review step shows the exact amount before you confirm."],
      },
      { question: "Where is my refund?", paragraphs: [topics.refund.body] },
      {
        question: "What if the cancellation option is missing?",
        paragraphs: ["The rate may be nonrefundable or past its deadline. Check the booking terms on the receipt, or open Travel support."],
      },
    ],
    related: ["refundable-or-nonrefundable", "booking-status", "total-price"],
  },
  {
    slug: "refundable-or-nonrefundable",
    title: "Refundable or nonrefundable rate: how to choose",
    description: "The difference between refundable and nonrefundable rates on DJL Travel, and how to find rates you can cancel.",
    summary:
      "A refundable rate can be cancelled for a refund before its deadline, sometimes less a stated fee. A nonrefundable rate cannot be refunded after booking. Each option shows which it is before you pay, so choose a refundable rate when your plans may change.",
    sections: [
      { question: "How do I find refundable hotel rates?", paragraphs: ["On hotel results, turn on Refundable only."], product: "hotels" },
      { question: "How do I find car rentals with free cancellation?", paragraphs: ["On car results, filter for free cancellation."], product: "cars" },
      {
        question: "When does a nonrefundable rate make sense?",
        paragraphs: ["When your dates are fixed and the nonrefundable total is lower. Compare both totals and their cancellation terms before you book."],
      },
      {
        question: "What does the cancellation deadline mean?",
        paragraphs: ["The deadline is shown with its time zone. Cancel before it to get the refund shown in the terms. After it, a fee may apply or the rate may no longer be refundable."],
      },
    ],
    related: ["cancellation-and-refunds", "total-price"],
  },
  {
    slug: "hotel-property-fees",
    product: "hotels",
    title: "Taxes and fees paid at the hotel",
    description: "Which hotel charges DJL Travel includes in the stay total, and which ones a property collects itself.",
    summary:
      "The stay total includes the room rate and taxes for every night and is charged online. If a property collects an amount itself, it is listed separately as Pay at property before you book and paid to the property, not online.",
    sections: [
      {
        question: "Where do I see the amount due at the property?",
        paragraphs: ["On the room page, next to the stay total, and again on the receipt in My Trips."],
      },
      {
        question: "Is the amount due at the property charged online?",
        paragraphs: ["No. It is paid to the property during your stay, in the currency the property states."],
      },
    ],
    related: ["total-price", "book-a-hotel"],
  },
  {
    slug: "car-rental-deposit",
    product: "cars",
    title: "Car rental deposits and counter charges",
    description: "Why the car rental deposit is held at the counter, which charges are paid online, and which are paid at pick-up.",
    summary:
      "The rental total, including taxes and any young driver or one-way fee, is charged online. The refundable deposit is held on a card at the counter and never charged online. Extra-kilometre charges and other counter fees are paid at the counter in the counter's currency.",
    sections: [
      {
        question: "How much is the deposit?",
        paragraphs: ["Each car shows its deposit amount and currency before you book. The currency can differ from the rental total because the counter sets it."],
      },
      {
        question: "What else is paid at the counter?",
        paragraphs: ["Extra kilometres on a limited-mileage rental, and any counter fees. Each car shows whether its mileage is unlimited or limited, and its fuel policy."],
      },
      {
        question: "What do I need at pick-up?",
        paragraphs: ["A card for the deposit hold, and the pick-up details on your receipt. Follow the rental company's instructions for fuel, keys and after-hours returns."],
      },
    ],
    related: ["rent-a-car", "young-driver-and-one-way-fees"],
  },
  {
    slug: "young-driver-and-one-way-fees",
    product: "cars",
    title: "Driver age and one-way rental fees",
    description: "Which driver age bands DJL Travel car rentals accept, when a young driver or one-way fee applies, and how it is charged.",
    summary:
      "Choose the driver's age band when you search: 21–24, 25–69, or 70 and over. Drivers under 21 cannot book, and DJL Travel never asks for a date of birth. A young driver fee or one-way fee, when it applies, is part of the rental total charged online.",
    sections: [
      {
        question: "When does a one-way fee apply?",
        paragraphs: ["When you return the car to a different counter. A one-way rental must stay in the same country as pick-up."],
      },
      {
        question: "Where do I see these fees?",
        paragraphs: ["In each car's price breakdown, before you book. They are never collected again at the counter."],
      },
    ],
    related: ["rent-a-car", "car-rental-deposit"],
  },
  {
    slug: "booking-status",
    title: "What a pending booking, ticket or refund means",
    description: "What a pending booking, Pending ticket issuance and a pending refund mean on a DJL Travel trip, and what to do.",
    summary:
      "Pending means the payment, the supplier or the airline has not confirmed yet. Wait for an update instead of booking again: the trip page updates, and Refresh status shows the latest. Pending ticket issuance means the airline has not issued the ticket yet.",
    sections: [
      { question: "What should I do while a booking is pending?", paragraphs: [topics.pending.body] },
      {
        question: "What does Pending ticket issuance mean?",
        paragraphs: ["The flight is paid and waiting for the airline to issue the ticket. Once it is issued, the receipt shows the airline booking reference you need to check in."],
        product: "flights",
      },
      { question: "What does a pending refund mean?", paragraphs: [topics.refund.body] },
    ],
    related: ["cancellation-and-refunds", "book-a-flight"],
  },
];

/** Guides for the products this build offers, with sections for other products removed. */
export function guides(): Guide[] {
  return all
    .filter((guide) => !guide.product || isSearchKind(guide.product))
    .map((guide) => ({
      ...guide,
      sections: guide.sections.filter((section) => !section.product || isSearchKind(section.product)),
    }));
}

export function guideBySlug(slug: string): Guide | undefined {
  return guides().find((guide) => guide.slug === slug);
}

/** Related guides that exist in this build. */
export function relatedGuides(guide: Guide): Guide[] {
  return guide.related.map(guideBySlug).filter((item): item is Guide => !!item);
}

/** The guides to show on a collection page, in order. */
export function collectionGuides(route: Route): Guide[] {
  const slugs: Record<Route, string[]> = {
    hotels: ["book-a-hotel", "hotel-property-fees", "refundable-or-nonrefundable"],
    flights: ["book-a-flight", "booking-status", "total-price"],
    cars: ["rent-a-car", "car-rental-deposit", "young-driver-and-one-way-fees"],
  };
  return slugs[route].map(guideBySlug).filter((item): item is Guide => !!item);
}

/** Every English string in the guides, for translation coverage and claim checks. */
export function guideStrings(): string[] {
  return [guidesTitle, guidesDescription, guidesLead, ...all.flatMap((guide) => [
    guide.title, guide.description, guide.summary,
    ...guide.sections.flatMap((section) => [section.question, ...(section.paragraphs ?? []), ...(section.steps ?? []), ...(section.bullets ?? [])]),
  ])];
}
