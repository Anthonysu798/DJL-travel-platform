import { expect, it } from "vitest";
import { createCopy } from "../../../../../packages/i18n/translate";
import { directory } from "./airport-directory";
import airports from "./duffel-airports.json";
import { routeGeometry } from "./route-geometry";

const find = (code: string) => airports.find((a) => a.code === code)!;
it("searches every imported country in its localized name, cities, names and IATA codes", () => {
  const data = directory(airports, createCopy("zh-Hans", {}));
  expect(data.regions.size).toBeGreaterThan(200);
  expect(data.search("中国", "")).toContainEqual(find("PVG"));
  expect(data.search("sao paulo", "")).toContainEqual(find("GRU"));
  expect(data.search("Changi", "")).toContainEqual(find("SIN"));
  expect(data.search("dxb", "")[0]).toEqual(find("DXB"));
  expect(data.search("", "", "KE")).toContainEqual(find("NBO"));
  expect(data.search("", "", "KE").every((a) => a.country === "KE")).toBe(true);
  expect(data.search("unknownairportzzzz", "")).toHaveLength(0);
});
it("plots real endpoints and follows the shorter path across the date line", () => {
  const local = routeGeometry(find("YYZ"), find("YUL"));
  expect(local.km).toBeGreaterThan(500);
  expect(local.km).toBeLessThan(510);
  const transpacific = routeGeometry(find("YVR"), find("HND"));
  expect(transpacific.path[0][1]).toBeCloseTo(find("YVR").lon);
  expect(transpacific.path.at(-1)![1] + 360).toBeCloseTo(find("HND").lon);
  expect(transpacific.path.at(-1)![0]).toBeCloseTo(find("HND").lat);
  expect(transpacific.km).toBeGreaterThan(7500);
  expect(transpacific.km).toBeLessThan(7700);
});

it("has a local flag for every selectable region, including the Caribbean Netherlands", async () => {
  const {readdirSync} = await import("node:fs");
  const files = new Set(readdirSync("public/images/flags"));
  const index = directory(airports,createCopy("en",{}));
  for (const code of index.regions.keys()) {
    expect(files.has(code.toLowerCase() + ".svg"),code).toBe(true);
  }
  expect(index.search("BON","")[0].country).toBe("BQ");
  expect(index.search("","EUX")[0].country).toBe("BQ");
});
