"use client";

// Adapted from Aceternity UI World Map, https://ui.aceternity.com/registry/world-map.json.
// Precomputed the diagonal dotted-map grid and airport pins together, so no country
// geometry or projection library needs to be downloaded or processed on the client.
import { motion, useReducedMotion } from "motion/react";
import points from "@/features/journey/airport-points.json";

export type RoutePair = readonly [string, string];
export function WorldMap({ routes, focus = false }: { routes: readonly RoutePair[]; focus?: boolean }) {
  const reduce = useReducedMotion();
  const arcs = routes.flatMap(([from, to]) => {
    const a = points[from as keyof typeof points],
      b = points[to as keyof typeof points];
    if (!a || !b || !Number.isFinite(a.x) || !Number.isFinite(b.x) || from === to) return [];
    const x = b.x + (b.x - a.x > 89 ? -178 : a.x - b.x > 89 ? 178 : 0);
    const midX = (a.x + x) / 2;
    const midY = Math.min(a.y, b.y) - Math.max(2, Math.min(18, Math.abs(a.x - x) * 0.46));
    return [{ a, b, x, midX, midY }];
  });
  const first = focus && arcs[0];
  const width = first
    ? Math.max(24, Math.abs(first.x - first.a.x) * 1.55, Math.abs(first.a.y - first.b.y) * 3.2)
    : 178;
  const view = first
    ? [first.midX - width / 2, (first.a.y + first.b.y) / 2 - width * 0.31, width, width * 0.5]
    : [0, 0, 178, 90];
  return (
    <svg viewBox={view.join(" ")} className="atlas-map" aria-hidden="true" preserveAspectRatio="xMidYMid meet">
      {[-178, 0, 178].map((offset) => (
        <g key={offset} transform={`translate(${offset},0)`}>
          <image href="/images/journey/atlas.svg" width="178" height="90" opacity=".48" />
          {arcs.map(({ a, x, b, midX, midY }, i) => (
            <g key={i}>
              <motion.path
                d={`M${a.x} ${a.y} Q${midX} ${midY} ${x} ${b.y}`}
                stroke="currentColor"
                strokeWidth={focus ? 1.9 : 1.3}
                vectorEffect="non-scaling-stroke"
                fill="none"
                initial={{ pathLength: 0 }}
                animate={{ pathLength: 1 }}
                transition={{ duration: reduce ? 0 : 0.86, delay: reduce ? 0 : i * 0.09, ease: "easeOut" }}
              />
              {[
                [a.x, a.y],
                [x, b.y],
              ].map(([cx, cy], j) => (
                <circle
                  key={j}
                  cx={cx}
                  cy={cy}
                  r={width * (focus ? 0.015 : 0.008)}
                  stroke="currentColor"
                  fill="var(--color-tint)"
                  strokeWidth="1.6"
                  vectorEffect="non-scaling-stroke"
                />
              ))}
            </g>
          ))}
        </g>
      ))}
    </svg>
  );
}
