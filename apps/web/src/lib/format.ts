export function money(minor: number, currency: string) {
  const formatter = new Intl.NumberFormat("en-CA", {
    style: "currency", currency, currencyDisplay: "code",
  });
  const fractionDigits = formatter.resolvedOptions().maximumFractionDigits ?? 2;
  return formatter.format(minor / 10 ** fractionDigits);
}

export function text(data: Record<string, unknown>, key: string, fallback = "") {
  return typeof data[key] === "string" ? data[key] : fallback;
}

export function count(data: Record<string, unknown>, key: string) {
  return typeof data[key] === "number" ? data[key] : undefined;
}

export function strings(data: Record<string, unknown>, key: string) {
  const value = data[key];
  return Array.isArray(value) ? value.filter((item): item is string => typeof item === "string") : [];
}

export function dateOnly(value: string) {
  if (!value) return "";
  const date = new Date(value.slice(0, 10) + "T12:00:00Z");
  return Number.isNaN(date.valueOf()) ? value : new Intl.DateTimeFormat("en-CA", {
    month: "short", day: "numeric", year: "numeric", timeZone: "UTC",
  }).format(date);
}

export function airportTime(value: string) {
  if (!value) return "";
  return [dateOnly(value), value.slice(11, 16)].filter(Boolean).join(" · ");
}

/** "Sat, Feb 6, 2027" for a local calendar date ("2027-02-06" or a local date-time); never shifts the day. */
export function humanDate(value: string) {
  if (!/^\d{4}-\d{2}-\d{2}/.test(value)) return value;
  const date = new Date(value.slice(0, 10) + "T12:00:00Z");
  return Number.isNaN(date.valueOf()) ? value : new Intl.DateTimeFormat("en-US", {
    weekday: "short", month: "short", day: "numeric", year: "numeric", timeZone: "UTC",
  }).format(date);
}

/** The zone this browser or device shows times in, e.g. "America/Toronto"; undefined where none is known. */
export function viewerZone() {
  try {
    return Intl.DateTimeFormat().resolvedOptions().timeZone || undefined;
  } catch {
    return undefined;
  }
}

/**
 * A near instant (a quote's expiry) in the traveler's own zone, 24-hour: "16:28 (Toronto time)", or
 * "Mon, Dec 7 · 16:28 (Toronto time)" when it is not today there. A zone with no place name gets no label.
 * Call it on the client only (after mount or after a traveler action): the server does not know the zone.
 */
export function viewerTime(value: string, zone = viewerZone(), now = Date.now()) {
  const date = new Date(value);
  if (!value || Number.isNaN(date.valueOf())) return "";
  for (const timeZone of [zone, undefined]) {
    try {
      const day = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", timeZone });
      const time = new Intl.DateTimeFormat("en-GB", { hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone }).format(date);
      const label = placeZone(timeZone) ? ` (${zonePlace(timeZone)})` : "";
      const today = day.format(date) === day.format(new Date(now));
      return `${today ? time : `${day.format(date)} · ${time}`}${label}`;
    } catch {
      // An unknown zone: use the runtime's own.
    }
  }
  return "";
}

export function duration(minutes: number) {
  return `${Math.floor(minutes / 60)}h ${minutes % 60}m`;
}

/**
 * True for an IANA zone named after a place ("America/Toronto"). "UTC", "EST5EDT" and the "Etc/" zones
 * ("Etc/UTC", "Etc/GMT+5", whose sign is the reverse of the UTC offset) name no place.
 */
export function placeZone(zone?: string): zone is string {
  return !!zone && zone.includes("/") && !zone.startsWith("Etc/");
}

/**
 * "Toronto time" for America/Toronto: a place name, never an IANA id. A missing zone, or one that names no
 * place ("UTC", "Etc/GMT+5"), reads "local time", as on mobile (apps/mobile/lib/core/travel_format.dart).
 */
export function zonePlace(zone?: string) {
  if (!placeZone(zone)) return "local time";
  return zone.slice(zone.lastIndexOf("/") + 1).replaceAll("_", " ") + " time";
}

/**
 * An absolute instant shown as the wall time in a local zone (a counter's, a property's or a departure airport's),
 * 24-hour, e.g. "Sun, Jan 10, 2027 · 10:00 (Toronto time)". A zone that names no place ("Etc/GMT+5") shows its own
 * wall time as "(local time)". With no zone, or one the runtime does not know, the server's own local wall string
 * for this instant (`wall`, e.g. details.cancellationDeadline "2027-01-10T10:00:00") is shown as "(local time)",
 * as on mobile; without one, the instant is shown in this device's own zone, also as "(local time)". Traveler copy
 * never says "UTC" (PM decision 11). An invalid instant shows "".
 */
export function localDeadline(value: string, zone?: string, wall?: string) {
  const date = new Date(value);
  if (!value || Number.isNaN(date.valueOf())) return "";
  const format = (timeZone: string | undefined) => {
    const day = new Intl.DateTimeFormat("en-US", { weekday: "short", month: "short", day: "numeric", year: "numeric", timeZone }).format(date);
    const time = new Intl.DateTimeFormat("en-GB", { hour: "2-digit", minute: "2-digit", hourCycle: "h23", timeZone }).format(date);
    return `${day} · ${time}`;
  };
  if (zone) {
    try {
      return `${format(zone)} (${zonePlace(zone)})`;
    } catch {
      // A zone this runtime does not know: use the server's wall time, else this device's zone.
    }
  }
  if (wall && /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(wall)) return `${humanDate(wall)} · ${wall.slice(11, 16)} (local time)`;
  return `${format(undefined)} (local time)`;
}

/**
 * A local wall time the server already resolved ("2027-02-05T15:00:00") with its zone's place:
 * "Fri, Feb 5, 2027 · 15:00 (Belize time)"; "(local time)" when the zone names no place or is missing.
 * Text that is not a local date-time is returned as sent.
 */
export function localWall(local: string, zone?: string) {
  if (!/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}/.test(local)) return local;
  return `${humanDate(local)} · ${local.slice(11, 16)} (${zonePlace(zone)})`;
}

/** "1 bag", "2 bags", "– bags" when the count is unknown. */
export function plural(value: number | undefined, one: string, many = one + "s") {
  return value === undefined ? `– ${many}` : `${value.toLocaleString("en-CA")} ${value === 1 ? one : many}`;
}

/** " (Toronto time)" for an IANA zone with a place, "" otherwise: a zone label never shows an id or "(UTC)". */
export function zoneSuffix(zone?: string) {
  return placeZone(zone) ? ` (${zonePlace(zone)})` : "";
}
