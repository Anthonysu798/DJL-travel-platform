"use client";
import { useEffect } from "react";

/** Tells the server the browser's time zone, so "today" on My trips and the account is the traveler's today. */
export function TimeZoneCookie() {
  useEffect(() => {
    const zone = Intl.DateTimeFormat().resolvedOptions().timeZone;
    if (!zone || document.cookie.split("; ").includes(`djl_tz=${encodeURIComponent(zone)}`)) return;
    document.cookie = `djl_tz=${encodeURIComponent(zone)}; path=/; max-age=31536000; samesite=lax`;
  }, []);
  return null;
}
