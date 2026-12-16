"use client";

import { useCopy } from "#copy";
import { useEffect, useState } from "react";
import Link from "next/link";
import { ArrowRight } from "@/components/icons";
import { Button } from "@/components/ui/button";

/**
 * A compact price summary fixed to the bottom of a detail page on phone and tablet widths, where the full
 * price card sits at the end of a long page. It shows only while that card is still below the viewport
 * (so it never sits over the card or the footer), and while hidden it is inert: no focus, no reading.
 * globals.css hides it on the desktop layout, where the price card stays in view beside the content.
 * Its link goes to the same checkout as the card's "Continue to checkout" but has its own, shorter name
 * ("Continue"), so the page never has two links with one name. The price itself is checked once, on checkout.
 */
export function DetailPriceBar({ total, note, href, cardId }: { total: string; note: string; href: string; cardId: string }) {
  const tx=useCopy();
  const [shown, setShown] = useState(false);

  useEffect(() => {
    const card = document.getElementById(cardId);
    if (!card || typeof IntersectionObserver === "undefined") return;
    const observer = new IntersectionObserver(([entry]) => {
      setShown(!entry.isIntersecting && entry.boundingClientRect.top > 0);
    });
    observer.observe(card);
    return () => observer.disconnect();
  }, [cardId]);

  return <div className="detail-price-bar" role="region" aria-label={tx("Price summary")} data-shown={shown || undefined} inert={!shown}>
    <div className="detail-price-bar-inner">
      <p className="detail-price-bar-total"><strong className="tabular">{tx(total)}</strong><span>{tx(note)}</span></p>
      <Button asChild variant="accent" size="lg" className="min-h-12">
        <Link href={href}>{tx("Continue")} <ArrowRight data-icon="inline-end" aria-hidden /></Link>
      </Button>
    </div>
  </div>;
}
