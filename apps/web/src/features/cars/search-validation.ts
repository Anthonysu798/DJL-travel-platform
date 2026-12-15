// Client mirror of the server's car search rules (services/api/src/integrations/travel/kinds/car.mjs and
// services/api/src/validation/dates.mjs). The server stays authoritative; these pure functions give the
// traveler the same answer before the request, as one plain-language message under the search bar.
import { isIsoDate, type SearchProblem, type SearchValues } from "@/features/hotels/search-validation";
import { rentalMessages } from "@/lib/field-messages";
import { counterHours, rentalCounter, wallTime, zonedInstant } from "@/lib/rental-locations";

export const driverAgeBands = [
  { value: "21_24", label: "21–24" },
  { value: "25_69", label: "25–69" },
  { value: "70_plus", label: "70+" },
] as const;
export const defaultDriverAge = "25_69";
export const maxRentalDays = 30;
/** The API's booking horizon: 550 days from today in the zone whose calendar runs last. */
export const maxAheadDays = 550;
const latestZone = "Etc/GMT+12";
const dayMs = 86_400_000;
const timePattern = /^(?:[01]\d|2[0-3]):[0-5]\d$/;

/** Search keys the car search form owns (in URL order). */
export const carSearchKeys = ["pickup", "dropoff", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime", "driverAge"] as const;
/** Results filters kept across a new search. */
export const carFilterKeys = ["vehicleClass", "transmission", "supplier", "seats", "refundable", "sort"] as const;
export const carRequiredFields = ["pickup", "pickupDate", "pickupTime", "dropoffDate", "dropoffTime"] as const;

const missingNames: Record<string, string> = {
  pickup: "a pick-up location", pickupDate: "a pick-up date", pickupTime: "a pick-up time",
  dropoffDate: "a drop-off date", dropoffTime: "a drop-off time",
};

export const carMessages = {
  date: "Enter a valid date.",
  time: "Enter a valid local time (HH:MM).",
  pickup: "Choose a supported pick-up location.",
  dropoff: "Choose a supported drop-off location.",
  // Shared with the mobile app in the API's wording (lib/field-messages.ts, PM decision 40).
  country: rentalMessages.sameCountry,
  age: rentalMessages.driverAge,
  hours: rentalMessages.counterHours,
  horizon: rentalMessages.horizon,
  past: rentalMessages.futurePickup,
  order: rentalMessages.dropoffOrder,
  length: rentalMessages.rentalLength,
  clock: rentalMessages.clockChange,
} as const;

function list(items: string[]) {
  return items.length < 2 ? items.join("") : `${items.slice(0, -1).join(", ")} and ${items.at(-1)}`;
}

/** One message naming every empty required field, e.g. "Choose a pick-up location and a drop-off date." */
export function carMissingProblem(values: SearchValues): SearchProblem | null {
  const missing = carRequiredFields.filter((name) => !values[name]?.trim());
  if (!missing.length) return null;
  return { message: `Choose ${list(missing.map((name) => missingNames[name]))}.`, fields: [...missing], missing: true };
}

/** Trims values, upper-cases counter codes and drops empty values and a drop-off equal to the pick-up. */
export function normalizeCarSearch(entries: Iterable<[string, string]>) {
  const data = new URLSearchParams();
  for (const [key, value] of entries) {
    const trimmed = value.trim();
    if (!trimmed) continue;
    data.set(key, key === "pickup" || key === "dropoff" ? trimmed.toUpperCase() : trimmed);
  }
  if (data.get("dropoff") && data.get("dropoff") === data.get("pickup")) data.delete("dropoff");
  return data;
}

/** Started 24-hour periods between two instants (72h = 3 days, 72h01m = 4 days). */
export function rentalDaysBetween(pickupAt: Date, dropoffAt: Date) {
  return Math.ceil((dropoffAt.getTime() - pickupAt.getTime()) / dayMs);
}

function plusDays(date: string, days: number) {
  return new Date(Date.parse(date + "T00:00:00Z") + days * dayMs).toISOString().slice(0, 10);
}

/**
 * Checks a normalized car search the way the API will and returns the first problem, or null when the
 * search can run. `now` is the current instant; each counter's own zone decides what "future" means.
 */
export function validateCarSearch(values: SearchValues, now: Date): SearchProblem | null {
  const missing = carMissingProblem(values);
  if (missing) return missing;
  const { pickup, pickupDate, pickupTime, dropoffDate, dropoffTime, driverAge } = values as Record<string, string | undefined>;
  const dropoff = values.dropoff || pickup;

  const badDates = [...(isIsoDate(pickupDate) ? [] : ["pickupDate"]), ...(isIsoDate(dropoffDate) ? [] : ["dropoffDate"])];
  if (badDates.length) return { message: carMessages.date, fields: badDates };
  const badTimes = [...(timePattern.test(pickupTime!) ? [] : ["pickupTime"]), ...(timePattern.test(dropoffTime!) ? [] : ["dropoffTime"])];
  if (badTimes.length) return { message: carMessages.time, fields: badTimes };

  const from = rentalCounter(pickup);
  if (!from) return { message: carMessages.pickup, fields: ["pickup"] };
  const to = rentalCounter(dropoff);
  if (!to) return { message: carMessages.dropoff, fields: ["dropoff"] };
  // The API's wording, which the mobile app shows too (PM decision 40); the form's rules list names the country.
  if (from.country !== to.country) return { message: carMessages.country, fields: ["dropoff"] };
  if (driverAge && !driverAgeBands.some((band) => band.value === driverAge)) return { message: carMessages.age, fields: ["driverAge"] };
  if (pickupTime! < counterHours.open || pickupTime! > counterHours.close) return { message: carMessages.hours, fields: ["pickupTime"] };

  const horizon = plusDays(wallTime(now, latestZone).slice(0, 10), maxAheadDays);
  if (pickupDate! > horizon) return { message: carMessages.horizon, fields: ["pickupDate"] };
  if (dropoffDate! > plusDays(horizon, maxRentalDays + 1)) return { message: carMessages.horizon, fields: ["dropoffDate"] };

  const pickupAt = zonedInstant(`${pickupDate}T${pickupTime}`, from.zone);
  if (!pickupAt) return { message: carMessages.clock, fields: ["pickupTime"] };
  const dropoffAt = zonedInstant(`${dropoffDate}T${dropoffTime}`, to.zone);
  if (!dropoffAt) return { message: carMessages.clock, fields: ["dropoffTime"] };
  if (pickupAt.getTime() <= now.getTime()) return { message: carMessages.past, fields: ["pickupDate", "pickupTime"] };
  if (dropoffAt.getTime() <= pickupAt.getTime()) return { message: carMessages.order, fields: ["dropoffDate", "dropoffTime"] };
  if (rentalDaysBetween(pickupAt, dropoffAt) > maxRentalDays) return { message: carMessages.length, fields: ["dropoffDate"] };
  return null;
}

/** Whether a query holds a complete car search (anything less shows the search prompt, not results). */
export function hasCarSearch(values: SearchValues) {
  return carRequiredFields.every((name) => !!values[name]?.trim());
}

/**
 * The search-bar inputs a server refusal names (Error.error.field on a 4xx from GET /v1/cars). The API may
 * use the generic date names (startDate, endDate) or the car names; unknown or missing fields map to none.
 */
const serverFields: Record<string, string> = {
  pickup: "pickup", dropoff: "dropoff",
  pickupDate: "pickupDate", startDate: "pickupDate", dropoffDate: "dropoffDate", endDate: "dropoffDate",
  pickupTime: "pickupTime", dropoffTime: "dropoffTime", driverAge: "driverAge",
};

/** A server refusal as an inline search problem on the named input, or null when it names no input. */
export function carServerProblem(field: string | undefined, message: string): SearchProblem | null {
  const name = field && Object.hasOwn(serverFields, field) ? serverFields[field] : undefined;
  return name && message ? { message, fields: [name] } : null;
}
