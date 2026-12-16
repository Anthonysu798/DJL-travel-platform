"use client";
import { useState, type ReactNode } from "react";
import { useCopy } from "#copy";

/**
 * On a phone the results come first: the filter form folds behind one button under the panel heading. On wider
 * screens the button is hidden and the form is always shown beside the results.
 */
export function PhoneFilters({ heading, children }: { heading: ReactNode; children: ReactNode }) {
  const tx = useCopy();
  const [open, setOpen] = useState(false);
  return <>
    <div className="filter-head">
      {heading}
      <button type="button" className="filter-toggle" aria-expanded={open} aria-controls="filter-body"
        onClick={() => setOpen((value) => !value)}>
        {tx(open ? "Hide filters" : "Show filters")}
      </button>
    </div>
    <div id="filter-body" className="filter-body" data-open={open || undefined}>{children}</div>
  </>;
}
