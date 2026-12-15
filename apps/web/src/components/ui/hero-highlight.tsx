"use client";

// Aceternity UI Hero Highlight: a pointer-positioned radial mask over a dot field.
import { motion, useMotionTemplate, useMotionValue, useReducedMotion } from "motion/react";
import { useState, type PointerEvent, type ReactNode } from "react";
import { cn } from "./utils";

export function HeroHighlight({children, className, containerClassName}: {
  children: ReactNode; className?: string; containerClassName?: string;
}) {
  const x = useMotionValue(0);
  const y = useMotionValue(0);
  const mask = useMotionTemplate`radial-gradient(180px circle at ${x}px ${y}px, currentColor, transparent)`;
  const reducedMotion = useReducedMotion();
  const [active,setActive] = useState(false);

  function track(event: PointerEvent<HTMLDivElement>) {
    if (reducedMotion || event.pointerType === "touch") return;
    const rect = event.currentTarget.getBoundingClientRect();
    x.set(event.clientX - rect.left);
    y.set(event.clientY - rect.top);
    if (!active) setActive(true);
  }
  return <div data-slot="hero-highlight" className={cn("relative isolate overflow-hidden",containerClassName)}
    onPointerMove={track} onPointerLeave={() => setActive(false)}>
    <div aria-hidden="true" className="hero-dot-field pointer-events-none absolute inset-0 opacity-[.12]" />
    <motion.div aria-hidden="true" data-slot="hero-highlight-mask"
      className="hero-dot-field pointer-events-none absolute inset-0"
      style={{maskImage:mask,WebkitMaskImage:mask}}
      initial={false} animate={{opacity:active && !reducedMotion ? 0.65 : 0}} transition={{duration:0.16}} />
    <div className={cn("relative",className)}>{children}</div>
  </div>;
}
