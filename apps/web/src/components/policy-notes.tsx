"use client";

import { useCopy } from "#copy";
import { Accordion } from "@heroui/react/accordion";
import type { ReactNode } from "react";

// HeroUI accordion for secondary reference notes. Prices and cancellation terms never live in here.
export function PolicyNotes({ items }: { items: { id: string; title: string; body: ReactNode }[] }) {
  const tx=useCopy();
  return <Accordion className="accordion">
    {items.map((item) => <Accordion.Item key={item.id} id={item.id}>
      <Accordion.Heading>
        <Accordion.Trigger>{tx(item.title)}<Accordion.Indicator /></Accordion.Trigger>
      </Accordion.Heading>
      <Accordion.Panel>
        <Accordion.Body>{tx(item.body)}</Accordion.Body>
      </Accordion.Panel>
    </Accordion.Item>)}
  </Accordion>;
}
