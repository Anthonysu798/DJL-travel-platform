import { describe, expect, it } from "vitest";
import { localizePath, splitLocalePath } from "./locale-path";

describe("language folders", () => {
  it("put every language but English in a folder", () => {
    expect(localizePath("/hotels", "en")).toBe("/hotels");
    expect(localizePath("/", "fr")).toBe("/fr");
    expect(localizePath("/guides/total-price", "zh-Hans")).toBe("/zh-hans/guides/total-price");
  });

  it("read the folder back, case-insensitively, and only for known languages", () => {
    expect(splitLocalePath("/es")).toEqual({ locale: "es", folder: "es", path: "/" });
    expect(splitLocalePath("/zh-hant/hotels/h1")).toEqual({ locale: "zh-Hant", folder: "zh-hant", path: "/hotels/h1" });
    expect(splitLocalePath("/ZH-Hans/support")).toMatchObject({ locale: "zh-Hans", folder: "ZH-Hans", path: "/support" });
    expect(splitLocalePath("/de/hotels")).toEqual({ path: "/de/hotels" });
    expect(splitLocalePath("/french")).toEqual({ path: "/french" });
    expect(splitLocalePath("/hotels")).toEqual({ path: "/hotels" });
  });
});
