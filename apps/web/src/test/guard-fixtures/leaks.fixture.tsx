// PM decision 32 fixture: renders the real home motion module with NO mock, so ScrollTrigger's 250 ms interval is
// still running when the file ends. Its test passes; the setup's afterAll guard must fail the file anyway.
import { Message } from "@/i18n/client";
import { expect, it } from "vitest";
import { render, screen } from "@testing-library/react";
import { HomeMotion } from "@/features/home/home-motion";

it("renders the real motion module", () => {
  render(<HomeMotion><p><Message value={"leak fixture"}/></p></HomeMotion>);
  expect(screen.getByText("leak fixture")).toBeInTheDocument();
});
