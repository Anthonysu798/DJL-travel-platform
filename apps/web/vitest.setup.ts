import "@testing-library/jest-dom/vitest";
import { afterAll, afterEach } from "vitest";
import { cleanup } from "@testing-library/react";
import { assertNoScrollTriggerIntervals, trackScrollTriggerIntervals } from "./src/test/scroll-trigger-guard";

afterEach(() => cleanup());

// PM decisions 27 and 32: a ScrollTrigger interval must never outlive the file's jsdom environment. Files that load
// the listings mock the motion module (src/test/motion-stub.tsx). If an interval ScrollTrigger started is still
// running when the file ends, this stops it (so it cannot fire after teardown) and FAILS the file with a message
// naming the fix (vi.mock the motion module), so a test that drops its mock is caught on every run.
trackScrollTriggerIntervals();
afterAll(() => { assertNoScrollTriggerIntervals(); });

// jsdom lacks these browser APIs; motion and reduced-motion hooks read them. Guarded so a test file
// that opts into the node environment (`// @vitest-environment node`) still loads this setup.
if (typeof window !== "undefined") {
  if (!window.matchMedia) {
    window.matchMedia = (query: string) => ({
      matches: false, media: query, onchange: null,
      addListener: () => {}, removeListener: () => {},
      addEventListener: () => {}, removeEventListener: () => {}, dispatchEvent: () => false,
    }) as MediaQueryList;
  }
  if (!window.requestAnimationFrame) {
    window.requestAnimationFrame = (callback: FrameRequestCallback) => window.setTimeout(() => callback(performance.now()), 0);
  }
}
