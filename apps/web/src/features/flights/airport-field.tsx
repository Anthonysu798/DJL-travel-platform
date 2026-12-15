"use client";

import { useCopy } from "#copy";
import { useMemo, useState, useRef, useEffect, type ComponentProps } from "react";
import { Input } from "@/components/ui/input";
import { ChevronRight, Globe } from "@/components/icons";
import { directory, type Choice } from "./airport-directory";

const indexes = new Map<string, ReturnType<typeof directory>>();
const batch = 40;

function CountryFlag({ country }: { country: string }) {
  const [failed, setFailed] = useState(false);
  if (failed) return <Globe size={18} aria-hidden />;
  return (
    <img
      className="airport-flag"
      src={`/images/flags/${country.toLowerCase()}.svg`}
      alt=""
      width={24}
      height={18}
      loading="lazy"
      onError={() => setFailed(true)}
    />
  );
}

export function AirportField(input: ComponentProps<"input">) {
  const tx = useCopy();
  const [open, show] = useState(false);
  const [active, highlight] = useState(-1);
  const [needle, filter] = useState("");
  const [country, browse] = useState<string>();
  const [limit, setLimit] = useState(batch);
  const [catalog, setCatalog] = useState<ReturnType<typeof directory>>();
  const [failed, fail] = useState(false);
  const root = useRef<HTMLInputElement>(null);
  const results = useRef<HTMLUListElement>(null);
  const list = input.id + "-airports";
  const [selected, select] = useState("");
  const matches = useMemo(
    () => catalog?.search(needle, selected, country) ?? [],
    [catalog, needle, selected, country],
  );

  useEffect(() => {
    if (!open || catalog) return;
    let ignore = false;
    fail(false);
    import("./duffel-airports.json")
      .then(({ default: rows }) => {
        if (ignore) return;
        const index = indexes.get(tx.locale) ?? directory(rows, tx);
        indexes.set(tx.locale, index);
        setCatalog(index);
      })
      .catch(() => {
        if (!ignore) fail(true);
      });
    return () => {
      ignore = true;
    };
  }, [open, catalog, tx]);

  function reset(query = "", region?: string) {
    filter(query);
    browse(region);
    highlight(-1);
    setLimit(batch);
    if (results.current) results.current.scrollTop = 0;
  }

  function choose(item: Choice) {
    const el = root.current;
    if (!el) return;
    if (!("code" in item)) {
      reset("", item.country);
      el.select();
      return;
    }
    el.value = item.code;
    el.dispatchEvent(new Event("input", { bubbles: true }));
    reset();
    show(false);
  }
  useEffect(() => {
    if (open && active >= 0) document.getElementById(list + active)?.scrollIntoView?.({ block: "nearest" });
  }, [active, list, open]);
  return (
    <>
      <Input
        {...input}
        ref={root}
        role="combobox"
        aria-expanded={open}
        aria-controls={open ? list : undefined}
        aria-activedescendant={open && active >= 0 ? list + active : undefined}
        aria-autocomplete="list"
        onFocus={(e) => {
          select(e.currentTarget.value);
          reset();
          show(true);
          e.currentTarget.select();
        }}
        onClick={(e) => {
          if (!open) {
            select(e.currentTarget.value);
            reset();
            e.currentTarget.select();
            show(true);
          }
        }}
        onBlur={() => show(false)}
        onChange={(e) => {
          reset(e.currentTarget.value);
          show(true);
        }}
        onKeyDown={(e) => {
          if (e.nativeEvent.isComposing) return;
          if (e.key === "Escape" && open) {
            e.preventDefault();
            e.stopPropagation();
            if (country) reset();
            else show(false);
            return;
          }
          if (e.key === "ArrowDown" || e.key === "ArrowUp") {
            e.preventDefault();
            show(true);
            if (!matches.length) return;
            const next =
              e.key === "ArrowDown"
                ? (active + 1) % matches.length
                : active <= 0
                  ? matches.length - 1
                  : active - 1;
            if (next >= limit) setLimit(next + batch);
            highlight(next);
          } else if (e.key === "Enter" && open && (active >= 0 || matches.length === 1) && matches.length) {
            e.preventDefault();
            choose(matches[Math.max(active, 0)]);
          }
        }}
      />
      {open && (
        <div className="airport-options" onMouseDown={(e) => e.preventDefault()}>
          <div className="airport-heading">
            {country ? (
              <button type="button" tabIndex={-1} onClick={() => reset()}>
                <ChevronRight size={16} aria-hidden />
                <CountryFlag key={country} country={country} />
                {catalog?.regions.get(country)?.label}
              </button>
            ) : (
              tx("City, country or airport code")
            )}
            {catalog && !needle && !country && <Globe size={16} aria-hidden />}
          </div>
          <ul
            id={list}
            ref={results}
            role="listbox"
            aria-label={tx("Airports")}
            onScroll={(e) => {
              const el = e.currentTarget;
              if (el.scrollHeight - el.scrollTop - el.clientHeight < 90 && limit < matches.length)
                setLimit(limit + batch);
            }}
          >
            {matches.slice(0, limit).map((item, i) => (
              <li
                key={"code" in item ? item.code : item.country}
                role="option"
                id={list + i}
                aria-selected={active === i}
                onClick={() => choose(item)}
              >
                <CountryFlag country={item.country} />
                {"code" in item ? (
                  <>
                    <span>
                      {tx(item.city || item.name)}
                      {item.city !== catalog?.regions.get(item.country)?.label && (
                        <> · {catalog?.regions.get(item.country)?.label}</>
                      )}
                      {item.city && <small>{item.name}</small>}
                    </span>
                    <b>{item.code}</b>
                  </>
                ) : (
                  <>
                    <span>{item.label}</span>
                    <small>
                      {tx("Airports")} · {item.total}
                    </small>
                    <ChevronRight size={15} aria-hidden />
                  </>
                )}
              </li>
            ))}
          </ul>
          {!matches.length && (
            <p role="status">
              {failed
                ? tx("Enter the three-letter airport code.")
                : !catalog
                  ? tx("Loading")
                  : tx("No matching airports. Try a city or airport code.")}
            </p>
          )}
        </div>
      )}
    </>
  );
}
