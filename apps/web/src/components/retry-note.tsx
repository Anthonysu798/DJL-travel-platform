"use client";

import { useCopy } from "#copy";
import { retryCopy } from "@/lib/http";
import type { RetryCountdown } from "@/lib/use-retry-countdown";

/**
 * The visible Retry-After countdown (the disabled control's description) and a polite live region that is
 * always in the page. The visible line ticks every second but is not live; the live region says
 * "Retry paused. Try again in …" once when the wait starts and is emptied when it ends.
 */
export function RetryNote({ id, retry, className }: { id: string; retry: RetryCountdown; className?: string }) {
  const tx=useCopy();
  return <>
    {retry.waiting && <p className={className} id={id}>{tx(retryCopy(retry.seconds))}</p>}
    <span className="sr-only" aria-live="polite" aria-atomic="true" data-slot="retry-announcement">{tx(retry.announcement)}</span>
  </>;
}
