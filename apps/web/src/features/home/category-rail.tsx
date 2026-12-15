"use client";

import { useCopy } from "#copy";
import Link from "next/link";
import { useCallback, useEffect, useRef, useState, type ComponentType } from "react";
import { ArrowLeft, ArrowRight, CastleTurret, CityBuildings, Island, Lighthouse, Mountains, Sailboat, SlidersHorizontal, Snowflake, Star, type IconProps } from "@/components/icons";
import { money } from "@/lib/format";
import type { CategoryCard } from "./home-data";

const icons: Record<string, ComponentType<IconProps>> = {
  beachfront: Island, lakefront: Sailboat, mountain: Mountains, ski: Snowflake, waterfront: Lighthouse, city: CityBuildings, historic: CastleTurret,
};

export function CategoryRail({ categories, query, allHref }: { categories: CategoryCard[]; query: Record<string, string>; allHref: string }) {
  const tx=useCopy();
  const rail = useRef<HTMLUListElement>(null);
  const [edges, setEdges] = useState({ start: true, end: false });

  const measure = useCallback(() => {
    const element = rail.current;
    if (!element) return;
    setEdges({ start: element.scrollLeft < 8, end: element.scrollLeft + element.clientWidth > element.scrollWidth - 8 });
  }, []);

  useEffect(() => {
    measure();
    window.addEventListener("resize", measure);
    return () => window.removeEventListener("resize", measure);
  }, [measure]);

  function page(direction: 1 | -1) {
    const element = rail.current;
    if (!element) return;
    const reduce = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    element.scrollBy({ left: direction * element.clientWidth * .8, behavior: reduce ? "auto" : "smooth" });
  }

  return <>
    <div className="home-controls">
      <Link className="pill-link" href={allHref}><SlidersHorizontal size={18} aria-hidden /> {tx("All hotels")}</Link>
      <button type="button" className="rail-arrow" onClick={() => page(-1)} disabled={edges.start} aria-label={tx("Previous stay types")}><ArrowLeft size={20} aria-hidden /></button>
      <button type="button" className="rail-arrow next" onClick={() => page(1)} disabled={edges.end} aria-label={tx("More stay types")}><ArrowRight size={20} aria-hidden /></button>
    </div>
    <ul className="category-rail" ref={rail} onScroll={measure} aria-label={tx("Stay types")}>
      {categories.map((category) => {
        const Icon = icons[category.id] ?? CityBuildings;
        const badge = category.allRefundable
          ? <span className="soft-badge mint">{tx("Refundable")}</span>
          : category.topRating >= 4.7 ? <span className="soft-badge peach"><Star weight="fill" size={12} aria-hidden /> {tx(category.topRating.toFixed(1))}</span>
          : <span className="soft-badge rose">{tx(category.stays === 1 ? "1 stay" : `${category.stays} stays`)}</span>;
        return <li key={category.id} data-reveal>
          <Link className="category-card" href={`/hotels?${new URLSearchParams({ category: category.id, ...query })}`}>
            <span className="category-icon"><Icon size={52} weight="light" aria-hidden /></span>
            {badge}
            <span className="category-name">{tx(category.label)}</span>
            <span className="category-meta"><span>{tx(category.stays === 1 ? "1 stay" : `${category.stays} stays`)}</span>{category.fromPerNight !== null && <span>{tx("From")} <b>{tx(money(category.fromPerNight, category.currency))}</b> {tx("a night")}</span>}</span>
          </Link>
        </li>;
      })}
    </ul>
  </>;
}
