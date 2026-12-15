# Travel desk redesign

Eight web screens were selected after visual inspection using Mobbin MCP. The references include booking homepages and supporting discovery and results screens. The navigation, composition, imagery and type treatment in DJL are original to this project.

| Mobbin reference | Screen inspected | Observation and design decision |
| --- | --- | --- |
| [Expedia](https://mobbin.com/screens/a707e38b-baf5-46e8-90bf-c62dc431dd93?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Stays homepage | The product tabs sit directly above a single row of destination, dates and traveler controls. DJL opens on its booking desk and keeps the mode switch attached to the form. |
| [Booking.com](https://mobbin.com/screens/e198244e-83c1-4834-84f4-f7a30cae031f?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Accommodation homepage | A wide photograph leads into a contiguous search row. On DJL the order is reversed so travelers can search immediately and explore the destination feature next. |
| [Airbnb](https://mobbin.com/screens/efd5aef0-731d-49b9-afe6-c568c117c4ba?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Home with a sign-in overlay | Behind the dialog, the home groups inventory by place and keeps the compact search visible. DJL gives its Belize shortcuts place-specific titles and opens public search without a sign-in prompt. |
| [KAYAK](https://mobbin.com/screens/fd2b4148-4318-45b5-b1aa-3bc763fb21b5?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Flight results | Times, stops and prices occupy distinct columns in each itinerary. DJL keeps the route and the fare basis readable together in discovery and results. |
| [Going](https://mobbin.com/screens/dd8b8f9f-96d9-4867-8bf1-b6ca90038474?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Flight-deal discovery | A destination prompt comes before refinements and the available-deal list. DJL places the full booking form before optional browsing. |
| [Klook](https://mobbin.com/screens/fc8ca79e-f842-46fc-9a39-68dfd9a216dd?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Travel homepage | A transport photograph carries the destination context above a set of product entry points. DJL uses a single illustrated waterfront feature with an actionable stay search. |
| [Tripadvisor](https://mobbin.com/screens/ff37ebe1-29a4-44fa-91e0-8a6185995415?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Destination editorial page | Location photography, a short title and editorial type establish a clear reading order. DJL pairs a destination name with a single large image. |
| [Perk](https://mobbin.com/screens/3a424130-ef10-4935-837a-8d8d775ccec8?utm_source=chatgpt&utm_medium=ai-assistant&utm_source_platform=mcp) | Travel booking workspace | The selected travel mode determines the fields shown in the booking panel. DJL keeps hotel occupancy and flight cabin controls in their appropriate forms. |

## Type and palette

Newsreader supplies the display face for destinations and page headings. Its optical-size axis suits the change from a large homepage title to smaller listing titles. Public Sans supplies dates, passenger counts, navigation and form labels. Its straightforward letterforms and tabular numerals keep prices easy to compare. Both variable families are bundled locally from the Google Fonts distribution. [Newsreader on Google Fonts](https://fonts.google.com/specimen/Newsreader) · [Production Type design notes](https://productiontype.com/font/newsreader) · [Public Sans on Google Fonts](https://fonts.google.com/specimen/Public+Sans).

The websites use midnight ink on warm paper with burnt orange for primary actions and pale apricot for selection. Both web apps use [the same color source](../../packages/design-tokens/web-colors.json). The native app has its own existing palette. [Newsreader license](licenses/newsreader-OFL.txt) · [Public Sans license](licenses/public-sans-OFL.txt).

## Components and artwork

The booking desk uses the project's shadcn fields, button group, native selects and actions. On desktop, two bookable offers sit beside the Belize City waterfront. On a phone, the offers follow the image. Each link opens the dates, room or cabin and occupancy used to calculate its displayed price. The hotel total identifies the fee due at the property, and the one-way flight shows the amount per traveler. When a featured offer is unavailable, its card links to search and omits the price. The waterfront illustration uses the fade branch of React Bits Fade Content, adapted for server-rendered visibility, local GSAP and reduced motion. Aceternity’s Card Hover Effect groups the destination’s stay and flight options and preserves a static keyboard-accessible layout when reduced motion is enabled. [React Bits Fade Content](https://www.reactbits.dev/animations/fade-content) · [Component license](licenses/react-bits.txt).

The Belize waterfront scene is an original generated editorial illustration. The two other local images represent synthetic travel inventory. None of the Mobbin previews were copied into the product.

