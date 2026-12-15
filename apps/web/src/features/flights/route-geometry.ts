import type { Airfield } from "./airport-directory";
export type Point = Pick<Airfield, "code"> & { lat: number; lon: number };
const rad = Math.PI / 180;

// Shortest path on a sphere, unwrapped so a Pacific crossing stays on one map.
export function routeGeometry(a: Point, b: Point) {
  const x = a.lat * rad,
    y = b.lat * rad,
    d = (b.lon - a.lon) * rad;
  const h = Math.sin((y - x) / 2) ** 2 + Math.cos(x) * Math.cos(y) * Math.sin(d / 2) ** 2;
  const angle = 2 * Math.asin(Math.sqrt(Math.min(1, h)));
  const bearing = Math.atan2(
    Math.sin(d) * Math.cos(y),
    Math.cos(x) * Math.sin(y) - Math.sin(x) * Math.cos(y) * Math.cos(d),
  );
  const path: [number, number][] = [];
  let prev = a.lon;
  for (let i = 0; i <= 96; i++) {
    const arc = (angle * i) / 96;
    const lat = Math.asin(
      Math.min(
        1,
        Math.max(-1, Math.sin(x) * Math.cos(arc) + Math.cos(x) * Math.sin(arc) * Math.cos(bearing)),
      ),
    );
    const lon =
      a.lon +
      Math.atan2(
        Math.sin(bearing) * Math.sin(arc) * Math.cos(x),
        Math.cos(arc) - Math.sin(x) * Math.sin(lat),
      ) /
        rad;
    prev = lon + 360 * Math.round((prev - lon) / 360);
    path.push([lat / rad, prev]);
  }
  return { path, km: Math.round(6371.0088 * angle) };
}
