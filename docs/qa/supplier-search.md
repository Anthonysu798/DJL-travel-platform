# iOS supplier search

Guest, English, default text size, iPhone 17 Pro simulator on iOS 26.5, 2026-12-13 Toronto local clock. The app used the running loopback DJL service with the Duffel test adapter. Prices are nonproduction and can change on every request. No reservation or payment was attempted.

## Search and data sources

- GET /v1/flights for one adult from YYZ to YVR, January 13, 2027 returned 20 options. An intermediate debug run captured only the count and the first two currencies and amounts in minor units, directly after decoding that same request. USD 14266 and USD 21148 matched [the on-screen totals](screenshots/ios/supplier-search/response-check.png) of USD 142.66 and USD 211.48. The temporary diagnostic was removed before the final rebuild.
- GET /v1/hotels returned NOT_SUPPORTED for Toronto. The current provider profile omits Hotels. Enable the client flag only after Stays is available on DJL and a dated hotel request succeeds.
- GET /v1/car-rates returned no inventory for YYC January 17–19, 2027, age 30, CA. The empty result returned to the search ticket via Change search. No fictional location was substituted.
- The airport directory is shared with the traveler website. The asset contains 9,044 unique codes, names and geography. It supplies no prices. Suggested flight destinations launch a fresh DJL request.

## Reproduction

Run in apps/mobile with the matching local provider stack. Use the simulator's Device Hub view for navigation.

```sh
flutter analyze --no-pub
flutter test --no-pub --dart-define=DJL_PROVIDER_SANDBOX=true test/features/supplier_search_test.dart
flutter test --no-pub --concurrency=4 test/features/{home,flights,cars,account,app_shell_test.dart,repositories_test.dart,guest_redesign_test.dart,integration_wiring_test.dart,trips/trips_places_test.dart}
flutter run --no-pub -d "iPhone 17 Pro" --dart-define=DJL_PROVIDER_SANDBOX=true
```

Release gates remain open. Repeat the native flows on Android. Exercise bookings and cancellations separately with designated test travelers. A production inventory check needs the production DJL endpoint and enabled supplier products.

## Initial verification of build 92f74b7232e23b7c

Debug kernel SHA-256 prefix, rebuilt without price logging. Flutter analysis passed. All 533 selected standard tests and four supplier-profile tests passed.

| Case | Steps and expectation | Observed |
|---|---|---|
| V12-MOB-SHELL.1 | Open My Trips and Account. The status area should match the page. | Passed on [My Trips](screenshots/ios/supplier-search/trips.png) and [Account](screenshots/ios/supplier-search/account.png). Account shows Test mode. |
| V12-MOB-EXPLORE.1 | Launch with Stays disabled. Expect Flights and Cars and a reachable search button. | [Passed](screenshots/ios/supplier-search/home.png). |
| V12-MOB-FLIGHTS.1 | Tap Tokyo from My Trips and open the first result. Expect the same route, dates and total. | Nine [fares](screenshots/ios/supplier-search/tokyo.png). USD 286.67, YVR to HND, January 18 to 19 matched [fare details](screenshots/ios/supplier-search/detail.png). |
| V12-MOB-CARS.1 | Submit Calgary and return via Change search. | Passed during development. Empty-state copy was shortened after the native check. See the follow-up run below. |

## Final build c4b0b58d562001e1

The prior build exposed an overlap on Back after a new trip suggestion created a recent search. A layout adjustment held the board in place even when the traveler had arrived from a different tab. Restricting that adjustment to Explore actions and protecting the status inset independently of scroll events fixed the overlap.

On the same iPhone and local clock, choose My Trips, Paris, then Back. The [Paris search](screenshots/ios/supplier-search/paris.png) returned 20 fares and the [Explore header](screenshots/ios/supplier-search/fixed-return.png) stayed clear of the clock. Select Cars and search Calgary. The [empty state](screenshots/ios/supplier-search/fixed-car.png) showed the revised text and Change search. Use that action and select [My Trips](screenshots/ios/supplier-search/fixed-trips.png). The status area and page are both white. All four navigation checks passed.

Flutter analysis passed. All 545 selected standard tests and four provider-profile tests passed on the final source.
