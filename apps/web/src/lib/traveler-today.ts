import { cookies } from "next/headers";

/** The cookie the browser sets with its IANA time zone (components/time-zone-cookie.tsx). */
export const timeZoneCookie = "djl_tz";
/** The site's home zone, used until the browser has told us its own. */
export const defaultTimeZone = "America/Toronto";

export function validTimeZone(zone: string | undefined): string | undefined {
  if (!zone || zone.length > 64) return undefined;
  try {
    new Intl.DateTimeFormat("en-CA", { timeZone: zone });
    return zone;
  } catch {
    return undefined;
  }
}

/** Today's calendar date (YYYY-MM-DD) in `zone`. */
export function dateIn(zone: string, now = new Date()) {
  return new Intl.DateTimeFormat("en-CA", { timeZone: zone, year: "numeric", month: "2-digit", day: "2-digit" }).format(now);
}

/**
 * Today for the traveler, not for the server: the browser's own zone when it has sent one, else the site's home
 * zone. A UTC date runs a day ahead every evening in the Americas and moves trips between upcoming and past.
 */
export async function travelerToday(now = new Date()) {
  let saved: string | undefined;
  try {
    saved = (await cookies()).get(timeZoneCookie)?.value;
  } catch {
    // Outside a request (unit tests, static rendering) there is no browser zone to read.
  }
  const zone = validTimeZone(saved) ?? defaultTimeZone;
  return dateIn(zone, now);
}
