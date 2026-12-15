import { render, screen } from "@testing-library/react";
import { expect, it } from "vitest";
import userEvent from "@testing-library/user-event";
import { AirportField } from "./airport-field";
it("chooses an airport by city without posting the display label", async () => {
  const user = userEvent.setup();
  render(<AirportField name="to" id="to" aria-label="To" />);
  const box = screen.getByRole("combobox", { name: "To" });
  await user.type(box, "Tokyo");
  await user.click(await screen.findByRole("option", { name: /Haneda/ }));
  expect(box).toHaveValue("HND");
  expect(box).toHaveAttribute("aria-expanded", "false");
});

it("opens a country and commits only the airport code with the keyboard", async () => {
  const user = userEvent.setup();
  render(<AirportField id="from" name="from" aria-label="From" />);
  const box = screen.getByRole("combobox");
  await user.type(box, "Singapore");
  await user.click(await screen.findByRole("option", { name: /Singapore Airports · \d+/ }));
  await user.keyboard("{ArrowDown}{Enter}");
  expect(box).toHaveValue("SIN");
  expect(box).toHaveAttribute("aria-expanded", "false");
});
