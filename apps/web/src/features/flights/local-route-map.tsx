"use client";

import { useRef, useState } from "react";
import { WorldMap } from "@/components/ui/world-map";
import { useCopy } from "#copy";
import { MapPin, Minus, Plane, Plus } from "@/components/icons";
import points from "../journey/airport-points.json";
import { routeGeometry, type Point } from "./route-geometry";
import "./airport-map.css";

// Internal test searches stay on loopback, including on the fare detail.
// Only the local catalog's projected airport pins belong on this atlas.
export function LocalRouteMap({ from, to }: { from: Point; to: Point }) {
  const tx = useCopy();
  const [level, setLevel] = useState(1);
  const viewport = useRef<HTMLDivElement>(null);
  const { km } = routeGeometry(from, to);
  const distance = new Intl.NumberFormat(tx.locale, { style:"unit", unit:"kilometer" }).format(km);
  const plotted = Object.hasOwn(points, from.code) && Object.hasOwn(points, to.code);
  function zoom(next: number) {
    setLevel(next);
    requestAnimationFrame(() => {
      const frame = viewport.current;
      if (frame) {
        frame.scrollLeft = (frame.scrollWidth - frame.clientWidth) / 2;
        frame.scrollTop = (frame.scrollHeight - frame.clientHeight) / 2;
      }
    });
  }
  return <figure className="route-window route-geography" aria-label={tx("Route map")}>
    {plotted && <div className="map-stage">
      <div className="airport-map route-atlas" ref={viewport}>
        <div style={{width:level*100+"%",height:level*100+"%"}}>
          <WorldMap routes={[[from.code, to.code]]} focus />
        </div>
      </div>
      <div className="map-zoom">
        <button type="button" disabled={level===3} aria-label={tx("Zoom in")} onClick={()=>zoom(level+1)}>
          <Plus size={17} aria-hidden />
        </button>
        <button type="button" disabled={level===1} aria-label={tx("Zoom out")} onClick={()=>zoom(level-1)}>
          <Minus size={17} aria-hidden />
        </button>
      </div>
    </div>}
    <figcaption>
      <b>{from.code}</b>
      <Plane size={17} aria-hidden />
      <b>{to.code}</b>
      <span title={tx("Direct distance")}><MapPin size={15} aria-hidden />{distance}</span>
    </figcaption>
  </figure>;
}
