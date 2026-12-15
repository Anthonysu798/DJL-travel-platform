"use client";
import { useState } from "react";
import { useCopy } from "#copy";
import { Check, ChevronDown, Clock, Coins, Plane, SlidersHorizontal } from "@/components/icons";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuTrigger,
  DropdownMenuRadioItem,
  DropdownMenuRadioGroup,
  DropdownMenuItemIndicator,
} from "@/components/ui/dropdown-menu";
import { searchProduct } from "@/lib/products";

export function FlightFilter({ name, value }: { name: "stops" | "sort"; value: string }) {
  const tx = useCopy();
  const choices =
    name === "stops"
      ? [
          { value: "", label: "Any stops" },
          { value: "0", label: "Nonstop" },
          { value: "1", label: "Up to 1 stop" },
        ]
      : [
          { value: "", label: "Recommended" },
          { value: "price", label: "Lowest total" },
          ...searchProduct("flights").sortOptions,
        ];
  const [selection, setSelection] = useState(value);
  const current = choices.find((choice) => choice.value === selection) ?? choices[0];
  const label = tx(name === "stops" ? "Stops" : "Sort by");
  const icon = (code: string) =>
    name === "stops" ? Plane : code === "duration" ? Clock : code === "price" ? Coins : SlidersHorizontal;
  const Icon = icon(current.value);
  return (
    <>
      <input type="hidden" name={name} value={current.value} />
      <DropdownMenu modal={false}>
        <DropdownMenuTrigger
          className="flight-select"
          id={"filter-" + name}
          value={current.value}
          aria-label={label + ", " + tx(current.label)}
        >
          <Icon size={18} aria-hidden />
          {tx(current.label)}
          <ChevronDown size={16} aria-hidden />
        </DropdownMenuTrigger>
        <DropdownMenuContent
          className="flight-options"
          sideOffset={6}
          align="start"
          collisionPadding={10}
          aria-label={label}
        >
          <DropdownMenuRadioGroup value={current.value} onValueChange={setSelection}>
            {choices.map((option) => {
              const Mark = icon(option.value);
              return (
                <DropdownMenuRadioItem key={option.value} value={option.value} className="flight-choice">
                  <Mark size={18} aria-hidden />
                  {tx(option.label)}
                  <DropdownMenuItemIndicator>
                    <Check size={16} weight="bold" aria-hidden />
                  </DropdownMenuItemIndicator>
                </DropdownMenuRadioItem>
              );
            })}
          </DropdownMenuRadioGroup>
        </DropdownMenuContent>
      </DropdownMenu>
    </>
  );
}
