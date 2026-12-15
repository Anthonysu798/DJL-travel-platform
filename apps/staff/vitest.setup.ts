import "@testing-library/jest-dom/vitest";
import { afterEach } from "vitest";
import { cleanup } from "@testing-library/react";

afterEach(() => cleanup());

// Server tests (route handlers, server-http, gateway) opt into `// @vitest-environment node`,
// where there is no window. Only patch browser APIs when a DOM environment is present.
if (typeof window !== "undefined") {
  // jsdom lacks these browser APIs; motion and reduced-motion hooks read them.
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
  // Radix primitives (checkbox) observe their size; jsdom has no ResizeObserver.
  if (!("ResizeObserver" in globalThis)) {
    globalThis.ResizeObserver = class { observe() {} unobserve() {} disconnect() {} } as unknown as typeof ResizeObserver;
  }
}
