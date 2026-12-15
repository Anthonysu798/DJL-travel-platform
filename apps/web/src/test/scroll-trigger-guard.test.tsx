// PM decision 27. The real motion module (imported here on purpose, NOT mocked) registers ScrollTrigger, which starts
// a 250 ms interval on the real timers. The setup's guard records it and stops it before jsdom is torn down, so it
// can never fire after teardown ("requestAnimationFrame is not defined"). The stub keeps the listings' markup.
import { afterEach, describe, expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";
import { RevealMotion } from "@/features/cars/reveal-motion";
import { RevealMotion as Stub } from "./motion-stub";
import { ScrollTrigger } from "gsap/ScrollTrigger";
import { assertNoScrollTriggerIntervals, scrollTriggerIntervals, stopScrollTriggerIntervals } from "./scroll-trigger-guard";

afterEach(() => vi.useRealTimers());

describe("ScrollTrigger interval guard (PM decision 27)", () => {
  it("records the interval the real motion module starts on import, and stops it with the real clearInterval even under fake timers", async () => {
    expect(scrollTriggerIntervals()).toBe(1);
    // Control: while it runs, ScrollTrigger's _sync asks for an animation frame every 250 ms (the call that throws
    // once jsdom has gone). Only frames _sync requests are counted: ScrollTrigger's _rafBugFix loop and gsap's ticker
    // run on jsdom's own frame timers, which jsdom stops at teardown. Counted by hand: jsdom's global rAF is an accessor
    // that a spy would recurse through.
    const realFrame = globalThis.requestAnimationFrame;
    let frames = 0;
    globalThis.requestAnimationFrame = (callback: FrameRequestCallback) => {
      if (/_sync .*ScrollTrigger\.js/.test(new Error().stack?.split("\n")[2] ?? "")) frames += 1;
      return realFrame(callback);
    };
    try {
      await new Promise((done) => setTimeout(done, 600));
      expect(frames).toBeGreaterThan(0);
      // Fake timers are on, as in the listing tests: the guard must still clear the real interval.
      vi.useFakeTimers();
      expect(stopScrollTriggerIntervals()).toBe(1);
      expect(scrollTriggerIntervals()).toBe(0);
      vi.useRealTimers();
      // A cleared interval never runs again: wait past two more ticks.
      await new Promise((done) => setTimeout(done, 100));
      frames = 0;
      await new Promise((done) => setTimeout(done, 600));
      expect(frames).toBe(0);
    } finally {
      globalThis.requestAnimationFrame = realFrame;
    }
  });

  it("does not record intervals that ScrollTrigger did not start", () => {
    const id = setInterval(() => {}, 1000);
    expect(scrollTriggerIntervals()).toBe(0);
    clearInterval(id);
  });

  it("the pass-through stub renders the same wrapper element and class as the real module, with no motion", () => {
    render(<><RevealMotion className="car-prompt"><p>real</p></RevealMotion><Stub className="car-prompt"><p>stub</p></Stub></>);
    const real = screen.getByText("real").parentElement!;
    const stub = screen.getByText("stub").parentElement!;
    expect(stub.tagName).toBe(real.tagName);
    expect(stub.className).toBe(real.className);
  });

  // PM decision 32: the setup's afterAll runs assertNoScrollTriggerIntervals(). A running interval must fail the file
  // with a message that names the fix, and be stopped first so it still cannot fire after teardown.
  it("fails, naming the vi.mock fix, when a ScrollTrigger interval is still running, and stops it first", () => {
    expect(scrollTriggerIntervals()).toBe(0);
    // ScrollTrigger.config({ syncInterval }) starts a fresh _sync interval from inside ScrollTrigger.js.
    ScrollTrigger.config({ syncInterval: 250 });
    expect(scrollTriggerIntervals()).toBe(1);
    expect(() => assertNoScrollTriggerIntervals()).toThrowError(
      /^1 GSAP ScrollTrigger interval is still running at teardown .*Fix: mock it at the top of the test file, e\.g\. vi\.mock\("@\/features\/cars\/reveal-motion", \(\) => import\("@\/test\/motion-stub"\)\)/);
    expect(scrollTriggerIntervals()).toBe(0);
  });

  it("passes when no ScrollTrigger interval is running", () => {
    expect(scrollTriggerIntervals()).toBe(0);
    expect(() => assertNoScrollTriggerIntervals()).not.toThrow();
  });
});
