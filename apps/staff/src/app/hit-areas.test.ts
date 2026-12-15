// Guards the 40px minimum hit area for the confirmation checkbox rows (reveal contact details and
// approve an access grant). jsdom does no layout, so this reads the rules from globals.css; the
// browser review measures the rendered rows.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { describe, expect, it } from "vitest";

const css = readFileSync(join(__dirname, "globals.css"), "utf8");

function rule(selector: string) {
  const escaped = selector.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
  const match = new RegExp(`(?:^|\\n)${escaped}\\s*\\{([^}]*)\\}`).exec(css);
  if (!match) throw new Error("Missing rule " + selector);
  return match[1];
}
const px = (body: string, property: string) => {
  const match = new RegExp(`(?:^|;|\\s)${property}:\\s*(-?\\d+(?:\\.\\d+)?)px`).exec(body);
  return match ? Number(match[1]) : null;
};

describe("confirmation checkbox hit area", () => {
  it("makes the label row at least 40px tall", () => {
    expect(px(rule(".confirmation-field label"), "min-height")).toBeGreaterThanOrEqual(40);
  });

  it("gives the 20px box an invisible target of at least 40px around itself", () => {
    const inset = px(rule('.confirmation-field [data-slot="checkbox"]::after'), "inset");
    expect(inset).not.toBeNull();
    expect(20 - 2 * inset!).toBeGreaterThanOrEqual(40);
    expect(rule('.confirmation-field [data-slot="checkbox"]')).toMatch(/position:\s*relative/);
  });

  it("keeps the error message aligned with the label text, not under the box", () => {
    const gap = px(rule('.confirmation-field[data-orientation="horizontal"]'), "gap");
    const indent = px(rule(".confirmation-group .field-message"), "padding-inline-start");
    expect(indent).toBe(20 + gap!);
    // The shared token rule is [data-slot="field"][data-orientation="horizontal"] (two attributes);
    // ours must carry the same weight and come later, or the token gap wins and the indent drifts.
    expect(readFileSync(join(__dirname, "../../../../packages/design-tokens/components.css"), "utf8")).toContain('[data-slot="field"][data-orientation="horizontal"] { gap: .5rem; }');
  });

  it("collapses transitions and animations under reduced motion", () => {
    expect(css).toMatch(/@media \(prefers-reduced-motion: reduce\)\s*\{\s*\*, \*::before, \*::after \{ transition-duration: \.01ms !important; animation-duration: \.01ms !important;/);
    expect(css).toMatch(/@media \(prefers-reduced-motion: no-preference\)\s*\{\s*\.action-form \{ animation:/);
  });
});
