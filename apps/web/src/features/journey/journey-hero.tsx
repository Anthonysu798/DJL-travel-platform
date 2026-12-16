import { SearchDock } from "./search-dock";
import type { SearchKind, SearchQuery } from "@/lib/search";
import { useCopy } from "#copy";
import { JourneyMotion } from "./motion";
import type { ReactNode } from "react";
import { responsiveImage } from "@/lib/images";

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
  // The photo is the page's largest paint: offer the smaller widths so phones skip the full file.
  const { srcSet, sizes } = responsiveImage(photo);
  return (
    <JourneyMotion className={`journey ${compact ? "is-compact" : ""} journey-${variant}`}>
      <div className="journey-scene">
        <img data-photo src={photo} srcSet={srcSet} sizes={sizes} alt="" fetchPriority="high" />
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
