import { existsSync } from "node:fs";
import { resolve } from "node:path";
import { describe, expect, it } from "vitest";
import { imageManifest, responsiveImage, thumbnail, variantPath } from "./images";

const publicDir = resolve(__dirname, "../../public");
const onDisk = (path: string) => existsSync(resolve(publicDir, "." + path));

describe("responsive image manifest", () => {
  it("lists only originals and variants that exist, each narrower than its original", () => {
    for (const [path, source] of Object.entries(imageManifest)) {
      expect(onDisk(path), path).toBe(true);
      for (const width of source.variants) {
        expect(width).toBeLessThan(source.width);
        expect(onDisk(variantPath(path, width)), variantPath(path, width)).toBe(true);
      }
    }
  });

  it("builds srcset, sizes and intrinsic dimensions for listed photos", () => {
    expect(responsiveImage("/images/home/hero-cove.webp")).toEqual({
      src: "/images/home/hero-cove.webp",
      srcSet: "/images/home/hero-cove-960.webp 960w, /images/home/hero-cove-1600.webp 1600w, /images/home/hero-cove.webp 2400w",
      sizes: "100vw", width: 2400, height: 1029,
    });
    expect(responsiveImage("/images/stays/harbourfront.webp", "25vw").sizes).toBe("25vw");
  });

  it("leaves unlisted and supplier paths untouched", () => {
    expect(responsiveImage("/images/harbour-house.webp")).toEqual({ src: "/images/harbour-house.webp" });
    expect(responsiveImage("https://cdn.example.test/photo.jpg")).toEqual({ src: "https://cdn.example.test/photo.jpg" });
  });

  it("picks the smallest thumbnail that covers the slot", () => {
    expect(thumbnail("/images/destinations/banff.webp", 104)).toEqual({ src: "/images/destinations/banff-160.webp", width: 160, height: 90 });
    expect(thumbnail("/images/destinations/banff.webp", 900)).toEqual({ src: "/images/destinations/banff.webp", width: 1200, height: 675 });
    expect(thumbnail("/images/unknown.webp", 100)).toEqual({ src: "/images/unknown.webp" });
  });
});
