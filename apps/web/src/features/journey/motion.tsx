"use client";

import { useRef, type ReactNode } from "react";
import gsap from "gsap";
import { useGSAP } from "@gsap/react";

gsap.registerPlugin(useGSAP);
export function JourneyMotion({ children, className = "" }: { children: ReactNode; className?: string }) {
  const root = useRef<HTMLDivElement>(null);
  useGSAP(
    () => {
      const media = gsap.matchMedia();
      media.add("(prefers-reduced-motion: no-preference)", () => {
        const frame = root.current;
        if (!frame) return;
        const photo = frame.querySelector("[data-photo]");
        const parts = frame.querySelectorAll("[data-arrival]");
        if (photo) gsap.from(photo, { scale: 1.065, duration: 1.55, ease: "power3.out", clearProps: "transform" });
        if (parts.length)
          gsap.from(parts, {
            y: 18,
            opacity: 0.48,
            stagger: 0.075,
            duration: 0.66,
            ease: "power3.out",
            clearProps: "transform,opacity",
          });
      });
      return () => media.revert();
    },
    { scope: root },
  );
  return (
    <div ref={root} className={className}>
      {children}
    </div>
  );
}
