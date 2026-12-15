"use client";
import { useCopy } from "#copy";
import {LanguagePicker} from "@/i18n/language-picker";
import { useEffect, useRef, useState, type ReactNode } from "react";
import Link from "next/link";
import { BrandMark } from "@/components/brand-mark";
import {
  ArrowRight,
  ArrowUpRight,
  CalendarDays,
  Car,
  ChevronRight,
  CircleHelp,
  Compass,
  IdCard,
  LayoutDashboard,
  LifeBuoy,
  LogOut,
  Luggage,
  Plane,
  ReceiptText,
  Search,
  ShieldCheck,
  Ticket,
  UserRoundCog,
} from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Input } from "@/components/ui/input";
import {
  DropdownMenu,
  DropdownMenuTrigger,
  DropdownMenuContent,
  DropdownMenuItem,
} from "@/components/ui/dropdown-menu";
import { duffel, enabledProducts, productForKind } from "@/lib/products";
import { dateOnly, humanDate } from "@/lib/format";
import { SignOutButton, endTravelerSession } from "./account-panel";
import { useReady } from "@/lib/use-ready";
import { TravelCalendar, Explore, StatusChart } from "./travel-widgets";
import type { Booking } from "./itinerary";

const sections = [
  { id: "overview", label: "Overview", icon: LayoutDashboard },
  { id: "bookings", label: "Bookings", icon: Ticket },
  { id: "details", label: "Traveler details", icon: IdCard },
];
function Rail({ view, count, close }: { view: string; count: number; close: () => void }) {
  const tx=useCopy();
  return (
    <div className="ac-rail">
      <Link className="wordmark" href="/" aria-label={tx("DJL Travel home")}>
        <BrandMark size={36} />
        <span>
          <b>DJL</b> Travel
        </span>
      </Link>
      <nav aria-label={tx("Account sections")} onClick={close}>
        <p>{tx("My account")}</p>
        {sections.map(({ id, label, icon: Icon }) => (
          <a key={id} href={"#" + id} aria-current={view === id ? "page" : undefined}>
            <Icon size={19} />
            {tx(label)}
            {id === "bookings" && count > 0 && <span aria-hidden>{count}</span>}
          </a>
        ))}
        <Link href="/trips">
          <Luggage size={19} />{tx("My trips")}</Link>
        <p>{tx("Plan a trip")}</p>
        <Link href="/">
          <Compass size={19} />{tx("Explore")}</Link>
        {enabledProducts().map(({ route, label, icon: Icon }) => (
          <Link key={route} href={"/" + route}>
            <Icon size={19} />
            {tx(label)}
          </Link>
        ))}
        {duffel && (
          <Link href="/cars">
            <Car size={19} />{tx("Car rentals")}</Link>
        )}
      </nav>
      <div className="ac-bottom">
        <Link href="/support">
          <LifeBuoy size={19} />{tx("Support")}</Link>
        <SignOutButton />
      </div>
    </div>
  );
}

