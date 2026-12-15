// @vitest-environment node
// PM decision 32, end to end: vitest.setup.ts must FAIL a test file that leaves a ScrollTrigger interval running.
// scroll-trigger-guard.test.tsx calls the guard directly; this file proves the setup wires it in. It runs the two guard
// fixtures in a child vitest with the web app's real config and setup (src/test/guard-fixtures/vitest.config.mts):
// leaks.fixture.tsx renders the real motion module with no mock (its test passes, so only the guard can fail it) and
// mocked.fixture.tsx mocks it as the listing tests do (it must pass). Without the setup's afterAll guard, the leaking
// file would pass and this test fails.
import { execFile } from "node:child_process";
import { existsSync, mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { basename, dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { describe, expect, it } from "vitest";

const web = resolve(dirname(fileURLToPath(import.meta.url)), "../..");
const vitestBin = resolve(web, "node_modules/vitest/vitest.mjs");

type FileResult = { name: string; status: string; message: string; assertionResults: { status: string }[] };
type Report = { numTotalTestSuites: number; success: boolean; testResults: FileResult[] };

/** Runs the guard fixtures in a child vitest (no inherited VITEST_* worker state) and returns its JSON report. */
function runFixtures(): Promise<{ code: number | null; output: string; report: Report }> {
  const dir = mkdtempSync(join(tmpdir(), "djl-guard-"));
  const outputFile = join(dir, "report.json");
  const env: NodeJS.ProcessEnv = { ...process.env };
  for (const name of Object.keys(env)) if (name.startsWith("VITEST")) delete env[name];
  return new Promise((done, fail) => {
    execFile(process.execPath, [vitestBin, "run", "--config", "src/test/guard-fixtures/vitest.config.mts", "--reporter=json", `--outputFile=${outputFile}`],
      { cwd: web, env, encoding: "utf8", timeout: 90_000, maxBuffer: 16 * 1024 * 1024 }, (error, stdout: string, stderr: string) => {
        try {
          if (!existsSync(outputFile)) throw new Error(`The child vitest wrote no report:\n${stdout}\n${stderr}`);
          const report = JSON.parse(readFileSync(outputFile, "utf8")) as Report;
          done({ code: error ? (typeof error.code === "number" ? error.code : null) : 0, output: stdout + stderr, report });
        } catch (problem) {
          fail(problem);
        } finally {
          rmSync(dir, { recursive: true, force: true });
        }
      });
  });
}

describe("vitest.setup.ts fails a test file that leaves a ScrollTrigger interval running (PM decision 32)", () => {
  it("fails the leaking fixture with the guard's message, passes the mocked one, and lets no interval fire after teardown", async () => {
    expect(existsSync(vitestBin), vitestBin).toBe(true);
    const { code, output, report } = await runFixtures();
    const byFile = Object.fromEntries(report.testResults.map((result) => [basename(result.name), result]));
    // Only the two fixtures ran (the fixture config replaces the suite's include).
    expect(Object.keys(byFile).sort()).toEqual(["leaks.fixture.tsx", "mocked.fixture.tsx"]);
    const leaks = byFile["leaks.fixture.tsx"];
    // Its own test passed: the file fails only because the setup's afterAll guard threw.
    expect(leaks.assertionResults.map((test) => test.status)).toEqual(["passed"]);
    expect(leaks.status).toBe("failed");
    expect(leaks.message).toMatch(/^1 GSAP ScrollTrigger interval is still running at teardown /);
    expect(leaks.message).toContain('vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"))');
    expect(byFile["mocked.fixture.tsx"].status).toBe("passed");
    expect(report.success).toBe(false);
    expect(code).toBe(1);
    // The guard stopped the interval before jsdom was torn down, so nothing fired afterwards.
    expect(output).not.toMatch(/Unhandled|is not defined/);
  }, 120_000);
});
