"use client";

import { useCopy } from "#copy";
import { WifiOff } from "@/components/icons";
import { Button } from "@/components/ui/button";
import { TravelerNotice } from "@/components/traveler-notice";

export default function ErrorPage({ reset }: { reset: () => void }) {
  const tx=useCopy();
  return <div className="wrap page">
    <div className="empty-state">
      <span className="trip-icon"><WifiOff size={26} aria-hidden /></span>
      <h1 className="section-title">{tx("Temporarily unavailable")}</h1>
      <TravelerNotice role="alert">{tx("Check your connection and try again.")}</TravelerNotice>
      <Button variant="accent" onClick={reset}>{tx("Try again")}</Button>
    </div>
  </div>;
}
