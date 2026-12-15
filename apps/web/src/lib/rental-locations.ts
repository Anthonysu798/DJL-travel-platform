// Client copy of the synthetic rental counters (services/api/src/integrations/travel/shared/rental-locations.mjs).
// The server stays authoritative for every rule; the web uses this list to fill the search form and to
// give the traveler the server's answer sooner. Every counter opens 07:00-23:00 local time.

export type CounterCode = "YYZ" | "YVR" | "YYC" | "YUL" | "BZE" | "JFK" | "MIA" | "LHR";

export type RentalCounter = {
  code: CounterCode;
  label: string;
  /** City name used for headings and the results photo. */
  city: string;
  zone: string;
  country: "CA" | "BZ" | "US" | "GB";
  countryName: string;
};

export const counterHours = { open: "07:00", close: "23:00" } as const;

export const rentalCounters: readonly RentalCounter[] = [
  { code: "YYZ", label: "Toronto Pearson Airport", city: "Toronto", zone: "America/Toronto", country: "CA", countryName: "Canada" },
  { code: "YVR", label: "Vancouver International Airport", city: "Vancouver", zone: "America/Vancouver", country: "CA", countryName: "Canada" },
  { code: "YYC", label: "Calgary International Airport", city: "Calgary", zone: "America/Edmonton", country: "CA", countryName: "Canada" },
  { code: "YUL", label: "Montréal-Trudeau Airport", city: "Montréal", zone: "America/Toronto", country: "CA", countryName: "Canada" },
  { code: "JFK", label: "New York JFK Airport", city: "New York", zone: "America/New_York", country: "US", countryName: "the United States" },
  { code: "MIA", label: "Miami International Airport", city: "Miami", zone: "America/New_York", country: "US", countryName: "the United States" },
  { code: "BZE", label: "Belize City Airport", city: "Belize City", zone: "America/Belize", country: "BZ", countryName: "Belize" },
  { code: "LHR", label: "London Heathrow Airport", city: "London", zone: "Europe/London", country: "GB", countryName: "the United Kingdom" },
];

const byCode = new Map<string, RentalCounter>(rentalCounters.map((counter) => [counter.code, counter]));

/** The counter for a code ("yyz" and " YYZ " both work), or undefined when it is not a rental counter. */
export function rentalCounter(code: string | undefined | null): RentalCounter | undefined {
  return typeof code === "string" ? byCode.get(code.trim().toUpperCase()) : undefined;
}

/** Counters a car picked up at `pickup` may be returned to (same country, pickup included). */
export function dropoffCounters(pickup: string | undefined): RentalCounter[] {
  const from = rentalCounter(pickup);
  return from ? rentalCounters.filter((counter) => counter.country === from.country) : [...rentalCounters];
}

/** Pick-up times on the half hour from opening to closing, as HH:MM. */
export function counterTimes(): string[] {
  const times: string[] = [];
  for (let minutes = 7 * 60; minutes <= 23 * 60; minutes += 30) {
    times.push(`${String(Math.floor(minutes / 60)).padStart(2, "0")}:${String(minutes % 60).padStart(2, "0")}`);
  }
  return times;
}

const wallFormatters = new Map<string, Intl.DateTimeFormat>();

function wallFormatter(zone: string) {
  let formatter = wallFormatters.get(zone);
  if (!formatter) {
    formatter = new Intl.DateTimeFormat("en-CA", {
      timeZone: zone, hourCycle: "h23", year: "numeric", month: "2-digit", day: "2-digit", hour: "2-digit", minute: "2-digit", second: "2-digit",
    });
    wallFormatters.set(zone, formatter);
  }
  return formatter;
}

/** The wall-clock time in `zone` at instant `at`, as YYYY-MM-DDTHH:MM:SS. */
export function wallTime(at: Date, zone: string) {
  const parts = Object.fromEntries(wallFormatter(zone).formatToParts(at).map((part) => [part.type, part.value]));
  return `${parts.year}-${parts.month}-${parts.day}T${parts.hour}:${parts.minute}:${parts.second}`;
}

/**
 * The instant of a local wall time (YYYY-MM-DDTHH:MM[:SS]) in an IANA zone. Two passes settle the
 * offset around a daylight-saving change; a wall time skipped by a clock change returns null.
 */
export function zonedInstant(local: string, zone: string): Date | null {
  const wall = local.length === 16 ? local + ":00" : local;
  const naive = Date.parse(wall + "Z");
  if (!Number.isFinite(naive)) return null;
  let guess = naive;
  for (let pass = 0; pass < 2; pass += 1) {
    const offset = Date.parse(wallTime(new Date(guess), zone) + "Z") - guess;
    guess = naive - offset;
  }
  return wallTime(new Date(guess), zone) === wall ? new Date(guess) : null;
}
