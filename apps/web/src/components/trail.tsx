"use client";

import { useCopy } from "#copy";
import { Breadcrumbs } from "@heroui/react/breadcrumbs";

// HeroUI breadcrumbs: the last item is the current page.
export function Trail({ items }: { items: { label: string; href?: string }[] }) {
  const tx=useCopy();
  return <nav aria-label={tx("Breadcrumb")}>
    <Breadcrumbs>
      {items.map((item, index) => <Breadcrumbs.Item key={item.label + index} href={index === items.length - 1 ? undefined : item.href}>
        {tx(item.label)}
      </Breadcrumbs.Item>)}
    </Breadcrumbs>
  </nav>;
}
