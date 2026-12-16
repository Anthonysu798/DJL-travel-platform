"use client";

import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { splitLocalePath } from "@/lib/locale-path";
import { useEffect, useRef, useState } from "react";
import { Dialog } from "radix-ui";
import { LayoutGroup, motion, useReducedMotion } from "motion/react";
import { useCopy } from "#copy";
import { LanguagePicker } from "@/i18n/language-picker";
import {
  ArrowUpRight,
  Car,
  Check,
  ChevronDown,
  ChevronRight,
  Discover,
  Headset,
  LayoutDashboard,
  LogOut,
  Luggage,
  UserRoundCog,
} from "@/components/icons";
import {
  DropdownMenu,
  DropdownMenuContent,
  DropdownMenuGroup,
  DropdownMenuItem,
  DropdownMenuLabel,
  DropdownMenuSeparator,
  DropdownMenuTrigger,
} from "@/components/ui/dropdown-menu";
import { clearTravelerDrafts, endTravelerSession as signOut, observeSessionChanges } from "@/lib/browser-session";
import { watchSessionReturn, type ReturnDenial } from "../../../../packages/browser-session/return";
import { duffel, enabledProducts } from "@/lib/products";
import { BrandMark } from "./brand-mark";

const explore = { href: "/", label: "Explore", icon: Discover };
const routes = [
  ...enabledProducts().map(({ route, label, icon }) => ({ href: "/" + route, label, icon })),
  ...(duffel ? [{ href: "/cars", label: "Car rates", icon: Car }] : []),
  { href: "/trips", label: "My trips", icon: Luggage },
];
const support = { href: "/support", label: "Support", icon: Headset };
const profileLinks = [
  { href: "/account", label: "Dashboard", icon: LayoutDashboard },
  { href: "/account#details", label: "Traveler details", icon: UserRoundCog },
];

function profileName(alias: string) {
  const name = alias.replace("_", " ");
  return name.charAt(0).toUpperCase() + name.slice(1);
}

function Wordmark() {
  return (
    <span className="nav-brand">
      <BrandMark size={38} />
      <span>
        <b>DJL</b> Travel
      </span>
    </span>
  );
}

function Profile({ alias, compact = false }: { alias: string; compact?: boolean }) {
  const tx = useCopy();
  const name = profileName(alias);
  const initials = name
    .split(" ")
    .map((part) => part[0])
    .join("")
    .slice(0, 2)
    .toUpperCase();
  return (
    <>
      <span className="account-avatar is-signed-in" aria-hidden>
        {initials}
      </span>
      <span className="nav-person">
        <strong>{name}</strong>
        {!compact && <small>{tx("Traveler account")}</small>}
      </span>
    </>
  );
}

function AccountMenu({ alias }: { alias: string }) {
  const tx = useCopy();
  const router = useRouter();
  return (
    <DropdownMenu modal={false}>
      <DropdownMenuTrigger
        className="account-trigger"
        aria-label={tx.msg("Account menu, {0}", profileName(alias))}
      >
        <Profile alias={alias} compact />
        <ChevronDown size={15} className="account-chevron" aria-hidden />
      </DropdownMenuTrigger>
      <DropdownMenuContent className="account-menu" collisionPadding={12}>
        <DropdownMenuLabel className="account-menu-head">
          <Profile alias={alias} />
        </DropdownMenuLabel>
        <DropdownMenuSeparator />
        <DropdownMenuGroup>
          {[...profileLinks, support].map(({ href, label, icon: Icon }) => (
            <DropdownMenuItem key={href} onSelect={() => router.push(href)}>
              <Icon aria-hidden />
              {tx(label)}
            </DropdownMenuItem>
          ))}
        </DropdownMenuGroup>
        <DropdownMenuSeparator />
        <DropdownMenuItem variant="danger" onSelect={signOut}>
          <LogOut aria-hidden />
          {tx("Sign out")}
        </DropdownMenuItem>
      </DropdownMenuContent>
    </DropdownMenu>
  );
}

function DesktopLinks({ current }: { current?: string }) {
  const tx = useCopy();
  const reduce = useReducedMotion();
  return (
    <nav className="nav-links" aria-label={tx("Main navigation")}>
      <LayoutGroup id="traveler-destinations">
        {[explore, ...routes].map(({ href, label, icon: Icon }) => {
          const active = href === current;
          return (
            <Link key={href} href={href} aria-current={active ? "page" : undefined}>
              {active && (
                <motion.span
                  aria-hidden
                  className="nav-selection"
                  layoutId="selected-route"
                  transition={reduce ? { duration: 0 } : { duration: 0.22, ease: [0.22, 1, 0.36, 1] }}
                />
              )}
              <Icon size={19} aria-hidden />
              <span>{tx(label)}</span>
            </Link>
          );
        })}
      </LayoutGroup>
    </nav>
  );
}

