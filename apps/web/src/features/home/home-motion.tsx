"use client";

import { useRef, type ReactNode } from "react";
import gsap from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { useGSAP } from "@gsap/react";

gsap.registerPlugin(ScrollTrigger, useGSAP);

// The home page's motion. One authored moment (the headline rising over the cove), then quiet scroll reveals and image parallax.
// Content is visible by default; motion only runs when the visitor has not asked for reduced motion.
// Motion uses opacity and transform only (never visibility or autoAlpha), so content waiting to be
// revealed stays focusable and in the accessibility tree; keyboard focus inside it reveals it at once.
export function HomeMotion({ children }: { children: ReactNode }) {
  const root = useRef<HTMLDivElement>(null);

  useGSAP(() => {
    const media = gsap.matchMedia();
    media.add("(prefers-reduced-motion: no-preference)", () => {
      const ease = "expo.out";
      const intro = gsap.timeline({ defaults: { ease } });
      intro
        .fromTo("[data-hero-image]", { scale: 1.14 }, { scale: 1, duration: 2.2 })
        .fromTo("[data-hero-word]", { y: 0, yPercent: 112 }, { y: 0, yPercent: 0, duration: 1.2, stagger: .09 }, .1)
        .fromTo("[data-hero-float]", { opacity: 0, y: 32, scale: .94, filter: "blur(8px)" },
          { opacity: 1, y: 0, scale: 1, filter: "blur(0px)", duration: 1.1, stagger: .14 }, .7);
      root.current?.setAttribute("data-motion", "");

      const hero = { trigger: "[data-hero]", start: "top top", end: "bottom top", scrub: true };
      gsap.to("[data-hero-image]", { yPercent: 14, ease: "none", scrollTrigger: hero });
      gsap.to("[data-hero-copy]", { yPercent: -18, opacity: .35, ease: "none", scrollTrigger: hero });
      // Reveals slide only: fading text in would leave it below contrast minimums while it waits.
      gsap.set("[data-reveal]", { y: 16 });
      ScrollTrigger.batch("[data-reveal]", {
        start: "top 90%", once: true,
        onEnter: (items) => gsap.to(items, { y: 0, duration: 1, ease, stagger: .08, overwrite: true }),
      });
      // A keyboard user can Tab into a tile before it scrolls into view: show it immediately.
      const reveal = (event: FocusEvent) => {
        const item = (event.target as Element | null)?.closest?.("[data-reveal]");
        if (item) gsap.to(item, { y: 0, duration: .2, ease: "power1.out", overwrite: true });
      };
      root.current?.addEventListener("focusin", reveal);

      gsap.utils.toArray<HTMLElement>("[data-parallax]").forEach((image) => {
        gsap.fromTo(image, { yPercent: -7 }, {
          yPercent: 7, ease: "none",
          scrollTrigger: { trigger: image.parentElement, start: "top bottom", end: "bottom top", scrub: true },
        });
      });

      gsap.utils.toArray<HTMLElement>("[data-route-line]").forEach((line) => {
        gsap.fromTo(line, { scaleX: 0 }, { scaleX: 1, duration: 1.2, ease, scrollTrigger: { trigger: line, start: "top 92%", once: true } });
      });

      const element = root.current;
      return () => {
        element?.removeEventListener("focusin", reveal);
        element?.removeAttribute("data-motion");
      };
    });
    return () => media.revert();
  }, { scope: root });

  return <div ref={root} className="home-motion">{children}</div>;
}
