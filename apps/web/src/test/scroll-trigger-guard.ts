// Safety net for PM decision 27. GSAP's ScrollTrigger starts `setInterval(_sync, 250)` on the real timers as soon
// as it is registered in a window (that is, when a motion module is imported in jsdom). The interval is never
// cleared, so once the test file ends and jsdom is torn down it can fire and throw "requestAnimationFrame is not
// defined", which vitest reports as an unhandled error against whichever file was running.
//
// Test files that load the listings mock the motion module (src/test/motion-stub.tsx), so normally no interval
// starts. vitest.setup.ts also installs this tracker, which records an interval only when ScrollTrigger itself
// started it. In afterAll, before the environment is torn down, assertNoScrollTriggerIntervals() stops any interval
// still running and FAILS the test file (PM decision 32): a file that drops its motion mock is caught on every run,
// not only on the run where the leaked interval happens to fire after teardown. Nothing else is touched.
type IntervalId = ReturnType<typeof setInterval>;

const state = globalThis as typeof globalThis & {
  __djlScrollTriggerIntervals?: Set<IntervalId>;
  __djlRealClearInterval?: typeof clearInterval;
};

// Only the direct caller counts (in a stack taken inside the wrapper, line 0 is "Error", 1 the wrapper, 2 the
// caller): timers that jsdom starts while ScrollTrigger asks it for a frame are jsdom's own and are left alone.
const fromScrollTrigger = (stack: string | undefined) => /[\\/]gsap[\\/](dist[\\/])?ScrollTrigger(\.min)?\.js/.test(stack?.split("\n")[2] ?? "");

/** Wrap the global setInterval once per worker, so intervals ScrollTrigger starts are recorded. */
export function trackScrollTriggerIntervals() {
  if (state.__djlScrollTriggerIntervals) return;
  const tracked = new Set<IntervalId>();
  const realSet = globalThis.setInterval;
  state.__djlScrollTriggerIntervals = tracked;
  const realClear = globalThis.clearInterval;
  state.__djlRealClearInterval = realClear;
  globalThis.setInterval = function setInterval(this: unknown, ...args: Parameters<typeof realSet>) {
    const id = realSet.apply(this, args);
    if (fromScrollTrigger(new Error().stack)) tracked.add(id);
    return id;
  } as typeof realSet;
  // An interval ScrollTrigger stops itself (ScrollTrigger.disable) is no longer running, so it is no longer a leak.
  globalThis.clearInterval = function clearInterval(this: unknown, id?: Parameters<typeof realClear>[0]) {
    if (id !== undefined) tracked.delete(id as IntervalId);
    return realClear.call(this, id);
  } as typeof realClear;
}

/** How many ScrollTrigger intervals are still recorded (started and not yet stopped by this guard). */
export function scrollTriggerIntervals() {
  return state.__djlScrollTriggerIntervals?.size ?? 0;
}

/** Clear every recorded ScrollTrigger interval with the real clearInterval (fake timers may still be installed). */
export function stopScrollTriggerIntervals() {
  const tracked = state.__djlScrollTriggerIntervals;
  const clear = state.__djlRealClearInterval ?? clearInterval;
  if (!tracked) return 0;
  const stopped = tracked.size;
  for (const id of tracked) clear(id);
  tracked.clear();
  return stopped;
}

/** The message a test file fails with when a ScrollTrigger timer is still running at teardown (PM decision 32). */
export function leakedScrollTriggerMessage(count: number) {
  return `${count} GSAP ScrollTrigger interval${count === 1 ? " is" : "s are"} still running at teardown `
    + "(each one calls requestAnimationFrame every 250 ms and throws \"requestAnimationFrame is not defined\" once jsdom is gone). "
    + "This test file loaded the real GSAP motion module (directly or through a component it renders). Fix: mock it at the top of the test file, e.g. "
    + "vi.mock(\"@/features/cars/reveal-motion\", () => import(\"@/test/motion-stub\")) "
    + "(and the same for @/features/home/home-motion if the file renders the home page), "
    + "or, in a test that loads the real module on purpose, call stopScrollTriggerIntervals() before the file ends.";
}

/**
 * afterAll guard (PM decision 32): stop every ScrollTrigger interval still running, so none can fire after jsdom is
 * torn down, then throw if there was one, which fails the test file with a message that names the fix.
 */
export function assertNoScrollTriggerIntervals() {
  const leaked = stopScrollTriggerIntervals();
  if (leaked > 0) throw new Error(leakedScrollTriggerMessage(leaked));
}