function MobileMenu({ alias, current }: { alias: string | null; current?: string }) {
  const tx = useCopy();
  const [open, setOpen] = useState(false);
  const trigger = useRef<HTMLButtonElement>(null);
  const path = usePathname();
  useEffect(() => {
    setOpen(false);
  }, [path]);
  // The CSS breakpoint also depends on locale and the number of enabled products.
  useEffect(() => {
    if (!open || !trigger.current) return;
    const button = trigger.current;
    const resize = new ResizeObserver(() => {
      if (!button.getClientRects().length) setOpen(false);
    });
    resize.observe(button);
    return () => resize.disconnect();
  }, [open]);
  return (
    <Dialog.Root open={open} onOpenChange={setOpen}>
      <Dialog.Trigger ref={trigger} className="nav-toggle" aria-label={tx("Toggle navigation")}>
        <span className="nav-bars" aria-hidden>
          <i />
          <i />
          <i />
        </span>
      </Dialog.Trigger>
      <Dialog.Portal>
        <Dialog.Overlay className="nav-dim" />
        <Dialog.Content className="nav-sheet" aria-describedby={undefined}>
          <Dialog.Title className="sr-only">{tx("Main navigation")}</Dialog.Title>
          <div className="nav-sheet-top">
            <Wordmark />
            <LanguagePicker />
            <Dialog.Close className="nav-close" aria-label={tx("Close navigation")}>
              <span className="nav-bars" aria-hidden>
                <i />
                <i />
              </span>
            </Dialog.Close>
          </div>
          <nav aria-label={tx("Main navigation")}>
            <Dialog.Close asChild>
              <Link href="/" className="nav-explore" aria-current={current === "/" ? "page" : undefined}>
                <span>{tx("Explore destinations")}</span>
                <ArrowUpRight size={22} aria-hidden />
              </Link>
            </Dialog.Close>
            {routes.map(({ href, label, icon: Icon }) => (
              <Dialog.Close key={href} asChild>
                <Link href={href} className="nav-row" aria-current={current === href ? "page" : undefined}>
                  <Icon size={22} aria-hidden />
                  {tx(label)}
                  {current === href ? (
                    <Check size={18} aria-hidden />
                  ) : (
                    <ChevronRight size={17} aria-hidden />
                  )}
                </Link>
              </Dialog.Close>
            ))}
          </nav>
          <div className="nav-sheet-account">
            {alias && (
              <div className="nav-identity">
                <Profile alias={alias} />
              </div>
            )}
            {[...(alias ? profileLinks : []), support].map(({ href, label, icon: Icon }) => (
              <Dialog.Close key={href} asChild>
                <Link href={href} className="nav-row" aria-current={current === href ? "page" : undefined}>
                  <Icon size={20} aria-hidden />
                  {tx(label)}
                  <ChevronRight size={17} aria-hidden />
                </Link>
              </Dialog.Close>
            ))}
            {alias ? (
              <button className="nav-row nav-signout" onClick={() => { setOpen(false); void signOut(); }}>
                <LogOut size={20} aria-hidden />
                {tx("Sign out")}
              </button>
            ) : (
              <div className="nav-join">
                <Dialog.Close asChild>
                  <Link href="/account" className="nav-login">
                    {tx("Log in")}
                  </Link>
                </Dialog.Close>
                <Dialog.Close asChild>
                  <Link href="/account?mode=create" className="nav-register">
                    {tx("Sign up")}
                    <ArrowUpRight size={17} aria-hidden />
                  </Link>
                </Dialog.Close>
              </div>
            )}
          </div>
        </Dialog.Content>
      </Dialog.Portal>
    </Dialog.Root>
  );
}

export function SiteNav({ alias }: { alias: string | null }) {
  const tx = useCopy();
  const path = usePathname();
  const [scrolled, setScrolled] = useState(false);
  const sentinel = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    let changing = false;
    const changed = (reason?: ReturnDenial) => {
      if (changing) return;
      changing = true;
      clearTravelerDrafts(reason === "expired" ? alias : null);
      // Remove old private content before starting the authenticated render.
      document.body.inert = true;
      document.body.hidden = true;
      window.location.replace("/account");
    };
    const stop = observeSessionChanges(changed);
    const stopReturn = alias
      ? watchSessionReturn({ alias, audience: "traveler", role: "traveler" }, changed)
      : undefined;
    return () => { stop(); stopReturn?.(); };
  }, [alias]);
  useEffect(() => {
    if (!sentinel.current) return;
    const observer = new IntersectionObserver(([entry]) => setScrolled(!entry.isIntersecting));
    observer.observe(sentinel.current);
    return () => observer.disconnect();
  }, []);
  const route = splitLocalePath(path).path; // /fr/hotels is the hotels page too
  const current = [explore, ...routes, support].find(
    ({ href }) => route === href || route.startsWith(href + "/"),
  )?.href;
  return (
    <>
      <span ref={sentinel} className="topbar-sentinel" aria-hidden />
      <header
        className="topbar"
        data-scrolled={scrolled || undefined}
        data-expanded-catalog={routes.length > 3 || undefined}
      >
        <div className="nav-frame">
          <Link className="nav-home" href="/" aria-label={tx("DJL Travel home")}>
            <Wordmark />
          </Link>
          <DesktopLinks current={current} />
          <div id="nav-search-slot" />
          <div className="nav-actions">
            <LanguagePicker />
            <Link
              className="nav-help"
              href="/support"
              aria-label={tx("Support")}
              aria-current={current === support.href ? "page" : undefined}
            >
              <Headset size={19} aria-hidden />
              <span>{tx("Support")}</span>
            </Link>
            <span className="nav-divider" aria-hidden />
            {alias ? (
              <AccountMenu alias={alias} />
            ) : (
              <>
                <Link href="/account" className="nav-login">
                  {tx("Log in")}
                </Link>
                <Link href="/account?mode=create" className="nav-register">
                  {tx("Sign up")}
                  <ArrowUpRight size={17} aria-hidden />
                </Link>
              </>
            )}
            <MobileMenu current={current} alias={alias} />
          </div>
          <div className="search-progress" aria-hidden />
        </div>
      </header>
    </>
  );
}
