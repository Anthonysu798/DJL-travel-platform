import { fireEvent, render, screen } from "@testing-library/react";
import { expect, it } from "vitest";
import { TripLibrary } from "./trip-library";
import { Postcards } from "./postcards";

it("filters a mixed history and restores the full list after a failed search", () => {
  const entries = [
    {
      key: "booked",
      date: "2027-02-03",
      closed: false,
      search: "Vancouver YVR",
      content: <p>Flight receipt</p>,
    },
    { key: "closed", date: "2026-11-01", closed: true, search: "Toronto rental", content: <p>Returned car</p> },
  ];
  render(<TripLibrary entries={entries} />);
  expect(screen.getByText("February 2027")).toBeVisible();
  fireEvent.click(screen.getByRole("button", { name: /History/ }));
  expect(screen.queryByText("Flight receipt")).toBeNull();
  expect(screen.getByText("Returned car")).toBeVisible();
  fireEvent.change(screen.getByRole("searchbox"), { target: { value: "yvr" } });
  expect(screen.getByRole("status")).toHaveTextContent("No matching bookings");
  fireEvent.click(screen.getByRole("button", { name: "Show all bookings" }));
  expect(screen.getByText("Returned car")).toBeVisible();
  expect(screen.getByText("Flight receipt")).toBeVisible();
  fireEvent.change(screen.getByRole("searchbox"), { target: { value: " yVr " } });
  expect(screen.getByText("Flight receipt")).toBeVisible();
  expect(screen.queryByText("Returned car")).toBeNull();
});
it("rotates the destination link and keeps the route consistent with the photograph", () => {
  render(<Postcards />);
  expect(screen.getByRole("link")).toHaveAttribute("href", "/flights?origin=YUL&destination=CDG");
  fireEvent.click(screen.getByRole("button", { name: "Next destination" }));
  expect(screen.getByText("Vancouver, Canada")).toBeVisible();
  expect(screen.getByRole("link")).toHaveAttribute("href", "/flights?origin=YYZ&destination=YVR");
  fireEvent.click(screen.getByRole("button", { name: "Previous destination" }));
  expect(screen.getByText("Paris, France")).toBeVisible();
});

it("keeps gallery focus, route and selection together when navigating across the ends", () => {
  render(<Postcards />);
  const london = screen.getByRole("button", { name: "London" });
  const paris = screen.getByRole("button", { name: "Paris" });
  fireEvent.click(london);
  expect(screen.getByRole("link")).toHaveAttribute("href", "/flights?origin=YYZ&destination=LHR");
  fireEvent.keyDown(london, { key: "ArrowRight" });
  expect(paris).toHaveFocus();
  expect(paris).toHaveAttribute("aria-pressed", "true");
  expect(london).toHaveAttribute("aria-pressed", "false");
  fireEvent.keyDown(paris, { key: "ArrowLeft" });
  expect(london).toHaveFocus();
  expect(screen.getByRole("link")).toHaveAccessibleName(/London.*YYZ.*LHR.*View flights/);
});

it("swipes between destinations without treating vertical scrolling as a swipe", () => {
  render(<Postcards />);
  const scene = screen.getByRole("region");
  const swipe = (x: number, y: number) => {
    fireEvent.touchStart(scene, { touches: [{ clientX: 180, clientY: 180 }] });
    fireEvent.touchEnd(scene, { changedTouches: [{ clientX: x, clientY: y }] });
  };
  swipe(90, 50);
  expect(screen.getByRole("link")).toHaveTextContent("Paris");
  swipe(90, 170);
  expect(screen.getByRole("link")).toHaveTextContent("Vancouver");
  swipe(270, 180);
  expect(screen.getByRole("link")).toHaveTextContent("Paris");
});
