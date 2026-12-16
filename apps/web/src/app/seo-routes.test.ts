import { splitLocalePath } from "@/lib/locale-path";
import { afterEach, describe, expect, it, vi } from "vitest";
import robots, { dynamic as robotsDynamic } from "./robots";
import sitemap, { dynamic as sitemapDynamic } from "./sitemap";
import { GET as llms, dynamic as llmsDynamic } from "./llms.txt/route";
import { aiCrawlers, privateRoutes } from "@/lib/site";

afterEach(() => vi.unstubAllEnvs());

const privatePath = /\/(account|checkout|trips|backend)\b/;

describe("robots.txt, sitemap.xml and llms.txt", () => {
  it("are rendered per request so the deployed public origin is used, not the one present at build time", async () => {
    expect(robotsDynamic).toBe("force-dynamic");
    expect(sitemapDynamic).toBe("force-dynamic");
    expect(llmsDynamic).toBe("force-dynamic");
    vi.stubEnv("DJL_PUBLIC_WEB_ORIGIN", "https://travel.example.test/ignored-path");
    expect(robots().sitemap).toBe("https://travel.example.test/sitemap.xml");
    const urls = sitemap().map((entry) => entry.url);
    expect(urls[0]).toBe("https://travel.example.test");
    expect(urls.every((url) => url.startsWith("https://travel.example.test"))).toBe(true);
    expect(urls.some((url) => privatePath.test(url))).toBe(false);
    const text = await llms().text();
    expect(text).toContain("https://travel.example.test/how-to-book");
    expect(text).not.toContain("localhost");
  });

  it("fall back to the local origin when the configured value is not an http(s) URL", () => {
    vi.stubEnv("DJL_PUBLIC_WEB_ORIGIN", "javascript:alert(1)");
    expect(robots().sitemap).toBe("http://localhost:3000/sitemap.xml");
  });

  it("welcome the major AI assistants' crawlers on public pages and keep them out of private ones", () => {
    const groups = [robots().rules].flat();
    const ai = groups.find((group) => Array.isArray(group.userAgent));
    for (const bot of ["GPTBot", "OAI-SearchBot", "ChatGPT-User", "ClaudeBot", "Claude-SearchBot", "Claude-User", "PerplexityBot", "Google-Extended"]) {
      expect(aiCrawlers).toContain(bot);
    }
    expect(ai).toEqual({ userAgent: [...aiCrawlers], allow: "/", disallow: [...privateRoutes] });
    // Every group, the default one included, carries the same private exclusions.
    for (const group of groups) expect(group.disallow).toEqual([...privateRoutes]);
  });

  it("list every page in all five languages with hreflang alternates and x-default", () => {
    const entries = sitemap();
    const guide = entries.filter((entry) => splitLocalePath(new URL(entry.url).pathname).path === "/how-to-book");
    expect(guide.map((entry) => entry.url)).toEqual([
      "http://localhost:3000/how-to-book",
      "http://localhost:3000/zh-hans/how-to-book",
      "http://localhost:3000/zh-hant/how-to-book",
      "http://localhost:3000/fr/how-to-book",
      "http://localhost:3000/es/how-to-book",
    ]);
    for (const entry of guide) {
      expect(entry.alternates?.languages).toEqual({
        en: "http://localhost:3000/how-to-book",
        "zh-Hans": "http://localhost:3000/zh-hans/how-to-book",
        "zh-Hant": "http://localhost:3000/zh-hant/how-to-book",
        fr: "http://localhost:3000/fr/how-to-book",
        es: "http://localhost:3000/es/how-to-book",
        "x-default": "http://localhost:3000/how-to-book",
      });
    }
  });

  it("serve llms.txt as plain text that links only to public pages", async () => {
    const response = llms();
    expect(response.headers.get("content-type")).toBe("text/plain; charset=utf-8");
    const text = await response.text();
    expect(text.startsWith("# DJL Travel\n\n> DJL Travel is a travel booking website.")).toBe(true);
    const links = [...text.matchAll(/\]\((http[^)]+)\)/g)].map((match) => match[1]);
    expect(links.length).toBeGreaterThan(3);
    expect(links.some((link) => privatePath.test(link))).toBe(false);
    expect(text).toContain("### What does the total price include?");
    expect(text).toContain("All inventory, prices and payments are synthetic.");
  });
});
