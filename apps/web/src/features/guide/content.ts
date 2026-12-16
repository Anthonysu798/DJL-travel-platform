import { duffel, flightsOnly, isSearchKind, productRegistry } from "@/lib/products";

// The public booking guide (/how-to-book), in English source copy. The page translates every string with tx();
// its FAQPage JSON-LD and /llms.txt reuse the same text, so structured data and AI summaries never say more than
// the page. Every statement describes what the product does today. Keep claims checkable: no rankings, prices,
// counts or comparisons with other sites.

export type GuideSection = {
  id: string;
  /** The question, used as the H2 and as the FAQ question. */
  question: string;
  /** Answer paragraphs. The first one answers the question on its own. */
  answer: string[];
  /** Ordered steps, when the answer is a procedure. */
  steps?: string[];
};

const enabled = (route: string) => isSearchKind(route);
const explainer = (route: string) => productRegistry.find((product) => product.route === route)!.copy.priceExplainer;

/** The page title and the one-paragraph summary at the top of the guide. */
export const guideTitle = "How to book with DJL Travel";
export const guideSummary =
  "Search, compare options with taxes included in the total, sign in and pay at checkout. Each booking then appears in My Trips with its receipt, status and cancellation options.";
export const guideDescription =
  "How booking works on DJL Travel, step by step: what the total includes, when you pay, and how cancellation and refunds work.";

/** The home page's short version, linking to the guide. */
export const homeHowTitle = "How booking works";

export function guideSections(): GuideSection[] {
  const sections: GuideSection[] = [
    {
      id: "how-it-works",
      question: "How does booking work on DJL Travel?",
      answer: [guideSummary],
      steps: [
        "Search with a destination and dates, or departure and arrival airports for a flight.",
        "Compare results. Each one shows the total for the whole trip with taxes included, and its cancellation terms.",
        "Open an option to see how the total breaks down before you continue.",
        "Sign in to check out, so the booking is saved to your account.",
        "Pay at checkout. The price is checked again first, and the total you accept is the amount charged.",
        "Open My Trips to see the receipt, the booking reference and the current status.",
      ],
    },
  ];
  if (enabled("hotels")) {
    sections.push({
      id: "hotels",
      question: "How do I book a hotel?",
      answer: ["Choose a city and dates, compare stay totals with taxes included, then sign in and pay the stay total."],
      steps: [
        "Enter a city, your check-in and check-out dates and the number of guests.",
        "Filter for refundable rates if your plans may change, or sort by lowest total or guest rating.",
        "Open a room to see the nightly rate with taxes, the stay total and any amount paid at the property.",
        "Sign in, enter the lead guest and pay. The receipt in My Trips shows the booking reference, and the hotel confirmation code once the hotel provides it.",
      ],
    });
  }
  if (enabled("flights")) {
    sections.push({
      id: "flights",
      question: "How do I book a flight?",
      answer: ["Choose airports and a date, compare fares with taxes included, then sign in, enter each passenger and pay."],
      steps: [
        "Enter the departure and arrival airports, the date, the number of passengers and the cabin.",
        "Compare fares with taxes included. Filter by number of stops or sort by shortest flight.",
        "Open a fare to see the total for every traveler, then sign in and enter each passenger.",
        "After payment the trip shows Pending ticket issuance until the airline issues the ticket. Check in with the airline using the airline booking reference on your receipt.",
      ],
    });
  }
  if (enabled("cars")) {
    sections.push({
      id: "cars",
      question: "How do I rent a car?",
      answer: ["Choose an airport counter and your times, compare rental totals with taxes included, then sign in and pay online. The deposit is held at the counter."],
      steps: [
        "Choose a pick-up counter, the pick-up and drop-off dates and times, and the driver's age band.",
        "Compare totals for the whole rental, with taxes included.",
        "Sign in and pay the rental total online. A refundable deposit is held on a card at the counter, never charged online.",
        "Check the drop-off location and local return time on your receipt before you return the car.",
      ],
    });
  }
  sections.push(
    {
      id: "total",
      question: "What does the total price include?",
      answer: [
        "Totals include taxes. You see the final price before you pay, and prices stay in the currency they are offered in.",
        ...["hotels", "flights", "cars"].filter(enabled).map(explainer),
      ],
    },
    {
      id: "cancellation",
      question: "Can I cancel a booking, and how do refunds work?",
      answer: [
        "Each option shows before you book whether it is refundable, with any cancellation deadline and fee.",
        "To cancel, open the trip in My Trips and choose Review cancellation. Check the deadline, fee, currency and refund before you confirm. If the option is missing, check the booking terms.",
        "A refund goes back to the original payment method. Refresh the cancelled trip to see whether it is pending or settled.",
      ],
    },
    {
      id: "account",
      question: "Do I need an account to book?",
      answer: ["You can search and compare without an account. Sign in to check out, so every booking, receipt and cancellation stays in My Trips."],
    },
    {
      id: "languages",
      question: "Which languages can I use?",
      answer: ["English, French, Spanish, Simplified Chinese and Traditional Chinese. Choose one from the globe menu at the top of any page."],
    },
    {
      id: "help",
      question: "Where do I get help with a booking?",
      answer: ["Start from the trip in My Trips: it shows the booking reference, the status and the actions that apply. The support page answers common questions about receipts, cancellations, refunds, check-in and car returns."],
    },
  );
  return sections;
}

/** A note shown on builds that only demonstrate the product. */
export const demoNotice = duffel ? undefined : "Local demonstration build. All inventory, prices and payments are synthetic.";

/** One line on what the site offers in this build, for llms.txt. */
export function offerLine() {
  if (flightsOnly) return "Flights from Canada, with car rental rates to compare near the arrival airport.";
  if (duffel) return "Hotels and flights.";
  return "Hotels, flights and airport rental cars.";
}
