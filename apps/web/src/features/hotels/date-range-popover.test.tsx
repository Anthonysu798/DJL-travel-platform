import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, fireEvent, render, screen } from "@testing-library/react";
import { createRef } from "react";
import { DateRangePopover } from "./date-range-popover";

// Animation frames are queued here and run only when a test says so, like a browser that has not painted
// yet while a key is held down.
let frames: Map<number, FrameRequestCallback>;
let nextFrame: number;

function runFrames() {
  const pending = [...frames.values()];
  frames.clear();
  act(() => pending.forEach((callback) => callback(performance.now())));
}

beforeEach(() => {
  frames = new Map();
  nextFrame = 1;
  vi.spyOn(window, "requestAnimationFrame").mockImplementation((callback) => { frames.set(nextFrame, callback); return nextFrame++; });
  vi.spyOn(window, "cancelAnimationFrame").mockImplementation((id) => { frames.delete(id); });
  vi.useFakeTimers({ toFake: ["Date"] });
  vi.setSystemTime(new Date(2027, 0, 5, 10, 0));
});
afterEach(() => vi.useRealTimers());

function setup(start = "2027-01-11") {
  const startRef = createRef<HTMLInputElement>();
  const endRef = createRef<HTMLInputElement>();
  render(<>
    <input ref={startRef} defaultValue={start} aria-label="Start" />
    <input ref={endRef} defaultValue="" aria-label="End" />
    <DateRangePopover open range field="start" startRef={startRef} endRef={endRef} onClose={() => {}} />
  </>);
  const day = (iso: string) => document.querySelector<HTMLButtonElement>(`[data-day="${iso}"]`)!;
  return { day };
}

const focusedDay = () => (document.activeElement as HTMLElement | null)?.dataset.day;

describe("DateRangePopover keyboard", () => {
  it("moves one day per arrow press, even when presses arrive before focus has moved", () => {
    const { day } = setup();
    day("2027-01-11").focus();
    // Five presses before the browser paints: every event still targets Jan 11.
    for (let press = 0; press < 5; press++) fireEvent.keyDown(day("2027-01-11"), { key: "ArrowRight" });
    runFrames();
    expect(focusedDay()).toBe("2027-01-16");
    expect(day("2027-01-16")).toHaveAttribute("tabindex", "0");
    // The next press, after focus moved, steps once more.
    fireEvent.keyDown(day("2027-01-16"), { key: "ArrowRight" });
    runFrames();
    expect(focusedDay()).toBe("2027-01-17");
  });

  it("arrow keys sent with no gap each move exactly one day, with no animation frame in between", () => {
    const { day } = setup();
    day("2027-01-11").focus();
    // Ten presses back to back, each sent to whatever has focus at that moment (Playwright keyboard.press
    // with no pause). Every press commits and moves focus before the next one; no frame is ever needed.
    for (let press = 0; press < 10; press++) fireEvent.keyDown(document.activeElement!, { key: "ArrowRight" });
    expect(frames.size).toBe(0);
    expect(focusedDay()).toBe("2027-01-21");
    for (let press = 0; press < 3; press++) fireEvent.keyDown(document.activeElement!, { key: "ArrowDown" });
    expect(focusedDay()).toBe("2027-02-11");
    fireEvent.keyDown(document.activeElement!, { key: "ArrowLeft" });
    fireEvent.keyDown(document.activeElement!, { key: "ArrowUp" });
    expect(focusedDay()).toBe("2027-02-03");
  });

  it("steps from a synchronous ref when presses arrive before React renders", () => {
    const { day } = setup();
    day("2027-01-11").focus();
    // Four native keydowns inside one act(): React renders only after the last, so presses 2-4 arrive while
    // the DOM still shows (and focuses) Jan 11. Each must still step exactly one day.
    act(() => {
      for (let press = 0; press < 4; press++) day("2027-01-11").dispatchEvent(new KeyboardEvent("keydown", { key: "ArrowRight", bubbles: true, cancelable: true }));
    });
    expect(focusedDay()).toBe("2027-01-15");
    expect(day("2027-01-15")).toHaveAttribute("tabindex", "0");
    expect(frames.size).toBe(0);
  });

  it("steps from the day that has focus, not from an older focus position", () => {
    const { day } = setup();
    // Focus lands on another day without a pick (pointer focus or a screen reader cursor).
    day("2027-01-20").focus();
    fireEvent.keyDown(day("2027-01-20"), { key: "ArrowLeft" });
    runFrames();
    expect(focusedDay()).toBe("2027-01-19");
    fireEvent.keyDown(day("2027-01-19"), { key: "ArrowDown" });
    runFrames();
    expect(focusedDay()).toBe("2027-01-26");
  });

  it("shows the next months when held arrows cross into them, and focuses the day there", () => {
    const { day } = setup();
    day("2027-01-11").focus();
    // Seven weeks down in one burst: from January into March, past the two months on screen.
    for (let press = 0; press < 7; press++) fireEvent.keyDown(day("2027-01-11"), { key: "ArrowDown" });
    runFrames();
    expect(focusedDay()).toBe("2027-03-01");
    expect(screen.getByRole("grid", { name: "March 2027" })).toBeInTheDocument();
  });

  it("on a narrow screen (one month shown) arrows past the month's end show the next month and focus the day", () => {
    // globals.css, max-width 720px: the second month is hidden. A day there cannot take focus.
    const narrow = document.createElement("style");
    narrow.textContent = ".cal-months .cal-month + .cal-month { display: none; }";
    document.head.append(narrow);
    try {
      const { day } = setup("2027-01-25");
      day("2027-01-25").focus();
      fireEvent.keyDown(day("2027-01-25"), { key: "ArrowDown" });
      runFrames();
      expect(focusedDay()).toBe("2027-02-01");
      expect(screen.getByRole("grid", { name: "February 2027" })).toBeVisible();
      // (The months sliding out may still be in the DOM; the focused day is the one in the months now shown.)
      const february = document.activeElement as HTMLElement;
      expect(february.closest("[data-months]")).toHaveAttribute("data-months", "2027-02-01");
      expect(february).toHaveAttribute("tabindex", "0");
      // And back: the previous month is shown again.
      fireEvent.keyDown(february, { key: "ArrowLeft" });
      runFrames();
      expect(focusedDay()).toBe("2027-01-31");
      expect(screen.getByRole("grid", { name: "January 2027" })).toBeVisible();
    } finally {
      narrow.remove();
    }
  });

  it("does not move into past days and ignores keys outside the day grid", () => {
    const { day } = setup("2027-01-06");
    day("2027-01-06").focus();
    fireEvent.keyDown(day("2027-01-06"), { key: "ArrowUp" });
    runFrames();
    expect(focusedDay()).toBe("2027-01-06");
    const next = screen.getByRole("button", { name: "Next month" });
    next.focus();
    fireEvent.keyDown(next, { key: "ArrowRight" });
    expect(frames.size).toBe(0);
    expect(document.activeElement).toBe(next);
  });
});
