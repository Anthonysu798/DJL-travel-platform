"use client";

import { useCopy } from "#copy";
import { useEffect, useState } from "react";
import { watchSessionReturn } from "../../../../../packages/browser-session/return";
import { Skeleton } from "@/components/ui/skeleton";
import { Unavailable } from "./unavailable";

type Session = { alias: string; role: string; audience: string };

// Shapes of the page that is about to appear: a title and three queue rows.
export function AccessCheckPlaceholder() {
  const tx=useCopy();
  return <div role="status" className="staff-content session-placeholder">
    <p className="session-placeholder-text">{tx("Checking staff access…")}</p>
    <Skeleton className="h-9 w-56 max-w-full" aria-hidden />
    <div className="session-placeholder-rows" aria-hidden="true">
      <Skeleton className="skeleton-row" />
      <Skeleton className="skeleton-row" />
      <Skeleton className="skeleton-row" />
    </div>
  </div>;
}

export function SessionGuard({ session, children }: {session: Session; children: React.ReactNode}) {
  const tx=useCopy();
  const [ready, setReady] = useState(false);
  const [denied, setDenied] = useState(false);

  useEffect(() => {
    if (!ready || denied) return;
    return watchSessionReturn({ alias: session.alias, role: session.role, audience: "staff" }, () => {
      document.body.inert = true;
      document.body.hidden = true;
      window.location.replace("/staff");
    });
  }, [ready, denied, session.alias, session.role]);

  useEffect(() => {
    let current = true;
    async function verify() {
      try {
        const result = await fetch("/backend/v1/session", { cache: "no-store", credentials: "same-origin" });
        const identity = result.ok ? await result.json() : null;
        if (!identity || identity.alias !== session.alias || identity.role !== session.role || identity.audience !== "staff") {
          throw new Error("Session unavailable");
        }
        if (current) setReady(true);
      } catch {
        if (current) setDenied(true);
      }
    }
    void verify();
    return () => { current = false; };
  }, [session.alias, session.role]);

  if (denied) return <main className="staff-content session-placeholder" id="staff-main" tabIndex={-1}><Unavailable linkText={tx("Return to sign-in")} /></main>;
  return <>
    {!ready && <AccessCheckPlaceholder />}
    <div data-staff-protected="" hidden={!ready} style={!ready ? {display:"none"} : undefined}>{children}</div>
  </>;
}
