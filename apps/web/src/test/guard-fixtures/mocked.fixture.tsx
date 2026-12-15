// PM decision 32 fixture (control): the same kind of render with the motion module mocked, as the listing tests do.
// No ScrollTrigger interval starts, so the guard lets the file pass.
import { Message } from "@/i18n/client";
import { expect, it, vi } from "vitest";
import { render, screen } from "@testing-library/react";

vi.mock("@/features/cars/reveal-motion", () => import("@/test/motion-stub"));
import { RevealMotion } from "@/features/cars/reveal-motion";

it("renders the mocked motion module", () => {
  render(<RevealMotion className="car-prompt"><p><Message value={"mocked fixture"}/></p></RevealMotion>);
  expect(screen.getByText("mocked fixture")).toBeInTheDocument();
});
