# Airline symbols

The traveler website uses Duffel’s light-background, full-color airline symbols. The artwork remains the property of the respective carriers. These images identify the airline selling an offer. They do not represent a partnership with DJL. Confirm applicable supplier and carrier branding terms before public redistribution.

[Airline schema and logo fields](https://duffel.com/docs/api/airlines/schema) · [Iberia symbol](https://assets.duffel.com/img/airlines/for-light-background/full-color-logo/IB.svg) · [British Airways symbol](https://assets.duffel.com/img/airlines/for-light-background/full-color-logo/BA.svg) · [Duffel Airways sandbox symbol](https://assets.duffel.com/img/airlines/for-light-background/full-color-logo/ZZ.svg)

The 60 files in `apps/web/public/images/airlines` retain the supplier SVGs. Each filename is its source IATA code followed by `.svg`, under the same Duffel path as the examples above. The component accepts only local files in its allowlist. When extending the list, validate the SVG for scripts, event attributes and external dependencies, then inspect it at both the fare-card and checkout sizes. Missing and failed symbols use the plane icon and leave the visible airline name unchanged.
