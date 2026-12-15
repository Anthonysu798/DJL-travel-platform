"use client";

import { useCallback, useEffect, useState } from "react";
import { retryCopy } from "./http";

/**
 * A Retry-After countdown. start(seconds) begins it; `seconds` counts down once a second and is 0 when the
 * traveler may try again. Controls that send the refused request stay disabled while `waiting` is true.
 * `announcement` is the text for a polite live region: set once when the wait starts ("Retry paused. Try
 * again in 30 seconds.") and cleared when it ends, so a screen reader hears the pause once, not every tick.
 */
export function useRetryCountdown() {
  const [until, setUntil] = useState(0);
  const [seconds, setSeconds] = useState(0);
  const [announcement, setAnnouncement] = useState("");

  useEffect(() => {
    if (!until) return;
    const tick = () => {
      const left = Math.max(0, Math.ceil((until - Date.now()) / 1000));
      setSeconds(left);
      if (left === 0) { setUntil(0); setAnnouncement(""); }
    };
    tick();
    const timer = setInterval(tick, 1000);
    return () => clearInterval(timer);
  }, [until]);

  const start = useCallback((wait: number | undefined) => {
    if (!wait || wait <= 0) return false;
    setSeconds(wait);
    setUntil(Date.now() + wait * 1000);
    setAnnouncement(`Retry paused. ${retryCopy(wait)}`);
    return true;
  }, []);
  const clear = useCallback(() => { setUntil(0); setSeconds(0); setAnnouncement(""); }, []);

  return { seconds, waiting: seconds > 0, announcement, start, clear };
}

export type RetryCountdown = ReturnType<typeof useRetryCountdown>;
