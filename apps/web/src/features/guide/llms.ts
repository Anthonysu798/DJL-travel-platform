import { demoNotice, guideSections, guideSummary, guideTitle, offerLine } from "@/features/guide/content";
import { enabledProducts } from "@/lib/products";
import { languages } from "../../../../../packages/i18n/translate";
import { localizedUrl, locales, siteName } from "@/lib/seo";
import { siteOrigin } from "@/lib/site";
import { guides } from "./guides";

/**
 * /llms.txt (https://llmstxt.org): a plain summary of the public site for AI assistants. It repeats the booking
 * guide's own text, so it never says more than the pages, and links only to public pages.
 */
export function llmsText(origin = siteOrigin()) {
  const url = (path: string) => localizedUrl(path, "en", origin);
  const lines = [
    `# ${siteName}`,
    "",
    `> ${siteName} is a travel booking website. ${offerLine()} ${guideSummary}`,
    "",
    ...(demoNotice ? [`Note: ${demoNotice}`, ""] : []),
    "## Book",
    "",
    ...enabledProducts().map((product) => `- [${product.label}](${url(`/${product.route}`)}): ${product.copy.resultsLead}`),
    "",
    "## Guides",
    "",
    `- [${guideTitle}](${url("/how-to-book")}): step-by-step booking, what the total includes, cancellation and refunds.`,
    ...guides().map((guide) => `- [${guide.title}](${url(`/guides/${guide.slug}`)}): ${guide.summary}`),
    `- [Travel support](${url("/support")}): receipts, pending status, cancellation, refunds, flight check-in and car returns.`,
    "",
    "## Answers",
    "",
    ...guideSections().flatMap((section) => [
      `### ${section.question}`,
      "",
      ...section.answer,
      ...(section.steps ? ["", ...section.steps.map((step, index) => `${index + 1}. ${step}`)] : []),
      "",
    ]),
    "## Languages",
    "",
    ...locales.map((locale) => `- ${languages[locale]}: ${localizedUrl("/", locale, origin)}`),
    "",
    "## Private pages",
    "",
    "Sign-in, checkout, My Trips and account pages are private to each traveler and are not for crawling.",
    "",
  ];
  return lines.join("\n");
}

