import { render, screen } from "@testing-library/react";
import { expect, it } from "vitest";
import { FareLoading, FeaturedLoading } from "./fare-loading";

it("reserves one row per leg with the submitted direction and no selectable offers", () => {
  const query = { origin: "YYZ", destination: "LHR", journey: "one-way" };
  const { container, rerender } = render(<FareLoading query={query} />);
  expect(screen.getByRole("status")).toHaveTextContent("Loading fares");
  expect(container.querySelectorAll(".fare-itinerary > li")).toHaveLength(3);
  expect(container.querySelectorAll("a,button,input,summary")).toHaveLength(0);
  expect(container.querySelector(".result-list")?.closest("[inert]")).toHaveAttribute("aria-hidden", "true");
  rerender(<FareLoading query={{ ...query, journey: "round-trip", sort: "duration" }} />);
  expect(container.querySelectorAll(".fare-itinerary > li")).toHaveLength(6);
  expect(container.querySelector(".fare-itinerary li:last-child")).toHaveTextContent("LHRYYZ");
  expect(container.querySelector(".fare-choice-loading[aria-current]")).toHaveTextContent("Fastest");
});

it("does not echo unvalidated airport input or display pretend results on discovery", () => {
  const { container, rerender } = render(<FareLoading query={{ origin: "invalid", destination: "CDG" }} />);
  expect(container).not.toHaveTextContent("INVALID");
  rerender(<FeaturedLoading />);
  expect(screen.getByRole("heading")).toHaveTextContent("Popular routes");
  expect(container.querySelector(".result-row")).toBeNull();
  expect(container.querySelectorAll(".route-option")).toHaveLength(6);
});
