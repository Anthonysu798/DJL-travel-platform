// Client mirror of the server's search rules (services/api/src/integrations/travel/mock.mjs).
// The server stays authoritative; these pure functions only give the traveler the same answer
// sooner, as one plain-language message under the search bar.
import { fieldMessages } from "@/lib/field-messages";
import type { SearchKind } from "@/lib/search";

/** Kinds searched by destination or airports. Cars have their own rules in features/cars/search-validation. */
export type PlaceKind = Exclude<SearchKind, "cars">;
export type SearchProblem = { message: string; fields: string[]; missing?: boolean };
export type SearchValues = Record<string, string | undefined>;

/** Longest hotel stay the API accepts ("Choose a stay of 1 to 30 nights."). */
export const maxStayNights = 30;

/** Longest round trip the API accepts ("Choose a return date within 365 days of departure."). */
export const maxReturnDays = 365;

/**
 * Longest hotel destination the API accepts ("Enter a destination of up to 100 characters.", kinds/hotel.mjs). Like
 * the API, it counts UTF-16 code units (String length) of the text sent, which normalizeSearch has already trimmed.
 */
export const maxDestinationLength = 100;

const isoDate = /^\d{4}-\d{2}-\d{2}$/;
const airportPattern = /^[A-Z]{3}$/;
/** Control and format characters (Unicode Cc and Cf), which the API refuses in a hotel destination (PM decision 55). */
const hiddenCharacters = /[\p{Cc}\p{Cf}]/u;

/** True for a real calendar date written as YYYY-MM-DD. */
export function isIsoDate(value: string | undefined): value is string {
  if (!value || !isoDate.test(value)) return false;
  const time = Date.parse(value + "T00:00:00Z");
  return Number.isFinite(time) && new Date(time).toISOString().slice(0, 10) === value;
}

/** Today's date on the traveler's device, as YYYY-MM-DD. */
export function localToday(now = new Date()) {
  const pad = (value: number) => String(value).padStart(2, "0");
  return `${now.getFullYear()}-${pad(now.getMonth() + 1)}-${pad(now.getDate())}`;
}

function daysBetween(start: string, end: string) {
  return Math.round((Date.parse(end + "T00:00:00Z") - Date.parse(start + "T00:00:00Z")) / 86_400_000);
}

/** "yyz — Toronto Pearson" (a suggestion) or " yyz " becomes "YYZ". Other text is only trimmed and upper-cased. */
export function airportCode(value: string) {
  return value.trim().split(" — ")[0].trim().toUpperCase();
}

export function isAirportCode(value: string | undefined) {
  return !!value && airportPattern.test(value);
}

type SearchRules = {
  /** Where the trip goes: a free-text destination or a pair of airports. */
  place: "destination" | "airports";
  /** Whether the search needs an end date (hotels always, flights only for a round trip). */
  needsEnd: (roundTrip: boolean) => boolean;
  /** Most days the end date may fall after the start date, and the message when it is later. */
  maxSpan: { days: number; message: string };
  copy: {
    place: (has: (name: string) => boolean) => string | false;
    start: string; end: string; both: string; past: string; order: string;
  };
};

// One entry per place-based search kind. TypeScript requires a new entry when a kind is enabled.
const searchRules: Record<PlaceKind, SearchRules> = {
  hotels: {
    place: "destination",
    needsEnd: () => true,
    maxSpan: { days: maxStayNights, message: fieldMessages.stayLength },
    copy: {
      place: (has) => has("destination") && "enter a destination",
      start: "choose a check-in date", end: "choose a check-out date", both: "choose check-in and check-out dates",
      past: fieldMessages.checkInPast, order: fieldMessages.checkOutOrder,
    },
  },
  flights: {
    place: "airports",
    needsEnd: (roundTrip) => roundTrip,
    maxSpan: { days: maxReturnDays, message: fieldMessages.returnLength },
    copy: {
      place: (has) => has("origin") && has("destination") ? "enter where you are flying from and to"
        : has("origin") ? "enter where you are flying from" : has("destination") && "enter where you are flying to",
      start: "choose a departure date", end: "choose a return date", both: "choose departure and return dates",
      past: fieldMessages.departPast, order: fieldMessages.returnOrder,
    },
  },
};

