// Read-only reference-data import. Only public airport fields cross into the web build.
import { readFile, writeFile, rename } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
const target = new URL("../../../packages/travel-data/duffel-airports.json", import.meta.url);
const path = process.env.DJL_DUFFEL_ACCESS_TOKEN_FILE;
if (!path) throw Error("A server-side Duffel token file is required.");
const token = (await readFile(path, "utf8")).trim();
if (!/^duffel_test_\S+$/.test(token)) throw Error("Airport sync requires the sandbox key.");
const airports = new Map();
const countries = new Set();
const cursors = new Set();
let after;
do {
  const url = new URL("https://api.duffel.com/air/airports?limit=200");
  if (after) url.searchParams.set("after", after);
  const response = await fetch(url, {
    headers: { Authorization: "Bearer " + token, "Duffel-Version": "v2", Accept: "application/json" },
    redirect: "error",
    signal: AbortSignal.timeout(20000),
  });
  if (!response.ok) throw Error("Airport import stopped at HTTP " + response.status);
  const { data, meta } = await response.json();
  if (!Array.isArray(data) || !meta || !Object.hasOwn(meta, "after")) throw Error("Unexpected airport page");
  for (const a of data) {
    const {
      iata_code: code,
      iata_country_code: country,
      city_name: city,
      name,
      latitude: lat,
      longitude: lon,
    } = a;
    if (!/^[A-Z]{3}$/.test(code) || !/^[A-Z]{2}$/.test(country) || typeof name !== "string" || !name)
      continue;
    const coords =
      Number.isFinite(lat) && Number.isFinite(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180;
    airports.set(code, {
      code,
      name,
      city: city || "",
      country,
      lat: coords ? lat : null,
      lon: coords ? lon : null,
    });
    countries.add(country);
  }
  after = meta.after;
  if (after && (typeof after !== "string" || cursors.has(after))) throw Error("Invalid airport pagination");
  cursors.add(after);
  if (after) await delay(160);
} while (after);
if (airports.size < 1000 || countries.size < 100) throw Error("Incomplete global airport data");
const sorted = [...airports.values()].sort((a, b) => a.code.localeCompare(b.code));
const tmp = new URL(target.href + "." + process.pid + ".tmp");
await writeFile(tmp, "[\n" + sorted.map((row) => JSON.stringify(row)).join(",\n") + "\n]\n");
await rename(tmp, target);
for (const output of ["../../../apps/web/src/features/flights/duffel-airports.json","../../../apps/mobile/assets/duffel-airports.json"]) {
  const copy = new URL(output,import.meta.url);
  const temp = new URL(copy.href+"."+process.pid+".tmp");
  await writeFile(temp,await readFile(target));
  await rename(temp,copy);
}
console.log(airports.size, "airports,", countries.size, "countries and territories,", cursors.size, "pages");
