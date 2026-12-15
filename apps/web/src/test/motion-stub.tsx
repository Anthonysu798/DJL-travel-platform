// Pass-through stand-in for the GSAP motion wrapper in component tests (PM decision 27). Importing the real
// @/features/cars/reveal-motion registers ScrollTrigger, which starts a 250 ms setInterval on the real timers at
// import time. That interval outlives the jsdom environment and intermittently failed web-vitest after teardown
// ("requestAnimationFrame is not defined", gsap/ScrollTrigger.js _sync). Every test file that loads the result
// listings (ResultRow, CarPrompt) mocks the module with this one:
//
//   vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));
//
// It keeps the same wrapper element and class, so markup assertions are unchanged, and runs no motion.
import type { ReactNode } from "react";

export function RevealMotion({ children, className }: { children: ReactNode; className?: string }) {
  return <div className={className}>{children}</div>;
}
