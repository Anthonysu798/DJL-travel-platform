"use client";

import Link from "next/link";
import { useRef, useState, type ReactNode } from "react";
import { useGSAP } from "@gsap/react";
import gsap from "gsap";
import { useCopy } from "#copy";
import { ArrowUpRight, ChevronLeft, ChevronRight, MapPin, Plane } from "@/components/icons";

const destinations = [
  { city: "Paris", country: "France", photo: "paris", from: "YUL", to: "CDG" },
  { city: "Vancouver", country: "Canada", photo: "vancouver", from: "YYZ", to: "YVR" },
  { city: "Tokyo", country: "Japan", photo: "tokyo", from: "YVR", to: "HND" },
  { city: "London", country: "United Kingdom", photo: "london", from: "YYZ", to: "LHR" },
];

export function Postcards({ children }: { children?: ReactNode }) {
  const tx = useCopy();
  const [index, change] = useState(0);
  const current = destinations[index];
  const stage = useRef<HTMLElement>(null);
  const start = useRef<{ x: number; y: number } | null>(null);
  const step = (delta: number) => change((i) => (i + delta + destinations.length) % destinations.length);

  useGSAP(
    () => {
      const motion = gsap.matchMedia();
      motion.add("(prefers-reduced-motion: no-preference)", () => {
        gsap.from(".journal-intro", { y: 12, duration: 0.75, ease: "power3.out" });
        gsap.from(".photo-switch button", { y: 9, stagger: 0.045, duration: 0.5, ease: "power3.out" });
      });
      return () => motion.revert();
    },
    { scope: stage },
  );

  return (
    <section
      className="postcards"
      ref={stage}
      aria-label={tx("Explore destinations")}
      onTouchStart={({ touches }) => {
        start.current = touches.length === 1 ? { x: touches[0].clientX, y: touches[0].clientY } : null;
      }}
      onTouchCancel={() => {
        start.current = null;
      }}
      onTouchEnd={({ changedTouches }) => {
        if (!start.current) return;
        const dx = changedTouches[0].clientX - start.current.x;
        const dy = changedTouches[0].clientY - start.current.y;
        start.current = null;
        if (Math.abs(dx) > Math.max(48, Math.abs(dy) * 1.6)) step(dx < 0 ? 1 : -1);
      }}
    >
      <div className="journal-scenes" aria-hidden>
        {destinations.map(({ photo }, i) => (
          <img
            key={photo}
            src={`/images/journal/${photo}.webp`}
            srcSet={`/images/journal/${photo}-1000.webp 1000w, /images/journal/${photo}.webp 1983w`}
            sizes="(max-width: 1000px) 1000px, (max-width: 1500px) 100vw, 1500px"
            width={1983}
            height={793}
            fetchPriority={i === 0 ? "high" : "low"}
            data-current={i === index}
            alt=""
          />
        ))}
      </div>
      <div className="journal-intro">{children}</div>
      <div className="journal-strip">
        <div
          className="photo-switch"
          role="group"
          aria-label={tx("Explore destinations")}
          onKeyDown={(event) => {
            if (event.key !== "ArrowRight" && event.key !== "ArrowLeft") return;
            event.preventDefault();
            const next =
              (index + (event.key === "ArrowRight" ? 1 : -1) + destinations.length) % destinations.length;
            change(next);
            event.currentTarget.querySelectorAll<HTMLButtonElement>(".journal-thumb")[next].focus();
          }}
        >
          <button
            type="button"
            className="scene-step"
            aria-label={tx("Previous destination")}
            onClick={() => step(-1)}
          >
            <ChevronLeft size={21} aria-hidden />
          </button>
          {destinations.map(({ photo, city }, i) => (
            <button
              type="button"
              key={photo}
              className="journal-thumb"
              aria-label={tx(city)}
              aria-pressed={index === i}
              onClick={() => change(i)}
            >
              <img src={`/images/journal/${photo}-260.webp`} width={260} height={104} alt="" />
            </button>
          ))}
          <button
            type="button"
            className="scene-step"
            aria-label={tx("Next destination")}
            onClick={() => step(1)}
          >
            <ChevronRight size={21} aria-hidden />
          </button>
        </div>
        <div aria-live="polite" aria-atomic="true">
          <Link
            className="print-front"
            prefetch={false}
            href={`/flights?origin=${current.from}&destination=${current.to}`}
          >
            <span className="print-caption" key={current.photo}>
              <strong>
                <MapPin size={18} aria-hidden />
                {tx(current.city)}, {tx(current.country)}
              </strong>
              <span>
                {current.from}
                <Plane size={16} aria-hidden />
                {current.to}
              </span>
            </span>
            <span className="sr-only">{tx("View flights")}</span>
            <ArrowUpRight size={21} aria-hidden />
          </Link>
        </div>
      </div>
    </section>
  );
}
