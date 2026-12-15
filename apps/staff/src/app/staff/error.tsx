"use client";

import { useCopy } from "#copy";
import { Button } from "@/components/ui/button";
import { StaffFeedback } from "@/features/workspace/staff-feedback";
import { StatePanel } from "@/features/workspace/unavailable";

export default function StaffError({reset}: {reset: () => void}) {
  const tx=useCopy();
  return <StatePanel title={tx("Workspace unavailable")}>
    <StaffFeedback error>{tx("The staff service could not be reached.")}</StaffFeedback>
    <Button className="w-fit" onClick={reset}>{tx("Try again")}</Button>
  </StatePanel>;
}
