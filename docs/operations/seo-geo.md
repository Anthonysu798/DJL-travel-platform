# Search and AI visibility (SEO, AEO, GEO)

What the traveler website (`apps/web`) does so search engines index it and AI assistants (Google AI Overviews, ChatGPT, Claude, Perplexity, Copilot) can find, quote and link it. It ends with the launch steps only the owner can take, a content plan and how to measure progress.

No change to a website can guarantee a ranking, a click or an AI recommendation. Search engines and assistants decide that themselves. This work removes technical obstacles and gives them accurate, quotable answers. Results build over weeks to months, mostly from useful content and other sites mentioning DJL Travel.

## Production domain

The domain is not set yet. Every absolute URL (canonical links, hreflang, sitemap, robots, Open Graph, JSON-LD, `llms.txt`) comes from `DJL_PUBLIC_WEB_ORIGIN` (see `apps/web/.env.example`). If it is unset or invalid, the site falls back to `http://localhost:3000`. That is safe for local runs but must never ship. Set it to the final `https://` origin, with no path, before launch. robots.txt, the sitemap and `llms.txt` read it per request, so changing it needs a restart, not a rebuild.

## What changed

### Crawling and indexing

| Page | Indexed | Canonical | In sitemap |
| --- | --- | --- | --- |
| `/` home | yes | self | yes, 5 languages |
| `/hotels`, `/flights`, `/cars` (no search) | yes | self | yes, 5 languages (enabled products only) |
| `/how-to-book` (new) | yes | self | yes, 5 languages |
| `/guides` and 10 `/guides/<slug>` pages (new) | yes | self | yes, 5 languages (guides about a product only while it is offered) |
| `/support` | yes | self | yes, 5 languages |
| A search, e.g. `/hotels?destination=Toronto&startDate=…` | no (`noindex, follow`) | none | no |
| An offer, e.g. `/hotels/<id>` | no (`noindex, follow`) | none | no |
| `/terms`, `/privacy` | no until counsel approves (`legalReviewPending` in `src/lib/site.ts`) | none | no |
| `/account`, `/checkout`, `/trips`, `/saved` | no (`noindex, nofollow`) and blocked in robots.txt | none | no |

- Search and offer pages are priced for one visitor's dates. Indexing them would create endless near-duplicate URLs, so crawlers follow their links but do not index them.
- `robots.txt` (`src/app/robots.ts`) allows all public pages, blocks `/account`, `/checkout`, `/trips` and `/backend/`, and points to the sitemap.
- The layout sets `max-snippet:-1` and `max-image-preview:large` for Google. Snippet limits also limit what AI Overviews can quote, so none are set.

### Languages (hreflang)

The site chooses a language from a cookie or the browser's `Accept-Language` header. Crawlers send neither, so before this change every language lived at the same URL and search engines only saw English. Each language now has its own URL in a language folder: English is the bare path (`/hotels`) and the other four are `/fr/hotels`, `/es/hotels`, `/zh-hans/hotels` and `/zh-hant/hotels`. The home pages are `/fr`, `/es`, `/zh-hans` and `/zh-hant`.

- `src/lib/locale-path.ts` maps languages to folders. `src/proxy.ts` serves a folder URL by rewriting it to the bare route, passes the language to the server render (the `<html lang>`, title, description and page copy) and saves it in the language cookie, so links followed from that page stay in the same language. The app's routes stay unprefixed.
- The earlier query form (`/hotels?lang=fr`) and folders in another case (`/FR/hotels`) redirect permanently (308) to the folder URL.
- Every indexable page has a self-referencing canonical and `hreflang` links for all five languages plus `x-default` (English). The sitemap lists every language URL with the same alternates.
- Choosing a language in the globe menu opens the same page in the new language's folder. The nav still marks the current section on folder URLs.
- In the flights-only build, `/fr/hotels` and the other folders redirect the same way the bare paths do (`next.config.ts`).
- Titles and descriptions are now translated on the server. Before, only the browser translated the tab title, so search results in every language showed English.

### Titles, descriptions and social cards

- Home: "DJL Travel: Book hotels, flights and rental cars". The wording follows the build: flights only, or hotels and flights.
- Collections: "Hotels: compare stay totals with taxes included", "Flights: compare fares with taxes included", "Airport car rentals with taxes included". Each one has a description that says what the total includes.
- A title that already contains "DJL Travel" is not given a second " | DJL Travel".
- Open Graph and Twitter cards on every public page, each naming the share image. A page that sets its own Open Graph data replaces the inherited image; the live check found this, and it is fixed. The share image is `src/app/opengraph-image.jpg`, 1200×630, cropped from the project's own generated hero photo (see `docs/design/licenses/photo-credits.md`). It has alt text.