/** How a kind's search names the place: one destination field, or From and To airports. */
export function searchPlace(kind: PlaceKind) {
  return searchRules[kind].place;
}

/** Whether the search shows and requires an end date. */
export function needsEndDate(kind: PlaceKind, roundTrip: boolean) {
  return searchRules[kind].needsEnd(roundTrip);
}

/** The fields a search needs before it can run. */
export function requiredFields(kind: PlaceKind, roundTrip: boolean): string[] {
  const rules = searchRules[kind];
  return [...(rules.place === "airports" ? ["origin", "destination"] : ["destination"]), "startDate", ...(rules.needsEnd(roundTrip) ? ["endDate"] : [])];
}

function sentence(text: string) {
  return text.charAt(0).toUpperCase() + text.slice(1) + ".";
}

/** One message for every empty required field, e.g. "Enter a destination and choose a check-in date." */
export function missingProblem(kind: PlaceKind, missing: string[]): SearchProblem | null {
  if (!missing.length) return null;
  const has = (name: string) => missing.includes(name);
  const copy = searchRules[kind].copy;
  const dates = has("startDate") && has("endDate") ? copy.both : has("startDate") ? copy.start : has("endDate") && copy.end;
  const text = [copy.place(has), dates].filter(Boolean).join(" and ");
  return { message: sentence(text), fields: missing, missing: true };
}

/** Required fields that are empty or only whitespace. */
export function missingFields(kind: PlaceKind, values: SearchValues, roundTrip: boolean) {
  return requiredFields(kind, roundTrip).filter((name) => !values[name]?.trim());
}

/** Trims every value, drops empty ones, and turns flight places into airport codes. */
export function normalizeSearch(kind: PlaceKind, entries: Iterable<[string, string]>) {
  const data = new URLSearchParams();
  for (const [key, value] of entries) {
    const trimmed = value.trim();
    if (!trimmed) continue;
    data.set(key, searchRules[kind].place === "airports" && (key === "origin" || key === "destination") ? airportCode(trimmed) : trimmed);
  }
  return data;
}

/**
 * Checks a normalized search the way the API will. Returns the first problem, or null when the
 * search can run. `today` is the traveler's local date (YYYY-MM-DD).
 */
export function validateSearch(kind: PlaceKind, values: SearchValues, { roundTrip = false, today }: { roundTrip?: boolean; today: string }): SearchProblem | null {
  const rules = searchRules[kind];
  const missing = missingProblem(kind, missingFields(kind, values, roundTrip));
  if (missing) return missing;
  const { startDate, endDate } = values;
  const needsEnd = rules.needsEnd(roundTrip);
  const badDates = [...(isIsoDate(startDate) ? [] : ["startDate"]), ...(needsEnd && !isIsoDate(endDate) ? ["endDate"] : [])];
  if (badDates.length) return { message: "Enter a valid date.", fields: badDates };
  if (startDate! < today) return { message: rules.copy.past, fields: ["startDate"] };
  if (needsEnd && endDate! <= startDate!) return { message: rules.copy.order, fields: ["startDate", "endDate"] };
  if (needsEnd && daysBetween(startDate!, endDate!) > rules.maxSpan.days) {
    return { message: rules.maxSpan.message, fields: ["endDate"] };
  }
  // The API reads the place after the dates, so a destination problem is reported after any date problem, as there.
  // Like the API, hidden characters are reported before the length (PM decision 55).
  if (rules.place === "destination" && hiddenCharacters.test(values.destination!)) {
    return { message: fieldMessages.destinationHidden, fields: ["destination"] };
  }
  if (rules.place === "destination" && values.destination!.length > maxDestinationLength) {
    return { message: fieldMessages.destinationLong, fields: ["destination"] };
  }
  if (rules.place === "airports") {
    const { origin, destination } = values;
    if (!isAirportCode(origin) || !isAirportCode(destination)) {
      return {
        message: "Choose a specific airport from the suggestions or enter its three-letter code.",
        fields: [...(isAirportCode(origin) ? [] : ["origin"]), ...(isAirportCode(destination) ? [] : ["destination"])],
      };
    }
    if (origin === destination) return { message: fieldMessages.sameAirports, fields: ["destination"] };
  }
  return null;
}
