"use client";
import { useCopy } from "#copy";
import {LanguagePicker} from "@/i18n/language-picker";
import { useEffect, useRef, useState, type CSSProperties, type PointerEvent, type ReactNode } from "react";
import { LayoutGroup, motion, useReducedMotion } from "motion/react";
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
  LogOut,
  Luggage,
  MoneyBack,
  PlaneDeparture,
  ShieldCheck,
  SidebarToggle,
  SupportAgent,
  Ticket,
  TicketStub,
  UserRoundCog,
} from "@/components/icons";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Close } from "@/components/icons";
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
import { BookingSearch } from "./booking-search";
import { StatusBadge, bookingState } from "./status-badge";

const sections = [
  { id: "overview", label: "Overview", icon: LayoutDashboard },
  { id: "bookings", label: "Bookings", icon: Ticket },
  { id: "details", label: "Traveler details", icon: IdCard },
];
function RailLink({
  id,
  label,
  icon,
  href,
  current,
  hover,
  onHover,
  extra,
  link,
}: {
  id: string;
  label: string;
  icon: ReactNode;
  href: string;
  current?: boolean;
  hover: string | null;
  onHover: (id: string | null) => void;
  extra?: ReactNode;
  link?: boolean;
}) {
  const reduce = useReducedMotion();
  const body = (
    <>
      {hover === id && !current && (
        <motion.span
          layoutId={reduce ? undefined : "ac-hover"}
          className="ac-pill ac-pill-hover"
          transition={{ type: "spring", stiffness: 520, damping: 40, mass: 0.7 }}
        />
      )}
      {current && (
        <motion.span
          layoutId={reduce ? undefined : "ac-current"}
          className="ac-pill ac-pill-current"
          transition={{ type: "spring", stiffness: 380, damping: 32 }}
        />
      )}
      <span className="ac-glyph">{icon}</span>
      <span className="ac-label">{label}</span>
      {extra}
    </>
  );
  const props = {
    "aria-current": current ? ("page" as const) : undefined,
    "data-tip": label,
    onPointerEnter: () => onHover(id),
    onFocus: () => onHover(id),
  };
  return link ? (
    <Link href={href} {...props}>
      {body}
    </Link>
  ) : (
    <a href={href} {...props}>
      {body}
    </a>
  );
}

function Rail({ view, count, close, group }: { view: string; count: number; close: () => void; group: string }) {
  const tx=useCopy();
  const [hover, setHover] = useState<string | null>(null);
  const item = (props: Omit<Parameters<typeof RailLink>[0], "hover" | "onHover">) => (
    <RailLink key={props.id} {...props} hover={hover} onHover={setHover} />
  );
  return (
    <LayoutGroup id={group}>
      <div className="ac-rail" onPointerLeave={() => setHover(null)} onBlur={() => setHover(null)}>
        <Link className="wordmark" href="/" aria-label={tx("DJL Travel home")}>
          <BrandMark size={36} />
          <span className="ac-label">
            <b>DJL</b> Travel
          </span>
        </Link>
        <nav aria-label={tx("Account sections")} onClick={close}>
          <p>
            <span className="ac-label">{tx("My account")}</span>
          </p>
          {sections.map(({ id, label, icon: Icon }) =>
            item({
              id,
              href: "#" + id,
              label: tx(label),
              icon: <Icon size={19} />,
              current: view === id,
              extra: id === "bookings" && count > 0 && <span className="ac-count" aria-hidden>{count}</span>,
            }),
          )}
          {item({ id: "trips", href: "/trips", link: true, label: tx("My trips"), icon: <Luggage size={19} /> })}
          <p>
            <span className="ac-label">{tx("Plan a trip")}</span>
          </p>
          {item({ id: "explore", href: "/", link: true, label: tx("Explore"), icon: <Compass size={19} /> })}
          {enabledProducts().map(({ route, label, icon: Icon }) =>
            item({ id: route, href: "/" + route, link: true, label: tx(label), icon: <Icon size={19} /> }),
          )}
          {duffel && item({ id: "cars", href: "/cars", link: true, label: tx("Car rentals"), icon: <Car size={19} /> })}
        </nav>
        <div className="ac-bottom">
          {item({ id: "support", href: "/support", link: true, label: tx("Support"), icon: <SupportAgent size={19} /> })}
          <SignOutButton />
        </div>
      </div>
    </LayoutGroup>
  );
}

