"use client";

import { useEffect, useRef, useState } from "react";

/** The largest delay setTimeout honours (about 24.8 days); a longer one would fire at once. */
export const maxTimerDelay = 2 ** 31 - 1;

/** The instant as epoch milliseconds, or NaN when it is missing or not a date. */
const instantOf = (instant: string | undefined) => instant ? Date.parse(instant) : Number.NaN;

/**
 * Re-renders the caller once `instant` is reached, so a page left open never keeps showing terms that
 * ended while it was open (a cancellation deadline, a quote's expiry). One timer at a time: a deadline more
 * than 2^31-1 ms away is reached in capped steps. The timer is cleared on unmount or when the instant changes.
 * `onReach` runs once when the instant is reached (or on mount, if it already has been).
 * Returns whether the instant has been reached, read at render (at the deadline itself it has).
 */
export function useDeadline(instant: string | undefined, onReach?: () => void) {
  const at = instantOf(instant);
  const [, setTick] = useState(0);
  const reach = useRef(onReach);
  useEffect(() => { reach.current = onReach; });
  useEffect(() => {
    if (!Number.isFinite(at)) return;
    let timer: ReturnType<typeof setTimeout> | undefined;
    let reached = false;
    const arm = () => {
      clearTimeout(timer);
      timer = undefined;
      if (reached) return;
      const left = at - Date.now();
      if (left <= 0) {
        reached = true;
        setTick((tick) => tick + 1);
        reach.current?.();
        return;
      }
      timer = setTimeout(arm, Math.min(left, maxTimerDelay));
    };
    // A device that slept (or whose clock was corrected) moves Date.now() without running the pending timer, which
    // would then fire late by the time slept: check again whenever the page is shown or focused.
    const recheck = () => { if (document.visibilityState !== "hidden") arm(); };
    document.addEventListener("visibilitychange", recheck);
    window.addEventListener("focus", recheck);
    window.addEventListener("pageshow", recheck);
    // Never synchronously inside the effect: an instant already reached is handled on the next task.
    timer = setTimeout(arm, Math.max(0, Math.min(at - Date.now(), maxTimerDelay)));
    return () => {
      clearTimeout(timer);
      document.removeEventListener("visibilitychange", recheck);
      window.removeEventListener("focus", recheck);
      window.removeEventListener("pageshow", recheck);
    };
  }, [at]);
  return Number.isFinite(at) && at <= Date.now();
}
