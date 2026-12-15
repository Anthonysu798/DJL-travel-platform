"use client";

import { useCopy } from "#copy";
import { useEffect, useRef, useState } from "react";
import { usePathname } from "next/navigation";
import { LayoutGroup, motion, useReducedMotion } from "motion/react";
import { Workspace } from "@/components/icons";
import { modules, type Module } from "@/lib/modules";

type Entry = { href: string; label: string; icon: typeof Workspace };

export function isCurrent(path: string, href: string) {
  return href === "/staff" ? path === "/staff" : path === href || path.startsWith(href + "/");
}

// Module rail. The current page carries a lemon pill, aria-current and an ink dot (a cue that is
// not colour alone). A muted hover pill follows the pointer or keyboard focus; it does not move
// under reduced motion. Links stay plain anchors so every navigation goes back through the server.
export function WorkspaceNav({ permitted }: { permitted: Module[] }) {
  const tx=useCopy();
  const path = usePathname() ?? "";
  const reduceMotion = useReducedMotion();
  const [hovered, setHovered] = useState<string | null>(null);
  const navRef = useRef<HTMLElement>(null);

  // On narrow screens the rail is a horizontal strip; bring the current item into view.
  useEffect(() => {
    const nav = navRef.current;
    const active = nav?.querySelector<HTMLElement>('[aria-current="page"]');
    if (!nav || !active || nav.scrollWidth <= nav.clientWidth) return;
    const offset = active.getBoundingClientRect().left - nav.getBoundingClientRect().left;
    if (offset < 0 || offset + active.offsetWidth > nav.clientWidth) nav.scrollLeft += offset - 8;
  }, [path]);
  const entries: Entry[] = [
    { href: "/staff", label: "Workspace", icon: Workspace },
    ...permitted.map((module) => ({ href: `/staff/${module}`, label: modules[module].label, icon: modules[module].icon })),
  ];

  return <nav ref={navRef} className="staff-nav" aria-label={tx("Staff modules")}>
    <LayoutGroup id="staff-nav">
      <ul className="staff-nav-items" onMouseLeave={() => setHovered(null)}>
        {entries.map(({ href, label, icon: Icon }) => {
          const current = isCurrent(path, href);
          return <li key={href}>
            <a href={href} className="staff-nav-link" aria-current={current ? "page" : undefined}
              onMouseEnter={() => setHovered(href)} onFocus={() => setHovered(href)} onBlur={() => setHovered(null)}>
              {hovered === href && !current && <motion.span className="staff-nav-hover" layoutId="staff-nav-hover" aria-hidden="true"
                transition={reduceMotion ? { duration: 0 } : { type: "spring", stiffness: 520, damping: 40 }} />}
              <Icon aria-hidden data-icon="inline-start" size={18} />
              <span className="staff-nav-label">{tx(label)}</span>
              {current && <span className="staff-nav-dot" aria-hidden="true" />}
            </a>
          </li>;
        })}
      </ul>
    </LayoutGroup>
  </nav>;
}