### Structured data (JSON-LD)

Only what the page shows, built in `src/lib/seo.ts`:

- Home: `Organization` (name, URL, logo `public/logo.png`) and `WebSite` with a `SearchAction` to hotel search. The action is left out when hotels are off.
- `/how-to-book`: `BreadcrumbList` (it matches the visible trail) and `FAQPage` (the page's own questions and answers).
- `/guides`: `BreadcrumbList` and an `ItemList` of the guides.
- Each guide: `BreadcrumbList` and `Article` (translated headline and summary, the organization as author, the check date shown on the page).
- `/support`: `FAQPage` from the six help topics in `packages/i18n/booking-help.json`, in the visitor's language.
- No prices, ratings, reviews, offers, awards or social profiles. The site has no real reviews, and prices change with dates.
- `TravelAgency` is not used. It is a local-business type that needs a real address and phone number. Add it only once the owner confirms those (see the questions below).

Google stopped showing FAQ rich results in 2026 and the search box in 2024. This markup will not change how a Google result looks. It helps search engines and assistants understand the pages and match answers to questions.

### Answer content (AEO/GEO)

- New public page `/how-to-book`, written as questions with direct answers: how booking works, how to book a hotel, a flight or a car (only the products the build offers), what the total includes, cancellation and refunds, whether you need an account, languages and where to get help. Every sentence describes what the product does today. The text is in `src/features/guide/content.ts`.
- Ten public guides under `/guides` (`src/features/guide/guides.ts`), one traveler question per page. Each opens with a 35–60 word answer, then follow-up questions as H2s, a "last checked" date, a search button and related guides:

  | Guide | Shown when |
  | --- | --- |
  | `/guides/book-a-hotel`: How to book a hotel on DJL Travel | hotels are offered |
  | `/guides/book-a-flight`: How to book a flight on DJL Travel | always (flights are always on) |
  | `/guides/rent-a-car`: How to rent a car on DJL Travel | cars are offered |
  | `/guides/total-price`: What the total price includes | always; product sections follow the build |
  | `/guides/cancellation-and-refunds`: Cancellation and refunds | always |
  | `/guides/refundable-or-nonrefundable`: Refundable or nonrefundable rate: how to choose | always |
  | `/guides/hotel-property-fees`: Taxes and fees paid at the hotel | hotels are offered |
  | `/guides/car-rental-deposit`: Car rental deposits and counter charges | cars are offered |
  | `/guides/young-driver-and-one-way-fees`: Driver age and one-way rental fees | cars are offered |
  | `/guides/booking-status`: What a pending booking, ticket or refund means | always |

  Facts come only from the product: `PRODUCT.md`, `docs/integrations/car-rentals-spec.md`, the product registry and the booking help. No amount from the synthetic fixtures is quoted; each option shows its own fee and deposit.
- Internal links: the home page has a short "How booking works" answer that links to the guide. Each bare collection page (`/hotels`, `/flights`, `/cars`) ends with "Good to know before you book", three guide answers that link to the full guides. The offer page's "How this price works" links to the total-price guide. `/how-to-book` links each answer to its full guide. The footer links to "How booking works" and "Travel guides", and the support page links to both.
- `/llms.txt` (`src/features/guide/llms.ts`) gives AI assistants a plain-text summary of the site, built from the guide's own text and linking only to public pages. On demo builds it repeats the "synthetic inventory" notice.
- The robots.txt `aiCrawlers` group (`src/lib/site.ts`) explicitly welcomes the major AI crawlers on public pages. It covers the agents that fetch pages to answer or cite (OAI-SearchBot, ChatGPT-User, Claude-SearchBot, Claude-User, PerplexityBot, Perplexity-User, DuckAssistBot, MistralAI-User) and the training crawlers (GPTBot, ClaudeBot, Google-Extended, Applebot-Extended, Amazonbot, meta-externalagent, CCBot). Private pages stay blocked for all of them.
- All new copy goes through `tx()`, with 151 new keys (54 for the overview, 97 for the guides) in all four catalogs (fr, es, zh-Hans, zh-Hant). A test fails if any guide string has no translation. The translations are the developer's own and need the same human review as the rest of the catalogs (`packages/i18n/README.md`).

### Performance (Core Web Vitals)

Fixed:

- The home hero photo (`images/journey/sail.webp`, 316 KB at 1536 px) had no smaller versions, so phones downloaded the full file. Responsive 640, 768 and 1024 px WebP versions (40, 46 and 94 KB) are now in the image manifest, and the same three sizes were added for `journey/air.webp` (flights header, 124 KB original) and `journey/drive.webp` (cars header in the supplier build, 607 KB original). A phone with a 1.75 pixel ratio now picks the 768 px file.
- The hotels, flights and cars pages showed their header photo (`JourneyHero`) without `srcset`, so phones downloaded the 2400 px original (208 KB for `hero-cove.webp`). It now uses the same responsive sources.
- CSS is inlined into each page's HTML (`experimental.inlineCss` in `next.config.ts`). That removes three render-blocking stylesheet requests (43 KB) before the first paint. The CSP already allows inline styles. The trade-off: CSS is no longer cached across page views, which matters less than the first visit from search.
- The home page's scroll reveals faded cards in from 75% opacity. Lighthouse measured the text at that opacity and failed it for contrast (the "4.8" rating badge and the "Refundable" badges). The reveals now only slide, so text is always at full contrast. The badge colours themselves pass.

Measured on the production build with Lighthouse mobile: home LCP went from 6.8 s (start) to 2.8 s (hero variants) to 2.4 s (inlined CSS and the 768 px file), and performance from 69 to 97.

Already in place: the hero photo is server-rendered with `fetchpriority="high"`, never lazy-loaded. Fonts are self-hosted with `font-display: swap`, and public pages render on the server. On the home page, with motion allowed, the headline words still start below their mask until hydration (`globals.css`, "Before hydration"). The photo is the LCP element, so this does not affect LCP, and the animation is a design decision, so it is unchanged.

### Tests

- `src/app/seo-routes.test.ts`: per-request origin, AI crawler groups, the sitemap with hreflang, and `llms.txt` (plain text, public links only).
- `src/lib/seo.test.ts`: language URLs, canonical and hreflang, noindex for searches, JSON-LD escaping, and no ratings or prices in the markup.
- `src/proxy.test.ts`: folder rewrites, redirects from `?lang=` and other spellings, the locale header and the cookie.
- `src/lib/locale-path.test.ts`: language folders in both directions.
- `src/features/guide/*.test.ts`: answer-first structure, a banned-claims check (cheapest, best, guarantee, awards and similar), full translation, and that `llms.txt` matches the page.
- `src/features/guide/guides.test.ts` and `guides-profile.test.ts`: guide structure, title and description lengths, related links, no claims or amounts, translations, and that a flights-only build hides hotel and car guides.
- `src/lib/site.test.ts` was updated for the new routes and the language URLs.
- `infra/local/seo-check.py <origin>` checks a running site the way a crawler sees it (server HTML, no JavaScript). It covers robots.txt, sitemap.xml and llms.txt. For every sitemap URL it checks: one title, a description, a self canonical, the full hreflang set, one h1 and Open Graph tags. JSON-LD must parse, have the required properties for its type, carry no prices, ratings or reviews, and use only visible text. Private routes must be noindex. Run it after any change to public pages.

### Verification (2026-12-15, production build, synthetic catalog, third round)

| Check | How | Result |
| --- | --- | --- |
| Typecheck | `npx tsc --noEmit -p .` in `apps/web` | pass |
| Unit tests | `npx vitest run` in `apps/web` | pass: 820 of 820 |
| Production build | `npx next build --webpack` | pass |
| Design tokens | `python3 packages/design-tokens/verify.py` | pass |
| Crawler view of every public page | `infra/local/seo-check.py` on `next start` | pass: 85 sitemap URLs (17 pages × 5 language folders) and 5 private routes, 0 failures. Every canonical matched its own folder URL, so the language reaches the server render. |
| Language URLs | curl on `next start` | `/flights?lang=zh-Hant` → 308 `/zh-hant/flights`; `/ES/support` → 308 `/es/support`; `/fr/guides/total-price` renders `<html lang="fr">` with its own canonical |
| 404 pages | curl on `/saved`, `/nope`, `/guides/nope` | one `noindex` robots tag each (was two) |
| Lighthouse SEO | Lighthouse 13.8, 9 pages (including `/fr/hotels`), mobile and desktop | 100 on every run |
| Lighthouse accessibility | same | 100 on every run (home was 96) |
| Lighthouse performance | same | mobile 93–100, desktop 99–100. Mobile LCP: home 2.4 s, hotels 2.2 s, `/fr/hotels` 2.3 s, cars 2.8 s, flights 3.2 s, guides 1.1–1.3 s |
| Rendering | built-in browser at 390 px and desktop | pass: home, `/fr/hotels`, `/zh-hans/how-to-book`, `/es/guides/total-price`, `/flights`, `/fr/support`; no horizontal overflow; phones get the 768/1024 px photos |
| Merge rehearsal with the main checkout's uncommitted work | scratch commits and a throwaway worktree | conflicts only in `support/page.tsx` and the four catalogs, with a prepared resolution; after it, `tsc` passes and the only test failure comes from the other work (`kind-guard` on `search-form.tsx`) |

Lighthouse lab scores use a simulated slow phone; Google ranks on field data (Chrome UX Report) once the site has real traffic. The flights and cars LCP above 2.5 s comes from JavaScript work on those pages (about 108 KB of unused JavaScript, mostly the search forms), not from the photos.

## Questions for the owner (not published until confirmed)

1. **Domain.** What is the production `https://` origin? Set `DJL_PUBLIC_WEB_ORIGIN` to it.
2. **Company details.** What are the legal name, business address, support email or phone, and support hours? With these, the `Organization` markup can carry `contactPoint` and `address`, and a contact page can exist. Nothing is published today.
3. **Travel seller registration.** Is DJL registered as a travel agent or seller where it sells, for example TICO in Ontario, Consumer Protection BC or Quebec's OPC? If so, publishing the registration number is a strong trust signal and makes `TravelAgency` markup accurate.
4. **Who charges the card.** Is DJL or the supplier the merchant of record, and how long do refunds take in practice? The guide now says only that refunds go back to the original payment method.
5. **Social and listing profiles.** Which official profiles exist (LinkedIn, Instagram, X, Facebook, YouTube)? They would go in `sameAs`. None are listed now.
6. **Mobile apps.** The home page says trips are available "on the web, iOS and Android". Are the apps live in the App Store and Google Play? If so, add their store links.
7. **Products at launch.** Which products will production offer: flights only, hotels and flights, or all three? The guide, titles, sitemap and `llms.txt` follow the build profile automatically.
8. **AI training crawlers.** Should GPTBot, ClaudeBot, Google-Extended, Applebot-Extended, Amazonbot, meta-externalagent and CCBot be allowed? They are allowed now. Blocking them does not remove DJL from AI answers or Google AI Overviews, which use the search crawlers. To block one, add a `Disallow: /` group for it in `src/app/robots.ts`.
9. **Marketing claims.** "Best", "cheapest", "beats competitors", traveler counts, awards and ratings are not used anywhere. Publish any of them only with data that backs it up and a date.
10. **Legal pages.** Terms and privacy stay `noindex` until counsel approves them. After approval, set `legalReviewPending = false`.

## Launch checklist (owner only)

1. Set `DJL_PUBLIC_WEB_ORIGIN` to the production origin, deploy, and open `/robots.txt`, `/sitemap.xml` and `/llms.txt` to confirm they show the real domain.
2. **Google Search Console.** Add a Domain property and verify it with the DNS TXT record at the domain registrar. Submit `https://<domain>/sitemap.xml` under Sitemaps. Use URL Inspection on `/`, `/how-to-book` and `/hotels` and request indexing.
3. **Bing Webmaster Tools.** Import the property from Search Console, or verify it by DNS, and submit the sitemap. Bing's index feeds Copilot and other AI search products. Turn on IndexNow if Bing offers it.
4. **Google Business Profile.** Create one only if DJL has a real address where customers are served or a service area with a phone line. An online-only business without either is not eligible, so skip this step in that case.
5. **Listings and reviews.** Claim or create DJL Travel profiles on the sites travelers and AI assistants read: Trustpilot, the Better Business Bureau (Canada), Google Business Profile (if eligible), LinkedIn, Crunchbase, the App Store and Google Play (if the apps are live), and local tourism or chamber of commerce directories. Use the same name, URL and description everywhere. Ask real customers for reviews after their trips, never paid or incentivized ones.
6. **Wikidata.** Once independent press coverage exists, add a DJL Travel item with the official website. Wikipedia needs independent coverage and should not be edited by the company.
7. **Analytics.** In GA4, check the "AI Assistant" default channel. Add custom channel rules for referrers such as `perplexity.ai`, `copilot.microsoft.com`, `chatgpt.com` and `claude.ai` if they are not grouped.
8. **Social preview.** Share the home page link in a private message and confirm the image, title and description appear.

## Content plan

Ranked by likely search demand. This is an estimate from general travel search patterns, not measured data. Check each topic in Google Keyword Planner or Search Console before writing. Write each guide from real experience or real supplier data, with dated facts and sources. Never publish synthetic prices. Destination pages should wait until live supplier inventory exists for that city.

| # | Page | Intent | Notes |
| --- | --- | --- | --- |
| 1 | Hotels in Toronto: where to stay by neighbourhood | commercial | Link to `/hotels` searches for Toronto |
| 2 | Car rental at Toronto Pearson (YYZ): what to know | transactional | Counter location, deposit, young driver fees |
| 3 | Hotels in Vancouver: where to stay | commercial | |
| 4 | Toronto to Vancouver flights: routes, flight times and baggage | commercial | Real schedules only |
| 5 | Where to stay in Banff | commercial | Seasonality, park pass |
| 6 | Hotels in New York for Canadian travellers | commercial | Currency, taxes, resort fees |
| 7 | Toronto to London flights: what to know | commercial | |
| 8 | Car rental at Vancouver airport (YVR) | transactional | |
| 9 | What hotel taxes and property fees are, and how to see the full price | informational | Strong AEO topic |
| 10 | Refundable or non-refundable hotel rate: how to choose | informational | Strong AEO topic |
| 11 | Renting a car under 25 in Canada: young driver fees | informational | |
| 12 | Why rental car deposits are held at the counter | informational | |
| 13 | Where to stay in Whistler | commercial | |
| 14 | Hotels in London | commercial | |
| 15 | Where to stay in Tofino | commercial | |
| 16 | Quebec City hotels: Old Town or beyond | commercial | French version first |
| 17 | Hotels in Paris for first-time visitors | commercial | |
| 18 | "Pending ticket issuance": what it means for your flight | informational | Brand-adjacent support query |

Each page needs a real title and H1, a 40–60 word answer at the top, a dated "last checked" line, links to the matching search and to `/how-to-book`, and translations. It goes in `publicRoutes()` (and so the sitemap) only when the page is real.

## Measuring progress

- **Search Console → Performance.** Watch impressions, clicks, CTR and position over 28-day and 3-month windows. Use the query filter "contains `djl`" for brand searches and "doesn't contain `djl`" for category searches. Compare by page and by country. If the property shows a generative AI (AI Overviews or AI Mode) report, check those impressions separately: AI answers lower CTR even when visibility rises.
- **Search Console → Indexing → Pages.** Indexable pages should be "Indexed". Searches and offers should show as "Excluded by noindex tag", which is expected. Treat "Crawled – currently not indexed" as a content-quality signal, not a technical bug.
- **Search Console → Sitemaps.** The status should be "Success", with discovered URLs equal to 5 × the number of public pages.
- **Rich results.** Check `/how-to-book` and `/support` in the Rich Results Test or the Schema Markup Validator for valid `FAQPage` and `BreadcrumbList`. Rich results will not show for FAQ, and that is expected.
- **AI answers.** Once a month, ask ChatGPT, Claude, Perplexity, Copilot and Google (AI Mode) the same fixed questions, such as "What is DJL Travel?", "How do I book a hotel on DJL Travel?" and "Where can I book a hotel in Toronto with taxes included?". Record whether DJL is mentioned or linked. GA4's AI Assistant channel shows the visits that follow.
- **Core Web Vitals.** Check the Search Console Core Web Vitals report (field data at the 75th percentile). Lab scores alone do not count.

## Follow-ups

- Build real destination and how-to pages from the content plan once live inventory and first-hand content exist.
- Add a contact or about page with the confirmed company details and registration, then extend the `Organization` markup.
- Have the design owner decide whether the home headline should stay hidden until hydration (see Performance).
- Split the hotels, flights and cars search forms into smaller client bundles (about 108 KB of unused JavaScript on first load) to bring their mobile LCP under 2.5 s.
- Retranslate the older catalog entries. Many strings that predate this work are machine translations with wrong meanings, for example "property" translated as "attribute" (属性) or "assets" (biens) in Chinese and French, "Check-in {0}" as "log in" (登录) in Chinese, and "Lead guest" as "guest of honour" (主宾). They show on public pages in every language.
- Destination guides (the content plan below) need real inventory and first-hand content first. They were deliberately not built on the synthetic catalog.
