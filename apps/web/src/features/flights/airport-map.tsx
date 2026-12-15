"use client";
import { memo, useEffect, useRef, useState, useMemo } from "react";
import { useCopy } from "#copy";
import { Globe, MapPin, Minus, Plus, Plane } from "@/components/icons";
import { routeGeometry, type Point } from "./route-geometry";
import gsap from "gsap";
import type { Map as LeafletMap } from "leaflet";
import "leaflet/dist/leaflet.css";
import "./airport-map.css";

function RouteTiles({ from, to }: { from: Point; to: Point }) {
  const tx = useCopy();
  const host = useRef<HTMLDivElement>(null);
  const map = useRef<LeafletMap | null>(null);
  const [tiles, setTiles] = useState<"loading" | "ready" | "failed">("loading");
  const { path, km } = useMemo(() => routeGeometry(from, to), [from, to]);
  const distance = new Intl.NumberFormat(tx.locale, { style: "unit", unit: "kilometer" }).format(km);
  useEffect(() => {
    const el = host.current;
    if (!el) return;
    let disposed = false;
    let reveal: gsap.core.Tween | undefined;
    let observer: ResizeObserver | undefined;
    import("leaflet")
      .then((L) => {
        if (disposed) return;
        const scene = (map.current = L.map(el, {
          zoomControl: false,
          attributionControl: false,
          scrollWheelZoom: false,
          zoomSnap: 0.25,
          minZoom: 0,
          maxZoom: 13,
          preferCanvas: true,
          zoomAnimation: false,
        }));
        const fit = () => {
          scene.invalidateSize();
          scene.fitBounds(path, {
            paddingTopLeft: [38, 32],
            paddingBottomRight: [38, 44],
            maxZoom: 11,
            animate: false,
          });
        };
        fit();
        const base = L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
          maxZoom: 13,
          referrerPolicy: "origin",
          keepBuffer: 1,
          updateWhenIdle: true,
        });
        let loaded = false;
        base.on("tileload", () => {
          if (!disposed && !loaded) setTiles("ready");
          loaded = true;
        });
        base.on("load", () => {
          if (!disposed && !loaded) setTiles("failed");
        });
        base.addTo(scene);
        const palette = getComputedStyle(el);
        const ink = palette.getPropertyValue("--voyage-ink").trim(),
          gold = palette.getPropertyValue("--voyage-gold").trim();
        L.polyline(path, { color: ink, weight: 5, interactive: false }).addTo(scene);
        const track = L.polyline(path, { color: gold, weight: 2.5, interactive: false }).addTo(scene);
        if (window.matchMedia("(prefers-reduced-motion: no-preference)").matches) {
          const cursor = { count: 2 };
          reveal = gsap.to(cursor, {
            count: path.length,
            duration: 0.9,
            ease: "power2.out",
            onUpdate: () => {
              track.setLatLngs(path.slice(0, Math.round(cursor.count)));
            },
          });
        }
        for (const [i, point] of [from, to].entries()) {
          const pos = path[i ? path.length - 1 : 0];
          const above = i ? to.lat > from.lat : from.lat >= to.lat;
          const label = document.createElement("strong");
          label.textContent = point.code;
          L.circleMarker(pos, { radius: 5, weight: 2.5, color: ink, fillColor: gold, fillOpacity: 1 })
            .addTo(scene)
            .bindTooltip(label, {
              permanent: true,
              direction: above ? "top" : "bottom",
              className: "airport-pin",
              offset: [0, above ? -5 : 5],
            });
        }
        observer = new ResizeObserver(fit);
        observer.observe(el);
      })
      .catch(() => {
        if (!disposed) setTiles("failed");
      });
    return () => {
      disposed = true;
      reveal?.kill();
      observer?.disconnect();
      map.current?.remove();
      map.current = null;
    };
  }, [from, to, path]);

  return (
    <figure className="route-window route-geography" aria-label={tx("Route map")}>
      <div className="map-stage" aria-busy={tiles === "loading"}>
        <div ref={host} className="airport-map" aria-label={tx("Route map")} />
        {tiles === "loading" && (
          <span className="map-locating" aria-hidden>
            <Globe size={26} />
          </span>
        )}
        {tiles === "failed" && <span className="map-unavailable">{tx("Map unavailable")}</span>}
        <div className="map-zoom">
          <button
            type="button"
            disabled={tiles !== "ready"}
            aria-label={tx("Zoom in")}
            onClick={() => map.current?.zoomIn()}
          >
            <Plus size={15} aria-hidden />
          </button>
          <button
            type="button"
            disabled={tiles !== "ready"}
            aria-label={tx("Zoom out")}
            onClick={() => map.current?.zoomOut()}
          >
            <Minus size={15} aria-hidden />
          </button>
        </div>
        <a
          className="map-credit"
          href="https://www.openstreetmap.org/copyright"
          target="_blank"
          rel="noreferrer"
        >
          © OpenStreetMap
        </a>
      </div>
      <figcaption>
        <b>{from.code}</b>
        <Plane size={17} aria-hidden />
        <b>{to.code}</b>
        <span title={tx("Direct distance")}>
          <MapPin size={15} aria-hidden />
          {distance}
        </span>
      </figcaption>
    </figure>
  );
}

// A date, sort or filter change can stream new point objects for the same
// airports. Keep the loaded tiles and the traveler's zoom in that case.
function samePoint(a: Point, b: Point) {
  return a.code === b.code && a.lat === b.lat && a.lon === b.lon;
}
export const AirportMap = memo(RouteTiles, (before, after) =>
  samePoint(before.from, after.from) && samePoint(before.to, after.to)
);
