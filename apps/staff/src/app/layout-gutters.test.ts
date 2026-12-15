// Guards the page gutters. jsdom does no layout, so this reads globals.css and evaluates the gutter
// formula at every width from 320 to 1440; the rendered check lives in the staff screenshots
// (390, 800, 1440) taken for each change to the shell.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const css = readFileSync(join(__dirname, "globals.css"), "utf8");
const rule = (selector: string) => {
  const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const match = css.match(new RegExp(`(?:^|\\n)${escaped}\\s*\\{([^}]*)\\}`));
  if (!match) throw new Error("missing rule " + selector);
  return match[1];
};

// --gutter: clamp(MINpx, Avw - Bpx, MAXpx)
const gutterMatch = css.match(/--gutter:\s*clamp\(\s*(\d+)px\s*,\s*([\d.]+)vw\s*([+-])\s*(\d+)px\s*,\s*(\d+)px\s*\)/);
const contentMax = Number(css.match(/--content-max:\s*(\d+)px/)?.[1]);
const gutter = (width: number) => {
  if (!gutterMatch) throw new Error("--gutter is not a clamp(px, vw ± px, px)");
  const [, min, vw, sign, offset, max] = gutterMatch;
  const preferred = (Number(vw) * width) / 100 + (sign === "+" ? 1 : -1) * Number(offset);
  return Math.min(Number(max), Math.max(Number(min), preferred));
};
const edge = (width: number) => Math.max(gutter(width), (width - contentMax) / 2);
const widths = Array.from({ length: (1440 - 320) / 10 + 1 }, (_, index) => 320 + index * 10);

describe("staff page gutters", () => {
  it("defines one fluid gutter and a content maximum", () => {
    expect(gutterMatch).not.toBeNull();
    expect(contentMax).toBe(1248);
  });

  it("keeps at least 16px at every width from 320 to 1440 and never shrinks as the window grows", () => {
    let previous = 0;
    for (const width of widths) {
      expect(edge(width), `${width}px`).toBeGreaterThanOrEqual(16);
      expect(edge(width), `${width}px`).toBeGreaterThanOrEqual(previous);
      previous = edge(width);
    }
  });

  it("is 16px on phones and roomier on tablets and small laptops", () => {
    expect(gutter(320)).toBe(16);
    expect(gutter(390)).toBe(16);
    expect(edge(800)).toBeGreaterThanOrEqual(24);
    expect(edge(960)).toBeGreaterThanOrEqual(32);
    expect(edge(1280)).toBeGreaterThanOrEqual(40);
  });

  it("joins the fluid gutter and the centred column without a jump", () => {
    const join = widths.find((width) => (width - contentMax) / 2 >= gutter(width))!;
    expect(Math.abs(gutter(join) - (join - contentMax) / 2)).toBeLessThanOrEqual(5);
  });

  it("lines the header and the frame up on the same two values", () => {
    expect(rule(".staff-head")).toMatch(/padding:\s*10px max\(var\(--gutter\),\s*\(100% - var\(--content-max\)\) \/ 2\)/);
    expect(rule(".staff-frame")).toMatch(/width:\s*min\(100% - 2 \* var\(--gutter\),\s*var\(--content-max\)\)/);
    expect(rule(".staff-content.session-placeholder")).toContain("var(--gutter)");
  });

  it("has no hard-coded 16px page inset or viewport-width maths left", () => {
    expect(css).not.toMatch(/100% - 32px/);
    expect(css).not.toMatch(/100vw/);
    expect(css).not.toContain("--page-gutter");
  });

  it("shows the sign-in panel only when there is room beside the card", () => {
    const narrow = css.match(/@media \(max-width: (\d+)px\) \{\s*\.signin-layout \{ grid-template-columns: minmax\(0, 1fr\)/);
    expect(Number(narrow?.[1])).toBe(1023);
    // At the narrowest two-column width the panel still gets at least 420px.
    const width = 1024;
    const frame = Math.min(width - 2 * gutter(width), contentMax);
    const gap = Math.min(56, Math.max(24, width * 0.04));
    expect(frame - 440 - gap).toBeGreaterThanOrEqual(420);
  });

  it("stacks the queue reference under the title when the queue card is too narrow for a full reference", () => {
    expect(rule(".queue-results")).toMatch(/container:\s*queue\s*\/\s*inline-size/);
    const block = css.match(/@container queue \(max-width: (\d+)px\)\s*\{([\s\S]*?)\n\}/);
    expect(block, "missing @container queue rule").not.toBeNull();
    // 3 grid tracks (1.2fr + .55fr + 1.25fr), 40px padding and 32px gaps: 1.25/3 of the rest must hold ~285px.
    expect(((Number(block![1]) - 72) * 1.25) / 3).toBeGreaterThanOrEqual(285);
    expect(block![2]).toMatch(/\.queue-reference\s*\{[^}]*grid-column:\s*1\s*\/\s*-1/);
  });
});
