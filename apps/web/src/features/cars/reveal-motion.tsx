"use client";

import { useRef, type ReactNode } from "react";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { useGSAP } from "@gsap/react";

gsap.registerPlugin(ScrollTrigger, useGSAP);

// Editorial reveal for car discovery (the counter grid on /cars and the home page's car band). Content is
// visible by default; motion runs only without a reduced-motion preference and uses opacity and transform
// only, so items waiting to be revealed stay focusable. Focus inside an item reveals it at once.
export function RevealMotion({ children, className }: { children: ReactNode; className?: string }) {
  const root = useRef<HTMLDivElement>(null);

  useGSAP(() => {
    const media = gsap.matchMedia();
    media.add("(prefers-reduced-motion: no-preference)", () => {
      const items = gsap.utils.toArray<HTMLElement>("[data-car-reveal]", root.current);
      if (!items.length) return;
      gsap.set(items, { opacity: 0, y: 28 });
      ScrollTrigger.batch(items, {
        start: "top 92%", once: true,
        onEnter: (batch) => gsap.to(batch, { opacity: 1, y: 0, duration: .9, ease: "expo.out", stagger: .06, overwrite: true }),
      });
      const reveal = (event: FocusEvent) => {
        const item = (event.target as Element | null)?.closest?.("[data-car-reveal]");
        if (item) gsap.to(item, { opacity: 1, y: 0, duration: .2, ease: "power1.out", overwrite: true });
      };
      const element = root.current;
      element?.addEventListener("focusin", reveal);
      return () => element?.removeEventListener("focusin", reveal);
    });
    return () => media.revert();
  }, { scope: root });

  return <div ref={root} className={className}>{children}</div>;
}
