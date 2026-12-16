import { requestCopy } from "@/i18n/server";
import { Skeleton } from "@/components/ui/skeleton";
import "./route-loading.css";

type Shape = "detail" | "list" | "dashboard";

/**
 * The placeholder a task route shows while its server render is still working (Next's loading.tsx), so a click
 * on "Continue to checkout", a trip or the account always gets an answer at once. It holds the page's rough shape
 * to avoid a jump when the content arrives, and announces one polite status line.
 */
export async function RouteLoading({ shape, label = "Loading" }: { shape: Shape; label?: string }) {
  const { tx } = await requestCopy();
  return <div className="wrap page route-loading" data-shape={shape} aria-busy="true">
    <p role="status" className="sr-only">{tx(label)}</p>
    <div aria-hidden="true">
      <Skeleton className="h-4 w-40 rounded-full" />
      <Skeleton className="mt-4 h-10 w-72 max-w-full rounded-xl" />
      {shape === "detail" ? <div className="details-grid mt-8">
        <div className="stack">
          <Skeleton className="h-40 w-full rounded-[20px]" />
          <Skeleton className="h-56 w-full rounded-[20px]" />
        </div>
        <Skeleton className="h-72 w-full rounded-[20px]" />
      </div> : shape === "dashboard" ? <div className="route-loading-grid mt-8">
        <Skeleton className="h-36 w-full rounded-[20px]" />
        <Skeleton className="h-36 w-full rounded-[20px]" />
        <Skeleton className="h-56 w-full rounded-[20px]" />
      </div> : <div className="stack mt-8">
        {[0, 1, 2].map((row) => <Skeleton key={row} className="h-40 w-full rounded-[20px]" />)}
      </div>}
    </div>
  </div>;
}
