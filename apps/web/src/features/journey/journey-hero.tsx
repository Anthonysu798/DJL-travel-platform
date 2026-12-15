import { SearchDock } from "./search-dock";
import type { SearchKind, SearchQuery } from "@/lib/search";
import { useCopy } from "#copy";
import { JourneyMotion } from "./motion";
import type { ReactNode } from "react";

export function JourneyHero({
  photo,
  title,
  description,
  children,
  compact = false,
  variant,
  query,
}: {
  photo: string;
  title: string;
  description: string;
  children: ReactNode;
  compact?: boolean;
  variant: SearchKind;
  query?: SearchQuery;
}) {
  const tx = useCopy();
  return (
    <JourneyMotion className={`journey ${compact ? "is-compact" : ""} journey-${variant}`}>
      <div className="journey-scene">
        <img data-photo src={photo} alt="" fetchPriority="high" />
        <div className="wrap">
          <h1 className="max-w-5xl" data-arrival>{tx(title)}</h1>
          <p data-arrival>{tx(description)}</p>
        </div>
      </div>
      {query ? (
        <SearchDock variant={variant} query={query} key={JSON.stringify(query)}>
          {children}
        </SearchDock>
      ) : (
        <div className="wrap journey-desk" data-arrival>
          {children}
        </div>
      )}
    </JourneyMotion>
  );
}
