"use client";

import { useCopy } from "#copy";
import { useEffect, useRef, useState } from "react";
import { Building2 } from "@/components/icons";
import { Empty, EmptyDescription, EmptyHeader, EmptyMedia } from "@/components/ui/empty";
import { responsiveImage } from "@/lib/images";

// Supplier photos are server-supplied paths. Only local /images/ paths render; anything else shows the fallback.
export function PropertyImage({ path, alt, className, sizes, eager = false }: { path?: string; alt: string; className?: string; sizes?: string; eager?: boolean }) {
  const tx=useCopy();
  const image = useRef<HTMLImageElement>(null);
  const [failedPath, setFailedPath] = useState<string>();
  const localPath = path?.startsWith("/images/") ? path : undefined;

  useEffect(() => {
    // An SSR image can finish with an error before React attaches onError.
    const element = image.current;
    if (element?.complete && element.naturalWidth === 0) setFailedPath(localPath);
  }, [localPath]);

  return <div className={className ? `result-image ${className}` : "result-image"}>
    {localPath && failedPath !== localPath
      // eslint-disable-next-line @next/next/no-img-element
      ? <img ref={image} {...responsiveImage(localPath, sizes)} alt={tx(alt)} onError={() => setFailedPath(localPath)} loading={eager ? "eager" : "lazy"} />
      : <Empty className="property-empty">
          <EmptyHeader>
            <EmptyMedia><Building2 size={28} strokeWidth={1.5} aria-hidden="true" /></EmptyMedia>
            <EmptyDescription>{tx("Photo unavailable")}</EmptyDescription>
          </EmptyHeader>
        </Empty>}
  </div>;
}
