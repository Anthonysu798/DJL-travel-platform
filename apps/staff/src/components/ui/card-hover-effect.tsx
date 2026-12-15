"use client";

// Aceternity UI Card Hover Effect, composed with DJL's shadcn/ui Card. A lemon glow slides
// between tiles on hover or focus; it is decorative and absent under reduced motion.
import { useCopy } from "#copy";
import { AnimatePresence, LayoutGroup, motion, useReducedMotion } from "motion/react";
import { useId, useState, type ReactNode } from "react";
import { ArrowUpRight } from "@/components/icons";
import { Card, CardContent, CardDescription, CardTitle } from "./card";

type HoverItem = {
  title: string;
  link: string;
  description?: string;
  icon?: ReactNode;
  meta?: ReactNode;
  ariaLabel?: string;
};

export function HoverEffect({ items, className }: { items: HoverItem[]; className?: string }) {
  const tx=useCopy();
  const [hovered, setHovered] = useState<string | null>(null);
  const [focused, setFocused] = useState<string | null>(null);
  const reducedMotion = useReducedMotion();
  const groupId = useId();

  return <LayoutGroup id={groupId}>
    <div data-slot="hover-cards" className={className}>
      {items.map(item => <a
        key={item.link}
        href={item.link}
        aria-label={tx(item.ariaLabel)}
        data-slot="hover-card-link"
        onMouseEnter={() => setHovered(item.link)}
        onMouseLeave={() => setHovered(null)}
        onFocus={() => setFocused(item.link)}
        onBlur={() => setFocused(null)}
        className="group"
      >
        <AnimatePresence initial={false}>
          {!reducedMotion && (hovered ?? focused) === item.link && (
            <motion.span
              aria-hidden="true" data-slot="hover-card-glow" layoutId="hoverBackground"
              initial={{ opacity: 0 }} animate={{ opacity: 1 }} exit={{ opacity: 0 }}
              transition={{ opacity: { duration: 0.15 }, layout: { type: "spring", stiffness: 420, damping: 38 } }}
            />
          )}
        </AnimatePresence>
        <Card className="module-tile">
          <CardContent className="module-tile-body">
            <div className="module-tile-top">
              {item.icon && <span aria-hidden="true" className="module-tile-icon">{tx(item.icon)}</span>}
              <ArrowUpRight aria-hidden="true" size={18} className="module-tile-go" />
            </div>
            <div className="module-tile-text">
              <CardTitle className="module-tile-title">{tx(item.title)}</CardTitle>
              {item.description && <CardDescription>{tx(item.description)}</CardDescription>}
            </div>
            {tx(item.meta)}
          </CardContent>
        </Card>
      </a>)}
    </div>
  </LayoutGroup>;
}
