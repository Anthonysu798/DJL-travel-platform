"use client";

import { endTravelerSession } from "@/lib/browser-session";
import { useCopy } from "@/i18n/client";
import { BrandMark } from "./brand-mark";
import { Button } from "./ui/button";

export function SignOutCover() {
  const tx = useCopy();
  return (
    <>
    <div id="session-return" hidden tabIndex={-1} aria-live="polite" aria-atomic="true">
      <BrandMark />
      <p data-phase="checking" role="status">{tx("Checking…")}</p>
      <div data-phase="idle">
        <p>{tx("Resume this session?")}</p>
        <Button>{tx("Continue")}</Button>
      </div>
      <div data-phase="offline">
        <p role="alert">{tx("Check your connection and try again.")}</p>
        <Button>{tx("Try again")}</Button>
      </div>
    </div>
    <div id="session-transition" hidden tabIndex={-1} aria-live="polite" aria-atomic="true">
      <BrandMark />
      <p role="status">{tx("Signing out…")}</p>
      <div className="retry">
        <p role="alert">{tx("Sign-out is incomplete. Check your connection and try again.")}</p>
        <Button onClick={() => void endTravelerSession()}>{tx("Try again")}</Button>
      </div>
    </div>
    </>
  );
}