// Days from today to a trip date, both YYYY-MM-DD, for the next-trip countdown.
function daysUntil(today: string, date: string) {
  return Math.round((Date.parse(date + "T12:00:00Z") - Date.parse(today + "T12:00:00Z")) / 86_400_000);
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
  const reduce = useReducedMotion();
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
  function tilt(e: PointerEvent<HTMLDivElement>) {
    if (reduce || e.pointerType !== "mouse") return;
    const box = e.currentTarget.getBoundingClientRect();
    e.currentTarget.style.setProperty("--mx", ((e.clientX - box.left) / box.width - 0.5).toFixed(3));
    e.currentTarget.style.setProperty("--my", ((e.clientY - box.top) / box.height - 0.5).toFixed(3));
  }
  function untilt(e: PointerEvent<HTMLDivElement>) {
    e.currentTarget.style.setProperty("--mx", "0");
    e.currentTarget.style.setProperty("--my", "0");
  }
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
  const rail = (group: string) => (
    <Rail
      group={group}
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
        {rail("side")}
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
          <Close size={20} />
        </button>
        {rail("drawer")}
      </dialog>
      <div className="ac-body">
        <header className="ac-top">
          <button
            className="ac-toggle"
            disabled={!ready}
            aria-label={tx("Toggle navigation")}
            aria-expanded={!compact}
            onClick={() =>
              matchMedia("(max-width: 900px)").matches ? drawer.current?.showModal() : setCompact(!compact)
            }
          >
            <SidebarToggle size={20} />
          </button>
          <div className="ac-crumb">
            <a onClick={() => setTerm("")} href="#overview">{tx("Account")}</a>
            <ChevronRight size={14} />
            <strong>{tx(view.label)}</strong>
          </div>
          <BookingSearch
            rows={rows}
            term={term}
            shortcut={shortcut}
            inputRef={search}
            onTerm={(value) => {
              setTerm(value);
              setFilter("All");
            }}
          />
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
                  <SupportAgent size={18} />{tx("Support")}</Link>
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
                  <div className="ac-banner ac-enter" style={{ "--i": 0 } as CSSProperties} onPointerMove={tilt} onPointerLeave={untilt}>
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
                  <Card className="ac-card ac-metrics ac-enter" style={{ "--i": 1 } as CSSProperties}>
                    <a href="#upcoming">
                      <i>
                        <PlaneDeparture size={21} />
                      </i>
                      <span>{tx("Upcoming trips")}<b>{upcoming.length}</b>
                      </span>
                      <ArrowUpRight size={16} className="ac-metric-go" aria-hidden />
                    </a>
                    <a href="#bookings">
                      <i>
                        <TicketStub size={21} />
                      </i>
                      <span>{tx("Bookings")}<b>{rows.length}</b>
                      </span>
                      <ArrowUpRight size={16} className="ac-metric-go" aria-hidden />
                    </a>
                    <div>
                      <i>
                        <MoneyBack size={21} />
                      </i>
                      <span>{tx("Refunded")}<b className={refunds.length ? "ac-money" : ""}>
                          {tx(refunds.length ? refunds.join(" · ") : "0")}
                        </b>
                      </span>
                    </div>
                  </Card>
                  {next && (
                    <article className="next-trip ac-next ac-enter" style={{ "--i": 2 } as CSSProperties}>
                      <div>
                        <h2>{tx("Next trip:")} {tx(next.title)}</h2>
                        <span>
                          {tx(humanDate(next.date))} · {tx(next.label)}
                        </span>
                      </div>
                      {daysUntil(today, next.date) >= 0 && (
                        <div className="ac-countdown" aria-hidden>
                          <b>{daysUntil(today, next.date)}</b>
                          {tx(daysUntil(today, next.date) === 1 ? "day to go" : "days to go")}
                        </div>
                      )}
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
                <Card className="ac-card ac-list ac-enter" style={{ "--i": 3 } as CSSProperties}>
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
                          {filter === f && (
                            <motion.span
                              layoutId={reduce ? undefined : "ac-tab"}
                              className="ac-tab-pill"
                              transition={{ type: "spring", stiffness: 480, damping: 36 }}
                            />
                          )}
                          <span>{tx(f)}</span>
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
                      {visible.slice(0, overview && !searching ? 4 : undefined).map((r, index) => {
                        const Icon = productForKind(r.kind).icon;
                        return (
                          <div key={r.id} className="booking-row ac-row" role="row" style={{ "--r": index } as CSSProperties}>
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
                            <StatusBadge role="cell" state={bookingState(r)} label={tx(r.label)} />
                            <b role="cell">{tx(r.amount)}</b>
                            <span className="ac-row-go" aria-hidden>
                              <ArrowRight size={16} />
                            </span>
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
