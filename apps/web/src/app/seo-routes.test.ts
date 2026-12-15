import { afterEach, describe, expect, it, vi } from "vitest";
import robots, { dynamic as robotsDynamic } from "./robots";
import sitemap, { dynamic as sitemapDynamic } from "./sitemap";

afterEach(() => vi.unstubAllEnvs());

describe("robots.txt and sitemap.xml", () => {
  it("are rendered per request so the deployed public origin is used, not the one present at build time", () => {
    expect(robotsDynamic).toBe("force-dynamic");
    expect(sitemapDynamic).toBe("force-dynamic");
    vi.stubEnv("DJL_PUBLIC_WEB_ORIGIN", "https://travel.example.test/ignored-path");
    expect(robots().sitemap).toBe("https://travel.example.test/sitemap.xml");
    const urls = sitemap().map((entry) => entry.url);
    expect(urls[0]).toBe("https://travel.example.test");
    expect(urls.every((url) => url.startsWith("https://travel.example.test"))).toBe(true);
    expect(urls.some((url) => /\/(account|checkout|trips)\b/.test(url))).toBe(false);
  });

  it("fall back to the local origin when the configured value is not an http(s) URL", () => {
    vi.stubEnv("DJL_PUBLIC_WEB_ORIGIN", "javascript:alert(1)");
    expect(robots().sitemap).toBe("http://localhost:3000/sitemap.xml");
  });
});
