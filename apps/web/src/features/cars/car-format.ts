// View-model helpers for car offers and trips. Every value comes from the server's CarDetails; these only
// turn codes into words and wall times into readable labels. Prices are never computed here.
import { count, money, text } from "@/lib/format";
import { driverAgeBands } from "./search-validation";

export const vehicleClasses = [
  { value: "economy", label: "Economy" },
  { value: "compact", label: "Compact" },
  { value: "midsize", label: "Midsize" },
  { value: "fullsize", label: "Full-size" },
  { value: "suv", label: "SUV" },
  { value: "premium", label: "Premium" },
  { value: "minivan", label: "Minivan" },
] as const;

export const rentalSuppliers = [
  { value: "maple_drive", label: "Maple Drive" },
  { value: "northbound", label: "Northbound Rentals" },
  { value: "harbour", label: "Harbour Car Hire" },
] as const;

export const seatOptions = [
  { value: "4", label: "4 or more" },
  { value: "5", label: "5 or more" },
  { value: "7", label: "7 or more" },
] as const;

export const carSortOptions = [
  { value: "", label: "Recommended" },
  { value: "price", label: "Lowest total" },
  { value: "price_desc", label: "Highest total" },
] as const;

export function vehicleClassLabel(value: string) {
  return vehicleClasses.find((item) => item.value === value)?.label ?? value;
}

export function transmissionLabel(value: string) {
  return value === "manual" ? "Manual" : value === "automatic" ? "Automatic" : value;
}

export function counterLabel(value: string) {
  return value === "shuttle" ? "Free shuttle to the lot" : value === "in_terminal" ? "Counter in the terminal" : value;
}

export function ageBandLabel(value: string) {
  return driverAgeBands.find((band) => band.value === value)?.label ?? value;
}

/** "Unlimited km" or "600 km included". */
export function mileageLabel(details: Record<string, unknown>) {
  const km = count(details, "includedKm");
  return text(details, "mileage") === "limited" && km !== undefined ? `${km.toLocaleString("en-CA")} km included` : "Unlimited km";
}

const dayLabel = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", timeZone: "UTC" });
const longDay = new Intl.DateTimeFormat("en-US", { weekday: "long", month: "long", day: "numeric", year: "numeric", timeZone: "UTC" });

/** "Mon, Jan 11 · 10:00" for a local wall time "2027-01-11T10:00:00" (no zone conversion). */
export function wallLabel(local: string, long = false) {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(local)) return local;
  const day = new Date(local.slice(0, 10) + "T12:00:00Z");
  return `${(long ? longDay : dayLabel).format(day)} · ${local.slice(11, 16)}`;
}

export function rentalDays(details: Record<string, unknown>) {
  return count(details, "rentalDays") ?? 1;
}

export function daysLabel(days: number) {
  return days === 1 ? "1 day" : `${days} days`;
}

/**
 * An amount paid or held at the counter (the deposit, extra kilometres). Counter amounts are always in
 * details.depositCurrency, which can differ from the offer currency; without it there is no safe label.
 */
export function counterMoney(details: Record<string, unknown>, field: "depositMinor" | "extraKmMinor") {
  const amount = count(details, field);
  const currency = text(details, "depositCurrency");
  return amount !== undefined && currency ? money(amount, currency) : "";
}

/** The counter deposit, held on a card at pick-up and never charged online. */
export function depositLabel(details: Record<string, unknown>) {
  return counterMoney(details, "depositMinor");
}

export function isOneWay(details: Record<string, unknown>) {
  return !!text(details, "dropoff") && text(details, "dropoff") !== text(details, "pickup");
}

/** The search values that rebuild this offer on the server (quote and checkout links). */
export function carQueryFromDetails(details: Record<string, unknown>) {
  const pickupLocal = text(details, "pickupLocal");
  const dropoffLocal = text(details, "dropoffLocal");
  return {
    pickup: text(details, "pickup"),
    dropoff: text(details, "dropoff") || text(details, "pickup"),
    pickupDate: pickupLocal.slice(0, 10) || text(details, "startDate"),
    pickupTime: pickupLocal.slice(11, 16),
    dropoffDate: dropoffLocal.slice(0, 10) || text(details, "endDate"),
    dropoffTime: dropoffLocal.slice(11, 16),
    driverAge: text(details, "driverAgeBand") || undefined,
  };
}