export function AccountDashboard({
  rows,
  refunds,
  name,
  today,
  welcome,
  warning,
  saved,
  children,
  test,
}: {
  rows: Booking[];
  refunds: string[];
  name: string;
  today: string;
  welcome: boolean;
  warning: string;
  saved: boolean;
  children: ReactNode;
  test: boolean;
}) {
  const tx=useCopy();
  const [view, setView] = useState(sections[0]);
  // The account menu and drawer are client-only controls. They can be in
  // the server HTML before the first click handler is attached.
  const ready = useReady();
  const [term, setTerm] = useState("");
  const [filter, setFilter] = useState("All");
  const [compact, setCompact] = useState(false);
  const [shortcut, setShortcut] = useState("Ctrl K");
  const drawer = useRef<HTMLDialogElement>(null);
  const search = useRef<HTMLInputElement>(null);
  const initials = name
    .split(" ")
    .map((p) => p[0])
    .join("")
    .slice(0, 2)
    .toUpperCase();
  const upcoming = rows.filter((r) => r.upcoming);
  const next = upcoming[0];
  const details = view.id === "details",
    overview = view.id === "overview";
  useEffect(() => {
    function sync() {
      setView(
        location.hash === "#upcoming"
          ? sections[1]
          : (sections.find((s) => "#" + s.id === location.hash) ?? sections[0]),
      );
      setTerm("");
      setFilter(location.hash === "#upcoming" ? "Upcoming" : "All");
      if (window.scrollY) window.scrollTo(0, 0);
    }
    function key(e: KeyboardEvent) {
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === "k") {
        e.preventDefault();
        drawer.current?.close();
        search.current?.focus();
      }
    }
    if (navigator.platform.includes("Mac")) setShortcut("⌘ K");
    sync();
    window.addEventListener("hashchange", sync);
    window.addEventListener("keydown", key);
    return () => {
      window.removeEventListener("hashchange", sync);
      window.removeEventListener("keydown", key);
    };
  }, []);
  const searching = !!term.trim();
  const visible = rows.filter(
    (r) =>
      (searching
        ? [r.title, r.product, r.label, dateOnly(r.date),tx(r.product),tx(r.label),tx(dateOnly(r.date))]
            .join(" ")
            .toLowerCase()
            .includes(term.trim().toLowerCase())
        : true) &&
      (filter === "All" ||
        (filter === "Upcoming"
          ? r.upcoming
          : filter === "Cancelled"
            ? r.status === "cancelled"
            : !r.closed && !r.confirmed)),
  );
  const rail = (
    <Rail
      view={view.id}
      count={rows.length}
      close={() => {
        drawer.current?.close();
        setTerm("");
        setFilter("All");
      }}
    />
  );
  return (
    <div className="ac-shell" data-compact={compact}>
      <aside aria-label={tx("Account")} className="ac-side">
        {rail}
      </aside>
      <dialog
        className="ac-drawer"
        data-session-drawer=""
        ref={drawer}
        aria-label={tx("Account navigation")}
        onClick={(e) => {
          if (e.target === drawer.current) drawer.current.close();
        }}
      >
        <button aria-label={tx("Close navigation")} onClick={() => drawer.current?.close()}>
          ×
        </button>
        {rail}
      </dialog>
      <div className="ac-body">
        <header className="ac-top">
          <button
            className="ac-toggle"
            disabled={!ready}
            aria-label={tx("Toggle navigation")}
            onClick={() =>
              matchMedia("(max-width: 900px)").matches ? drawer.current?.showModal() : setCompact(!compact)
            }
          >
            <svg width="20" height="20" viewBox="0 0 24 24" stroke="currentColor" strokeWidth="1.7" fill="none">
              <rect x="2" y="4" width="20" height="16" rx="3" />
              <path d="M9 4v16" />
            </svg>
          </button>
          <div className="ac-crumb">
            <a onClick={() => setTerm("")} href="#overview">{tx("Account")}</a>
            <ChevronRight size={14} />
            <strong>{tx(view.label)}</strong>
          </div>
          <div className="ac-search">
            <Search size={18} />
            <Input
              aria-label={tx("Search bookings")}
              type="search"
              placeholder={tx(tx.locale==="en"?"Search bookings":"Search")}
              ref={search}
              value={term}
              onKeyDown={(e) => {
                if (e.key === "Escape") setTerm("");
              }}
              onChange={(e) => {
                setTerm(e.target.value);
                setFilter("All");
              }}
            />
            {!term && <kbd>{tx(shortcut)}</kbd>}
          </div>
          <LanguagePicker/>
{test && (
            <details className="ac-mode">
              <summary>{tx("Test mode")}</summary>
              <p>{tx("Duffel inventory and Stripe payments are simulated. No real charges.")}</p>
            </details>
          )}
          <Link className="ac-help" href="/support" aria-label={tx("Help with a booking")}>
            <CircleHelp size={21} />
          </Link>
          <DropdownMenu modal={false}>
            <DropdownMenuTrigger className="ac-avatar" disabled={!ready} aria-label={tx.msg("Account menu, {0}",name)}>
              {initials}
            </DropdownMenuTrigger>
            <DropdownMenuContent>
              <DropdownMenuItem asChild>
                <a href="#details" onClick={()=>setTerm("")}>
                  <UserRoundCog size={18} />{tx("Traveler details")}</a>
              </DropdownMenuItem>
              <DropdownMenuItem asChild>
                <Link href="/trips">
                  <Luggage size={18} />{tx("My trips")}</Link>
              </DropdownMenuItem>
              <DropdownMenuItem asChild>
                <Link href="/support">
                  <LifeBuoy size={18} />{tx("Support")}</Link>
              </DropdownMenuItem>
              <DropdownMenuItem variant="danger" onSelect={() => void endTravelerSession()}>
                <LogOut size={18} aria-hidden /> {tx("Sign out")}</DropdownMenuItem>
            </DropdownMenuContent>
          </DropdownMenu>
        </header>
        <div className="ac-work">
          <div className="ac-title">
            <h1>{tx(searching ? "Search results" : overview ? "Travel overview" : view.label)}</h1>
            <span>
              <CalendarDays size={17} />
              {tx(humanDate(today))}
            </span>
          </div>
          {warning && <p role="alert">{tx(warning)}</p>}
          <div className="ac-columns">
            <div className="ac-left">
              {overview && !searching && (
                <>
                  <div className="ac-banner">
                    <div>
                      <h2>{welcome ? tx("Your account is ready") : tx.msg("Welcome back, {0}",name)}</h2>
                      <p>
                        {next ? tx.msg("Your next trip starts on {0}.", dateOnly(next.date)) : tx("Where will you go next?")}
                      </p>
                      <Button asChild variant="accent">
                        <Link href="/">{tx("Plan a trip")} <ArrowRight size={17} />
                        </Link>
                      </Button>
                    </div>
                    <img src="/images/journey/bag.webp" alt="" />
                  </div>
                  <Card className="ac-card ac-metrics">
                    <a href="#upcoming">
                      <i>
                        <Plane size={21} />
                      </i>
                      <span>{tx("Upcoming trips")}<b>{upcoming.length}</b>
                      </span>
                    </a>
                    <a href="#bookings">
                      <i>
                        <Ticket size={21} />
                      </i>
                      <span>{tx("Bookings")}<b>{rows.length}</b>
                      </span>
                    </a>
                    <div>
                      <i>
                        <ReceiptText size={21} />
                      </i>
                      <span>{tx("Refunded")}<b className={refunds.length ? "ac-money" : ""}>
                          {tx(refunds.length ? refunds.join(" · ") : "0")}
                        </b>
                      </span>
                    </div>
                  </Card>
                  {next && (
                    <article className="next-trip ac-next">
                      <div>
                        <h2>{tx("Next trip:")} {tx(next.title)}</h2>
                        <span>
                          {tx(humanDate(next.date))} · {tx(next.label)}
                        </span>
                      </div>
                      <Button variant="outline" asChild>
                        <Link prefetch={false} href={next.href} aria-label={tx(next.linkName)}>{tx("View trip")} <ArrowRight />
                        </Link>
                      </Button>
                    </article>
                  )}
                </>
              )}
              <div hidden={!details || searching} className="ac-profile">
                <div className="ac-banner">
                  <div>
                    <span className="ac-avatar">{initials}</span>
                    <h2>{name}</h2>
                    <p>{tx("Traveler account")}</p>
                  </div>
                  <img src="/images/journey/passport.webp" alt="" />
                </div>
                <Card className="ac-card ac-form">
                  <h2>{tx("Checkout profile")}</h2>
                  <p>{tx("Save your name and email to fill them in automatically at checkout.")}</p>
                  {children}
                </Card>
              </div>
              {(!details || searching) && (
                <Card className="ac-card ac-list">
                  <div className="ac-between">
                    <h2>
                      {searching ? tx.msg(visible.length===1?"{0} matching booking":"{0} matching bookings",visible.length) : tx(overview?"Recent bookings":"Booking history")}
                    </h2>
                    {searching ? (
                      <button onClick={() => setTerm("")}>{tx("Clear search")}</button>
                    ) : overview ? (
                      <a href="#bookings">{tx("View all")} <ArrowRight size={15} />
                      </a>
                    ) : (
                      <Link href="/trips">{tx("My trips")} <ArrowUpRight size={15} />
                      </Link>
                    )}
                  </div>
                  {(!overview || searching) && (
                    <div className="ac-tabs" role="group" aria-label={tx("Filter bookings")}>
                      {["All", "Upcoming", "Unconfirmed", "Cancelled"].map((f) => (
                        <button key={f} aria-pressed={filter === f} onClick={() => setFilter(f)}>
                          {tx(f)}
                        </button>
                      ))}
                    </div>
                  )}
                  {visible.length > 0 && (
                    <div role="table" aria-label={tx(overview && !searching ? "Recent bookings" : "Booking history")}>
                      <div className="sr-only" role="row">
                        <span role="columnheader">{tx("Trip and date")}</span>
                        <span role="columnheader">{tx("Status")}</span>
                        <span role="columnheader">{tx("Total")}</span>
                      </div>
                      {visible.slice(0, overview && !searching ? 4 : undefined).map((r) => {
                        const Icon = productForKind(r.kind).icon;
                        return (
                          <div key={r.id} className="booking-row ac-row" role="row">
                            {r.photo ? (
                              <img src={r.photo} alt="" />
                            ) : (
                              <i>
                                <Icon size={20} />
                              </i>
                            )}
                            <div role="cell">
                              <Link href={r.href} prefetch={false}>
                                {tx(r.title)}
                              </Link>
                              <small>
                                {tx(r.product)} · {tx(dateOnly(r.date))}
                              </small>
                            </div>
                            <span
                              role="cell"
                              data-state={r.confirmed ? "active" : r.closed ? "closed" : "pending"}
                            >
                              {tx(r.label)}
                            </span>
                            <b role="cell">{tx(r.amount)}</b>
                            <ChevronRight size={16} aria-hidden />
                          </div>
                        );
                      })}
                    </div>
                  )}
                  {!visible.length && (
                    <div className="ac-blank">
                      <Luggage />
                      <h3>
                        {tx(rows.length
                          ? "No matching bookings"
                          : warning
                            ? "Booking history unavailable"
                            : "No bookings yet")}
                      </h3>
                      {rows.length ? (
                        <button
                          onClick={() => {
                            setTerm("");
                            setFilter("All");
                          }}
                        >{tx("Show all bookings")}</button>
                      ) : (
                        <Link href="/">{tx("Explore trips")} <ArrowRight size={16} />
                        </Link>
                      )}
                    </div>
                  )}
                </Card>
              )}
            </div>
            <div className="ac-right">
              {(!overview && !details) || searching ? (
                <StatusChart rows={rows} />
              ) : details ? (
                <Card className="ac-card ac-privacy">
                  <ShieldCheck size={28} />
                  <h2>{tx("Saved information")}</h2>
                  <p>
                    {tx(saved
                      ? "Your name and email are saved. To remove them, uncheck the box and save your changes."
                      : "Your checkout profile is empty. Only details you choose to save are kept here.")}
                  </p>
                  <Link href="/privacy">{tx("Privacy notice")} <ArrowUpRight size={16} />
                  </Link>
                </Card>
              ) : null}
              <TravelCalendar rows={rows} today={today} />
              {overview && !searching && <Explore />}
            </div>
          </div>
        </div>
      </div>
    </div>
  );
}
