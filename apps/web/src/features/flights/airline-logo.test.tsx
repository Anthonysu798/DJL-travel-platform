import { readdirSync } from "node:fs";
import { join } from "node:path";
import { fireEvent, render } from "@testing-library/react";
import { expect, it } from "vitest";
import { flightView } from "@/features/products/flight-view";
import { offer } from "@/test/fixtures";
import { AirlineLogo } from "./airline-logo";

it("shows the owner logo without changing the accessible carrier name", () => {
  const flight = offer("flight", { title: "Iberia" });
  const Body = flightView.ResultBody;
  const { container, getByRole } = render(
    <Body offer={{ ...flight, details: { ...flight.details, carrierCode: "IB" } }} />,
  );
  expect(getByRole("heading", { name: "Iberia" })).toBeVisible();
  const logo = container.querySelector(".carrier-logo img");
  expect(logo).toHaveAttribute("src", "/images/airlines/IB.svg");
  expect(logo).toHaveAttribute("alt", "");
});

it("resolves every bundled mark, including the Duffel sandbox carrier", () => {
  const files = readdirSync(join(process.cwd(), "public/images/airlines")).filter((f) => f.endsWith(".svg"));
  expect(files).toEqual(expect.arrayContaining(["ZZ.svg", "IB.svg", "BA.svg", "AC.svg"]));
  const { container, rerender } = render(<AirlineLogo />);
  for (const file of files) {
    rerender(<AirlineLogo code={file.slice(0, 2).toLowerCase()} />);
    expect(container.querySelector("img")).toHaveAttribute("src", "/images/airlines/" + file);
  }
});

it("uses a plane for missing, unsupported or broken marks and recovers for the next carrier", () => {
  const { container, rerender } = render(<AirlineLogo />);
  for (const code of [undefined, "", "XX", "../BA", "https://example.invalid/IB.svg"]) {
    rerender(<AirlineLogo code={code} />);
    expect(container.querySelector("img")).toBeNull();
    expect(container.querySelector("svg")).toBeInTheDocument();
  }
  rerender(<AirlineLogo code="BA" />);
  fireEvent.error(container.querySelector("img")!);
  expect(container.querySelector("svg")).toBeInTheDocument();
  rerender(<AirlineLogo code="ZZ" />);
  expect(container.querySelector("img")).toHaveAttribute("src", "/images/airlines/ZZ.svg");
});
