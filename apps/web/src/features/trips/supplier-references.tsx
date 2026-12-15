"use client";

// The supplier's own references on the receipt (contract v1.2.6 Trip.supplierReferences): the confirmation code the
// traveler quotes to the airline, property or rental company, and the e-tickets or vouchers it issued. Rows use the trip
// facts' reference row design, each with a copy action. References never go into URLs, logs or analytics.
import { useCopy } from "#copy";
import { useEffect, useRef, useState } from "react";
import type { SupplierReferences } from "@contract";
import { Button } from "@/components/ui/button";
import { Check, Copy } from "@/components/icons";
import { productForKind } from "@/lib/products";

const documentLabels: Record<string, string> = { e_ticket: "E-ticket", voucher: "Voucher" };

/** The row label for a kind's confirmation code (product registry copy); a kind added later reads "Supplier reference". */
export const confirmationLabel = (kind: string) => productForKind(kind).copy.confirmationLabel ?? "Supplier reference";

/** One row per reference: the code first, then each document numbered within its type when there is more than one. */
export function referenceRows(kind: string, references: SupplierReferences | undefined) {
  if (!references) return [];
  const rows: { label: string; value: string }[] = [];
  if (references.confirmationCode) rows.push({ label: confirmationLabel(kind), value: references.confirmationCode });
  const counts = new Map<string, number>();
  for (const document of references.documents) counts.set(document.type, (counts.get(document.type) ?? 0) + 1);
  const seen = new Map<string, number>();
  for (const document of references.documents) {
    const base = documentLabels[document.type] ?? "Document";
    const index = (seen.get(document.type) ?? 0) + 1;
    seen.set(document.type, index);
    rows.push({ label: (counts.get(document.type) ?? 0) > 1 ? `${base} ${index}` : base, value: document.reference });
  }
  return rows;
}

function CopyReference({ label, value }: { label: string; value: string }) {
  const tx=useCopy();
  const [copied, setCopied] = useState(false);
  const timer = useRef<ReturnType<typeof setTimeout> | undefined>(undefined);
  useEffect(() => () => clearTimeout(timer.current), []);
  async function copy() {
    try {
      await navigator.clipboard.writeText(value);
    } catch {
      return; // Clipboard unavailable: the reference stays on screen to select.
    }
    setCopied(true);
    clearTimeout(timer.current);
    timer.current = setTimeout(() => setCopied(false), 2000);
  }
  const lower = label.charAt(0).toLowerCase() + label.slice(1);
  return <>
    <Button type="button" variant="ghost" size="sm" className="reference-copy" onClick={copy} aria-label={tx.msg("Copy {0}",lower)}>
      {copied ? <Check data-icon="inline-start" aria-hidden /> : <Copy data-icon="inline-start" aria-hidden />}{tx(copied ? "Copied" : "Copy")}
    </Button>
    <span className="sr-only" role="status">{tx(copied ? `${label} copied` : "")}</span>
  </>;
}

export function SupplierReferenceRows({ kind, references }: { kind: string; references?: SupplierReferences }) {
  const tx=useCopy();
  return <>{referenceRows(kind, references).map(({ label, value }) => <div key={label}>
    <dt>{tx(label)}</dt>
    <dd className="reference-row"><span className="reference">{value}</span><CopyReference label={tx(label)} value={value} /></dd>
  </div>)}</>;
}
