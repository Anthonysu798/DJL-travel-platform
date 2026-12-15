import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { Car } from "@/components/icons";
import {
  collectionHref, enabledProducts, fallbackProduct, isSearchKind, kindMatchesRoute, productForKind, productForRoute, productRegistry, searchProduct,
} from "./products";

const publicDir = resolve(__dirname, "../../public");

describe("product registry", () => {
  it("lists hotels, flights and cars as the live kinds, in navigation order", () => {
    expect(enabledProducts().map((product) => [product.kind, product.route, product.label])).toEqual([
      ["hotel", "hotels", "Hotels"],
      ["flight", "flights", "Flights"],
      ["car", "cars", "Cars"],
    ]);
  });

  it("enables cars on /cars with one driver per booking", () => {
    const car = productForKind("car");
    expect(car).toMatchObject({ kind: "car", route: "cars", label: "Cars", enabled: true, quantityKey: "drivers" });
    expect(car.icon).toBe(Car);
    expect(isSearchKind("cars")).toBe(true);
    expect(collectionHref(car)).toBe("/cars");
    expect(searchProduct("cars").copy).toMatchObject({ searchRegion: "Car search", searchAction: "Search cars", viewAction: "View car", emptyTitle: "No cars available" });
    expect(car.sortOptions).toEqual([{ value: "price_desc", label: "Highest total" }]);
  });

  it("returns the neutral fallback for unknown or missing kinds, never the flight entry", () => {
    for (const kind of ["cruise", "", undefined, null, 42, "Hotel", "flights"]) {
      const product = productForKind(kind);
      expect(product).toBe(fallbackProduct);
      expect(product).not.toBe(productForKind("flight"));
      expect(product.enabled).toBe(false);
    }
    expect(fallbackProduct.copy.viewAction).toBe("View details");
  });

  it("fails closed on routes: only enabled collections pass", () => {
    expect(isSearchKind("hotels")).toBe(true);
    expect(isSearchKind("flights")).toBe(true);
    expect(isSearchKind("cars")).toBe(true);
    for (const route of ["hotel", "flight", "car", "trips", "", undefined, "../hotels"]) expect(isSearchKind(route)).toBe(false);
    expect(productForRoute("nope")).toBeUndefined();
  });

  it("matches API kinds to their own route only", () => {
    expect(kindMatchesRoute("hotel", "hotels")).toBe(true);
    expect(kindMatchesRoute("flight", "flights")).toBe(true);
    expect(kindMatchesRoute("flight", "hotels")).toBe(false);
    expect(kindMatchesRoute("car", "flights")).toBe(false);
    expect(kindMatchesRoute("car", "cars")).toBe(true);
    expect(kindMatchesRoute("hotel", "cars")).toBe(false);
    expect(kindMatchesRoute("cruise", "flights")).toBe(false);
  });

  it("keeps kinds and routes unique and every fallback photo on disk", () => {
    const kinds = productRegistry.map((product) => product.kind);
    const routes = productRegistry.map((product) => product.route);
    expect(new Set(kinds).size).toBe(kinds.length);
    expect(new Set(routes).size).toBe(routes.length);
    for (const product of [...productRegistry, fallbackProduct]) {
      expect(product.fallbackPhoto, product.kind).toMatch(/^\/images\/.+\.webp$/);
      expect(existsSync(resolve(publicDir, "." + product.fallbackPhoto)), product.fallbackPhoto).toBe(true);
    }
  });

  it("carries the labels the browser journeys depend on", () => {
    expect(searchProduct("hotels").copy).toMatchObject({ searchRegion: "Hotel search", searchAction: "Search hotels", viewAction: "View room", emptyTitle: "No stays available" });
    expect(searchProduct("flights").copy).toMatchObject({ searchRegion: "Flight search", searchAction: "Search flights", viewAction: "View flight", pendingStatus: "Pending ticket issuance" });
  });
});
