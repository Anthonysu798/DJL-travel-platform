# Worldwide flight search

Build web-dev-bf0431b58255 ran on December 13, 2026 using the Toronto clock, guest traveler web, Next development mode and the Duffel sandbox. Implementation self-check.

## Data and upkeep

The server-side importer at `services/api/scripts/sync-airports.mjs` read 46 pages from the [Duffel airport directory](https://duffel.com/docs/api/airports/get-airports). The web snapshot contains 9,044 unique IATA codes across 235 countries and territories. It stores public identifiers, names and coordinates. Airport presence says nothing about scheduled service or a fare for a particular date.

The local stack checks the age of this snapshot on sandbox start, restart-web and build. After 24 hours these commands attempt a refresh. Failure leaves the last complete snapshot in place. To refresh during local development with the server-side sandbox token file configured, run `node services/api/scripts/sync-airports.mjs` with DJL_DUFFEL_ACCESS_TOKEN_FILE set. The browser filters the imported index locally. Existing fare searches still go through the backend.

The map uses Leaflet, [OpenStreetMap](https://www.openstreetmap.org/copyright) tiles and airport coordinates. The line is a great-circle approximation between endpoints. The browser requests visible map tiles directly with an origin-only referrer. The public tile service is best effort. Review [tile usage requirements](https://operations.osmfoundation.org/policies/tiles/) before scaling traffic. Added 22 [airline symbols](../design/licenses/airline-symbols.md).

## Checks

- Searched YYZ to YUL for six travelers on January 17, 2027. The results showed 20 offers and a map with 507 km direct distance. Verified the in-app YYZ to LHR preview showed both map endpoints, the 5,707 km distance and 20 results.
- Selected Shanghai Pudong and browsed Singapore with the keyboard. The PVG to SIN query returned 20 offers and a 3,806 km route. Used both zoom controls, applied nonstop and lowest total, opened fare details and verified the filter state after navigation. No checkout or supplier order.
- Exercised the airport picker in English, French, Spanish and both Chinese scripts using touch emulation. Checked 14 widths between 320 and 1440 pixels for results overflow and the narrow phone menu placement. These were web tests. Native apps were outside the scope.
- TypeScript, design token verification and 680 web tests passed. Scoped axe checks on the English results layout returned no violations.

[Airport search](screenshots/traveler_web/web-air-desk/china.png) · [Domestic](screenshots/traveler_web/web-air-desk/toronto.png) · [International](screenshots/traveler_web/web-air-desk/asia.png) · [Phone](screenshots/traveler_web/web-air-desk/phone.png) · [Sorting](screenshots/traveler_web/web-air-desk/sorting.png) · [Narrow filters](screenshots/traveler_web/web-air-desk/tiny-stops.png)
