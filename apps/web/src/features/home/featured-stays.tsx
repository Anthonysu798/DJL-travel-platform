"use client";

import { useCopy } from "#copy";
import Link from "next/link";
import { useState } from "react";
import { AnimatePresence, LayoutGroup, motion, useReducedMotion } from "motion/react";
import { ArrowUpRight, MapPin, Star } from "@/components/icons";
import { money } from "@/lib/format";
import { responsiveImage } from "@/lib/images";
import type { StayCard } from "./home-data";

export function FeaturedStays({ stays, countries, nights }: { stays: StayCard[]; countries: string[]; nights: number }) {
  const tx=useCopy();
  const [country, setCountry] = useState("All");
  const reduce = useReducedMotion();
  const shown = country === "All" ? stays : stays.filter((stay) => stay.country === country);
  const spring = reduce ? { duration: 0 } : { type: "spring" as const, stiffness: 380, damping: 36 };

  return <>
    <LayoutGroup id="stay-filter">
      <div className="chip-row" role="group" aria-label={tx("Filter stays by country")}>
        {["All", ...countries].map((name) => {
          const total = name === "All" ? stays.length : stays.filter((stay) => stay.country === name).length;
          return <button key={name} type="button" className="filter-chip" aria-pressed={country === name} onClick={() => setCountry(name)}>
            {country === name && <motion.span className="filter-chip-pill" layoutId="filter-chip-pill" transition={spring} aria-hidden="true" />}
            <span>{name}</span><small>{total}</small>
          </button>;
        })}
      </div>
    </LayoutGroup>
    <ul className="stay-grid" aria-live="polite">
      <AnimatePresence mode="popLayout" initial={false}>
        {shown.map((stay) => <motion.li key={stay.id} layout={!reduce} transition={spring}
          initial={reduce ? false : { opacity: 0, scale: .96 }} animate={{ opacity: 1, scale: 1 }} exit={reduce ? undefined : { opacity: 0, scale: .96, transition: { duration: .15 } }}>
          <article className="stay-card">
            <div className="stay-photo">
              {/* eslint-disable-next-line @next/next/no-img-element */}
              <img {...responsiveImage(stay.photo, "(max-width: 720px) 100vw, (max-width: 1080px) 50vw, 25vw")} alt={tx.msg("Room at {0}",stay.title)} loading="lazy" />
              <span className="stay-rating"><Star weight="fill" size={13} aria-hidden /> {stay.rating.toLocaleString(tx.locale,{minimumFractionDigits:1,maximumFractionDigits:1})}</span>
              {stay.refundable ? <span className="stay-flag mint">{tx("Refundable")}</span> : <span className="stay-flag rose">{tx("Nonrefundable")}</span>}
            </div>
            <div className="stay-body">
              <h3 className="stay-title"><Link href={stay.href} className="stay-link">{tx(stay.title)}</Link></h3>
              <p className="stay-place"><MapPin size={15} aria-hidden /> {tx(stay.city)}{tx(stay.region ? `, ${stay.region}` : "")}, {tx(stay.country)}</p>
              <p className="stay-room">{tx(stay.room)} · {nights} {tx("nights")}</p>
              <div className="stay-foot">
                <p className="stay-price"><strong>{tx(money(stay.stayTotal, stay.currency))}</strong>
                  <span>{stay.propertyFee > 0 ? `total, incl. ${money(stay.propertyFee, stay.currency)} at property` : "total, taxes included"}</span></p>
                <span className="stay-go" aria-hidden="true"><ArrowUpRight size={18} /></span>
              </div>
            </div>
          </article>
        </motion.li>)}
      </AnimatePresence>
    </ul>
  </>;
}
