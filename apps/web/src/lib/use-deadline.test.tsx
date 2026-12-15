// The one-shot deadline timer shared by the trip receipt, the detail timelines and checkout: it fires exactly
// at the instant (never 1 ms early), reaches deadlines beyond setTimeout's 2^31-1 ms limit, and leaves no timer
// behind on unmount.
import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";
import { act, render, screen } from "@testing-library/react";
import { maxTimerDelay, useDeadline } from "./use-deadline";

function Probe({ at, onReach }: { at?: string; onReach?: () => void }) {
  const passed = useDeadline(at, onReach);
  return <p data-testid="probe">{passed ? "passed" : "ahead"}</p>;
}
const shown = () => screen.getByTestId("probe").textContent;
const start = Date.parse("2027-01-09T15:00:00.000Z");

beforeEach(() => {
  vi.useFakeTimers();
  vi.setSystemTime(start);
});
afterEach(() => vi.useRealTimers());

describe("useDeadline", () => {
  it("re-renders exactly at the instant, not 1 ms before, and reports it once", async () => {
    const onReach = vi.fn();
    const at = new Date(start + 60_000).toISOString();
    render(<Probe at={at} onReach={onReach} />);
    expect(shown()).toBe("ahead");
    await act(async () => { await vi.advanceTimersByTimeAsync(59_999); });
    expect(shown()).toBe("ahead");
    expect(onReach).not.toHaveBeenCalled();
    await act(async () => { await vi.advanceTimersByTimeAsync(1); });
    expect(shown()).toBe("passed");
    expect(Date.now()).toBe(Date.parse(at));
    expect(onReach).toHaveBeenCalledTimes(1);
    await act(async () => { await vi.advanceTimersByTimeAsync(maxTimerDelay); });
    expect(onReach).toHaveBeenCalledTimes(1);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("reaches a deadline more than 2^31-1 ms away in capped steps instead of firing at once", async () => {
    const onReach = vi.fn();
    const far = start + 40 * 24 * 3600_000; // 40 days: beyond the ~24.8-day setTimeout limit
    render(<Probe at={new Date(far).toISOString()} onReach={onReach} />);
    await act(async () => { await vi.advanceTimersByTimeAsync(1); });
    expect(shown()).toBe("ahead");
    await act(async () => { await vi.advanceTimersByTimeAsync(maxTimerDelay); });
    expect(shown()).toBe("ahead");
    expect(onReach).not.toHaveBeenCalled();
    expect(vi.getTimerCount()).toBe(1);
    await act(async () => { await vi.advanceTimersByTimeAsync(far - Date.now() - 1); });
    expect(shown()).toBe("ahead");
    await act(async () => { await vi.advanceTimersByTimeAsync(1); });
    expect(shown()).toBe("passed");
    expect(onReach).toHaveBeenCalledTimes(1);
  });

  it("clears its timer on unmount, so nothing fires afterwards", async () => {
    const onReach = vi.fn();
    const { unmount } = render(<Probe at={new Date(start + 5_000).toISOString()} onReach={onReach} />);
    expect(vi.getTimerCount()).toBe(1);
    unmount();
    expect(vi.getTimerCount()).toBe(0);
    await act(async () => { await vi.advanceTimersByTimeAsync(10_000); });
    expect(onReach).not.toHaveBeenCalled();
  });

  it("re-arms for a new instant and drops the old timer", async () => {
    const onReach = vi.fn();
    const { rerender } = render(<Probe at={new Date(start + 5_000).toISOString()} onReach={onReach} />);
    rerender(<Probe at={new Date(start + 20_000).toISOString()} onReach={onReach} />);
    expect(vi.getTimerCount()).toBe(1);
    await act(async () => { await vi.advanceTimersByTimeAsync(10_000); });
    expect(onReach).not.toHaveBeenCalled();
    await act(async () => { await vi.advanceTimersByTimeAsync(10_000); });
    expect(onReach).toHaveBeenCalledTimes(1);
  });

  it("an instant already reached is reported on the next task, never inside render; none or a bad one sets no timer", async () => {
    const onReach = vi.fn();
    render(<Probe at={new Date(start - 1).toISOString()} onReach={onReach} />);
    expect(shown()).toBe("passed");
    expect(onReach).not.toHaveBeenCalled();
    await act(async () => { await vi.advanceTimersByTimeAsync(0); });
    expect(onReach).toHaveBeenCalledTimes(1);
    for (const at of [undefined, "", "not a date"]) {
      const { unmount } = render(<Probe at={at} />);
      expect(vi.getTimerCount()).toBe(0);
      unmount();
    }
  });

  // A laptop that sleeps past the deadline (or a clock corrected by the system) moves Date.now() without running the
  // pending timer, which then fires late by the time slept. The hook re-checks when the page is shown or focused again.
  it.each([
    ["visibilitychange", document],
    ["focus", window],
    ["pageshow", window],
  ] as const)("re-checks on %s after the wall clock jumped past the instant without the timer firing", async (event, target) => {
    const onReach = vi.fn();
    const at = start + 10 * 3600_000;
    render(<Probe at={new Date(at).toISOString()} onReach={onReach} />);
    expect(shown()).toBe("ahead");
    vi.setSystemTime(at + 2 * 3600_000); // asleep for 12 hours: no timer ran
    expect(shown()).toBe("ahead");
    await act(async () => { target.dispatchEvent(new Event(event)); });
    expect(shown()).toBe("passed");
    expect(onReach).toHaveBeenCalledTimes(1);
    // The old timer was replaced, not left to fire a second time.
    await act(async () => { await vi.advanceTimersByTimeAsync(maxTimerDelay); });
    expect(onReach).toHaveBeenCalledTimes(1);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("a re-check before the instant keeps one timer and still fires exactly once at the instant", async () => {
    const onReach = vi.fn();
    const at = start + 60_000;
    render(<Probe at={new Date(at).toISOString()} onReach={onReach} />);
    await act(async () => { await vi.advanceTimersByTimeAsync(30_000); });
    await act(async () => { document.dispatchEvent(new Event("visibilitychange")); window.dispatchEvent(new Event("focus")); });
    expect(vi.getTimerCount()).toBe(1);
    expect(shown()).toBe("ahead");
    await act(async () => { await vi.advanceTimersByTimeAsync(29_999); });
    expect(onReach).not.toHaveBeenCalled();
    await act(async () => { await vi.advanceTimersByTimeAsync(1); });
    expect(shown()).toBe("passed");
    expect(onReach).toHaveBeenCalledTimes(1);
    expect(vi.getTimerCount()).toBe(0);
  });

  it("removes its page listeners on unmount", async () => {
    const onReach = vi.fn();
    const at = start + 60_000;
    const { unmount } = render(<Probe at={new Date(at).toISOString()} onReach={onReach} />);
    unmount();
    vi.setSystemTime(at + 1);
    document.dispatchEvent(new Event("visibilitychange"));
    window.dispatchEvent(new Event("focus"));
    await act(async () => { await vi.advanceTimersByTimeAsync(0); });
    expect(onReach).not.toHaveBeenCalled();
    expect(vi.getTimerCount()).toBe(0);
  });
});
