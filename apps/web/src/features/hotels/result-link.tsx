"use client";

import { useCopy } from "#copy";
import Link from "next/link";
import { useEffect, useRef, type ReactNode } from "react";
import { Button } from "@/components/ui/button";
import { resultFocusKey } from "@/lib/search";

let visitedResult: { href: string; searchUrl: string } | null = null;

function currentSearchUrl() {
  return window.location.pathname + window.location.search;
}

// A document link back from the result (for example "Back to results") arrives as a normal navigation.
function cameFrom(path: string) {
  try { return new URL(document.referrer).origin === window.location.origin && new URL(document.referrer).pathname === path; }
  catch { return false; }
}

function restoredNavigation() {
  return (performance.getEntriesByType("navigation")[0] as PerformanceNavigationTiming | undefined)
    ?.type === "back_forward";
}

/** A result's call to action. `label` is its accessible name: the visible text plus what tells this result apart. */
export function ResultLink({href, label, children}: {href: string; label?: string; children: ReactNode}) {
  const tx=useCopy();
  const linkRef = useRef<HTMLAnchorElement>(null);
  const resultPath = href.split("?", 1)[0];

  useEffect(() => {
    let frame: number;
    function restoreFocus(checkBrowserHistory: boolean) {
      const matchesSearch = visitedResult?.href === href && visitedResult.searchUrl === currentSearchUrl();
      let matchesHistory = false;
      if (checkBrowserHistory) {
        try { matchesHistory = sessionStorage.getItem(resultFocusKey) === resultPath; } catch {}
      }
      if (!matchesSearch && !matchesHistory) return;
      cancelAnimationFrame(frame);
      frame = requestAnimationFrame(() => {
        const link = linkRef.current;
        if (!link?.getClientRects().length) return;
        link.focus({preventScroll: true});
        if (document.activeElement !== link) return;
        visitedResult = null;
        try { sessionStorage.removeItem(resultFocusKey); } catch {}
      });
    }

    function pageShown(event: PageTransitionEvent) {
      restoreFocus(event.persisted || restoredNavigation());
    }
    function browserBack() {
      restoreFocus(true);
    }

    restoreFocus(restoredNavigation() || cameFrom(resultPath));
    window.addEventListener("pageshow", pageShown);
    window.addEventListener("popstate", browserBack);
    return () => {
      cancelAnimationFrame(frame);
      window.removeEventListener("pageshow", pageShown);
      window.removeEventListener("popstate", browserBack);
    };
  }, [href, resultPath]);

  return <Button variant="accent" asChild>
    <Link href={href} prefetch={false} ref={linkRef} aria-label={tx(label)} onClick={(event) => {
      if (event.button === 0 && !event.metaKey && !event.ctrlKey && !event.shiftKey && !event.altKey) {
        visitedResult = {href, searchUrl: currentSearchUrl()};
        // Only the public offer path is needed across restored documents.
        // The search query and its values stay out of storage.
        try { sessionStorage.setItem(resultFocusKey, resultPath); } catch {}
      }
    }}>{children}</Link>
  </Button>;
}
