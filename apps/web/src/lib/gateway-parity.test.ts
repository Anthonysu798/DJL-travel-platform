// @vitest-environment node
// PM decision 37 (V11-SEC.2): the browser gateway's pure decisions (origin policy, CSRF, cookie flags and name,
// forwarded headers, body bounds) live in one file that must stay byte-identical in apps/web and apps/staff, so a
// security fix made in one app can never be left out of the other. Audience rules stay in each app's
// gateway-routes.ts. This test reads both copies from disk and fails on the first differing byte; the same test
// exists in the other app.
import { existsSync, readFileSync } from "node:fs";
import { dirname, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const here = dirname(fileURLToPath(import.meta.url));
const thisCopy = resolve(here, "gateway.ts");
const otherCopy = resolve(here, "../../../staff/src/lib/gateway.ts");

/** Where two files first differ, as "line N: <this> | <other>"; null when they are byte-identical. */
function firstDifference(a: Buffer, b: Buffer): string | null {
  if (a.equals(b)) return null;
  const length = Math.min(a.length, b.length);
  let at = 0;
  while (at < length && a[at] === b[at]) at += 1;
  const line = a.subarray(0, at).toString("utf8").split("\n").length;
  const lineOf = (bytes: Buffer) => bytes.toString("utf8").split("\n")[line - 1] ?? "<end of file>";
  return `byte ${at}, line ${line}: ${JSON.stringify(lineOf(a))} | ${JSON.stringify(lineOf(b))}`;
}

describe("gateway.ts is byte-identical in apps/web and apps/staff (PM decision 37)", () => {
  it("finds both copies", () => {
    expect(existsSync(thisCopy), thisCopy).toBe(true);
    expect(existsSync(otherCopy), `${otherCopy} is missing: both apps must ship the same gateway.ts`).toBe(true);
  });

  it("has no differing byte between the two copies", () => {
    const difference = firstDifference(readFileSync(thisCopy), readFileSync(otherCopy));
    expect(difference, `apps/web/src/lib/gateway.ts and apps/staff/src/lib/gateway.ts differ at ${difference}. Make the same change in both files.`).toBeNull();
  });

  it("the comparison catches a one-byte change, a trailing newline and a line-ending change", () => {
    const source = readFileSync(thisCopy);
    expect(firstDifference(source, Buffer.from(source))).toBeNull();
    const flipped = Buffer.from(source);
    flipped[flipped.indexOf("sameSite")] = "S".charCodeAt(0);
    expect(firstDifference(source, flipped)).toMatch(/^byte \d+, line \d+: /);
    expect(firstDifference(source, Buffer.concat([source, Buffer.from("\n")]))).not.toBeNull();
    expect(firstDifference(source, Buffer.from(source.toString("utf8").replace(/\n/g, "\r\n")))).not.toBeNull();
  });
});
