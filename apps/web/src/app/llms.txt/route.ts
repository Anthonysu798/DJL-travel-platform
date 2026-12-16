import { llmsText } from "@/features/guide/llms";

// Read DJL_PUBLIC_WEB_ORIGIN per request, like robots.txt and the sitemap.
export const dynamic = "force-dynamic";

export function GET() {
  return new Response(llmsText(), {
    headers: { "Content-Type": "text/plain; charset=utf-8", "Cache-Control": "public, max-age=3600" },
  });
}
