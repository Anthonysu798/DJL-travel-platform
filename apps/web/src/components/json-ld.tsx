import { jsonLdText } from "@/lib/seo";

/** Structured data for search engines and assistants. Describe only what the page itself shows. */
export function JsonLd({ data }: { data: Record<string, unknown> | Record<string, unknown>[] }) {
  return <script type="application/ld+json" dangerouslySetInnerHTML={{ __html: jsonLdText(data) }} />;
}
