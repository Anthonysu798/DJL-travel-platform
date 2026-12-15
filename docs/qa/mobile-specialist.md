# Flutter implementation and smoke checks

The Flutter client uses the generated `djl_contracts` package, bundled synthetic Harbour House imagery, and the same local API and ledger as the web surfaces. See [native design decisions](../design/mobile.md) and [build instructions](../../apps/mobile/README.md).

## Native launch evidence before the final routing update

| Platform | Build and environment | Expected and observed | Result |
| --- | --- | --- | --- |
| iOS | XcodeBuildMCP build/run at 2026-12-04 07:14 UTC, Runner Debug arm64, iPhone 18 Pro Simulator iOS 27.0 | Build and install Runner for the running simulator. Build and run reported success with no diagnostics. Handed the device to independent QA for full visible verification. | Build and launch passed |
| Android | Flutter APK Debug, SHA-256 `feef7b02ff36e99576c40651387059c3753b164a8736be5f8dc8e250629e64ea`, Pixel 9 Pro emulator Android API 36 | Cold start the installed app. Android returned `Status: ok`; the visible Hotels form showed default dates February 6–8, 2027, one guest, and the four navigation destinations. [Native screenshot](screenshots/android/mobile-launch/hotel-search.png) | Build and launch passed |

Source fingerprint at platform handoff was `mock-729f58ae798c5e6c`. Builds use the isolated local mock API and synthetic inventory. The default ports are iOS `127.0.0.1:4300` and Android `10.0.2.2:4300`. The Android emulator used a read-only host AVD session. No traveler was signed in during Android startup capture.

## Automated checks

From the mobile directory, `flutter analyze --no-pub` reported no issues and `flutter test --no-pub --reporter expanded` passed four checks. The tests cover readable light-theme body text, preserving the same idempotency key and purchase body across a simulated process restart after an uncertain response, clearing a declined payment attempt, and recovering from an unavailable return while preserving a round-trip LaGuardia search.

## Earlier iOS interaction

On the preceding build, Computer Use in Device Hub reached Hotels, ran the Belize City search, opened Harbour House, signed in as Traveler B, selected the synthetic declined test payment, and observed the decline message with Pay disabled until a new method was selected. The quote and details showed USD 270.00 online, USD 12.00 due at the property, and USD 282.00 for the stay. The build used the local ledger and the fixture dates February 6–8, 2027. The screenshot exposed low-contrast body text, so the theme was corrected and the superseded screenshot was excluded. Independent QA owns screenshots and complete Computer Use journeys on the integrated build.

Xcode 27 initially stopped the pre-migration UIKit app on launch. The corrected Runner uses the scene lifecycle and registers plugins through the implicit Flutter engine. The generic iOS simulator build on this Flutter/Xcode combination also needed a specific simulator build with `ARCHS=arm64 ONLY_ACTIVE_ARCH=YES`. [Flutter migration guide](https://docs.flutter.dev/release/breaking-changes/uiscenedelegate)

## Final routing update

At source fingerprint `mock-2732e68ad10a91e1`, the airport picker lists both New York Kennedy and New York LaGuardia. A denied return quote opens an actionable route back to the same search with origin, destination, dates, and results retained. A Flutter widget test selected LaGuardia after searching “New York”, requested a round-trip quote, simulated the provider's denied return, and verified the preserved search. This test exercises the Flutter UI and the generated transport interface with a test double.

The final Runner Debug arm64 build for iPhone 18 Pro completed at approximately 07:17 UTC. The final Android Debug APK SHA-256 is `9f6b4602cd9321a769a8ab8dafef8f76ddf927f0fc05c135c26e19b4047dbc85`. These artifacts were built while the independent reviewer controlled the running native devices. They were handed off for installation and device retest after the active journeys.

## Expanded cabins and Android accessibility

On the diagnostic and cabin build (Android Debug APK SHA-256 `bd011e79ec364421adda670df26878c51d36bc42f51a5dcc1908a4bb9948780e`), a second Android API 36 emulator ran with font scale 1.6 and Android animation scales set to 0. Tests used Computer Use via the loopback viewer of the actual Android screen. The reviewer retained the first emulator and iPhone 18 Pro.

| Check | Actions and observed outcome | Evidence |
| --- | --- | --- |
| Business fares | Open Flights, choose Business, search the shared mock route YYZ to BZE for February 7, 2027, then scroll to the result. One Coastal Airways fare appeared at USD 995.00. The baggage text wrapped and the search retained Business. | [Native screenshot](screenshots/android/mobile-specialist-a11y/business-fare-large-text.png) |
| Premium Economy fares | Reopen Cabin, select Premium Economy, search, then scroll to the response. One Air Meridian fare appeared at USD 614.50 with local departure and arrival, nonstop, and baggage. | [Native screenshot](screenshots/android/mobile-specialist-a11y/premium-economy-large-text.png) |
| Hardware focus | Move from Passengers to Cabin with Tab. Observe the green native input focus outline, use Enter to open the menu, and use directional keys to move selection. | Observed through Computer Use |
| TalkBack | Enable the preinstalled TalkBack service on the disposable emulator and relaunch DJL Travel. Android reported touch exploration enabled and TalkBack visibly outlined the Local demo label. The viewer did not reliably forward exploration to the next target, and this emulator ran without audio. Restored the previous TalkBack setting after capture. | [Native screenshot](screenshots/android/mobile-specialist-a11y/talkback-focus.png) |

The Android results establish fare filtering, wrapping, basic keyboard focus, and initial screen-reader focus on the discovery surface. Full TalkBack traversal, announcement content, and gesture activation remain pending.

## Safe client crash diagnostics

The app installs fixed diagnostic codes for Flutter framework errors and uncaught root-isolate errors and shows a generic, readable error screen. A regression injects a synthetic private canary in both the exception and stack. It asserts the two fixed emitted codes, absence of the canary in emitted diagnostics, and absence from the rendered fallback. The test covers the app-level handlers rather than a native operating-system crash report.

## iOS native offer activation, keyboard, and held booking

On iPhone 16 Pro Simulator with iOS 18.0, the earlier snapshot showed North Atlantic Air as a text node and refused an accessibility tap. The rebuilt app exposes the flight result as a button with a tap action. XcodeBuildMCP activated the exact accessibility element and reached Fare details. The Flutter regression also checks the result role and action.

I selected Review final quote, signed in as synthetic Traveler B, and checked the USD 448.00 decision. Typing one disposable character in Traveler name, removing it, and pressing the keyboard Next action moved focus to Contact email. The green border was visible while the software keyboard stayed open. The simulator driver delivered Tab keystrokes but did not resolve the expected focused-element predicate. VoiceOver speech was outside this specialist run. [Native checkout focus screenshot](screenshots/ios/mobile-specialist-a11y/checkout-next-email-focus.jpg)

After dismissing the keyboard, I submitted the approved mock payment. My Trips displayed North Atlantic Air, “Booking under review”, and USD 448.00. The read-only ledger showed held status, risk hold, payment and supplier state not started, zero captures, zero supplier orders, and one audit event. This covers the traveler-side hold. Staff release and the expired and declined variants require their individual integrated runs. [Native hold screenshot](screenshots/ios/mobile-specialist-a11y/held-trip.jpg)

## Offer accessibility retest before the receipt wording change

The Android Debug APK used for the offer accessibility retest has SHA-256 `4ce7a8c604fa5b44156377c8afc8747caaae64b4cfe9e53d8d55616dd973d865`. The final iPhone Simulator Runner Debug arm64 build completed at approximately 07:53 UTC. Both artifacts were installed and launched on the two specialist devices. `flutter analyze --no-pub` reported no issues, and all six Flutter tests passed.

| Platform | Final result | Reproduction |
| --- | --- | --- |
| iOS 18.0, iPhone 16 Pro | Native targets list Harbour House as a button. The exact accessibility tap opened Hotel details with the itinerary and price context. The preceding build also verified the North Atlantic Air native fare button, hardware Next action into the email field, and the traveler-visible held booking. | Hotels, Search hotels, scroll to Harbour House, activate its native button. For the flight path, search one-way YYZ to BZE, activate North Atlantic Air, open the final quote, then use the software keyboard Next action from Traveler name. |
| Android API 36, emulator-5582 | The native Android tree reports Harbour House as a clickable, focusable `android.widget.Button`. The actual result screen showed a wrapped card, USD 282.00 stay total, USD 135.00 per night, and USD 12.00 due at the property. [Final native screenshot](screenshots/android/mobile-specialist-a11y/hotel-card-large-text.png) | At font scale 1.6 and Android animation scales 0, open Hotels, Search hotels, scroll to Harbour House, and inspect the native accessibility class. The labelled photo is available on Hotel details. |

The Runner Profile configuration now includes the CocoaPods Profile settings. A fresh `pod install` completed without its earlier configuration warning. The test emulators stayed available and the shared reviewer devices were untouched. TalkBack returned to its starting setting on emulator-5582. Audio and full screen-reader traversal remain open checks.

## CU04 Android response loss and cold restart

On the Android build used for the offer accessibility retest, emulator-5582 used synthetic Traveler B and Old Port Lodge for February 6–8, 2027. The app displayed USD 334.00 payable online and USD 2.00 due at the property. The isolated backend armed one response loss for Traveler B only.

1. Submitted the approved mock payment in the native Android checkout. Android immediately presented the interrupted connection and same-purchase retry with the accepted USD 334.00 online total. [Response-loss screenshot](screenshots/android/CU04/traveler-b-response-lost.png)
2. Force-stopped and relaunched only DJL Travel. My Trips restored the same-purchase retry action from the previous process. The server-side card had already settled to confirmed by this point. [Cold-restart screenshot](screenshots/android/CU04/traveler-b-retained-after-restart.png)
3. Activated Retry same purchase. The receipt showed booking confirmed and payment paid. The read-only ledger reported one supplier order and one capture of USD 334.00. The duplicate callback drill accepted the first event and classified its replay as duplicate. The inbox contained one processed travel callback, and supplier order and capture counts stayed at one. Returning to My Trips showed the confirmed booking with the retry action cleared. [Confirmed screenshot](screenshots/android/CU04/traveler-b-confirmed.png)

This specialist Android run supplements the independent desktop-to-Android handoff. The opaque receipt reference is held in a private temporary file and omitted from these screenshots and release evidence.

## MOB-HOT.2 native edge checks

On the iOS offer-accessibility build, searching Belize City returned eight synthetic stays. The Garden Residences at the Old Harbour Promenade was reachable as an accessibility button. Its full title wrapped across four lines without clipping and the missing-photo placeholder rendered on Hotel details. Back restored the search screen with the same destination, dates, and guest count. This replay used check-in February 6, checkout February 8, and one guest. [Long property and fallback](screenshots/ios/CU11/traveler-b-long-property-fallback.jpg)

Entering an unmatched synthetic destination and submitting Search hotels showed “No stays match. Change the destination or remove the filter.” The app retained the typed destination next to the dates and occupancy so the traveler could recover. [Empty hotel results](screenshots/ios/CU11/traveler-b-empty-hotel-search.jpg)

## MOB-AIR.2 native recovery

| Case | Final native result | Evidence |
| --- | --- | --- |
| Ambiguous airport | The iOS picker exposed distinct New York Kennedy JFK and New York LaGuardia LGA buttons. Activating the LGA button replaced the aircraft board origin with LGA. The Flutter widget regression also enters “New York” and verifies both choices. | [Native airport choices](screenshots/ios/CU11/traveler-b-new-york-airports.jpg) |
| Invalid return date | Android used depart February 7 and return February 14, 2027. The TalkBack-free return picker disabled February 1–7. Tapping February 7 did not change the selected February 14. February 8 was the first enabled day. | [Native date picker](screenshots/android/CU11/traveler-b-disabled-return-date.png) |
| Unavailable return | On iOS selected LGA to BZE, February 7–14, and the Island Connector round-trip fixture. The final quote displayed “This return flight is unavailable. Choose a different return date or fare.” Activating Back to flight search retained LGA, February 7, and February 14. | [Native recovery screen](screenshots/ios/CU11/traveler-b-unavailable-return.jpg) |
| Expired flight quote | On iOS signed in as Traveler B, selected the Air Meridian overnight round trip and issued a new USD 877.00 quote. An isolated test operation moved just this newly issued unpurchased quote's server expiry into the past. Pay returned “This offer expired”; Request fresh quote produced a new payable USD 877.00 quote. The aged quote had zero bookings. | [Expired quote](screenshots/ios/CU11/traveler-b-expired-flight-quote.jpg) · [Fresh quote](screenshots/ios/CU11/traveler-b-fresh-flight-quote.jpg) |

## TalkBack speech captions on the disposable Android emulator

Enabled Display speech output under TalkBack Developer settings and activated the preinstalled Android TalkBack service while a synthetic Air Meridian quote was open. Android reported touch exploration enabled and the app visibly showed a green accessibility focus outline on checkout Back. Tried the documented TalkBack key plus Right arrow, regular Tab, and a one-finger right swipe. The focus did not move reliably, and the speech caption did not appear in the available frames. The emulator was started without audio, so audible output remains unverified. The browser form announcement was conditional on captions working. Restored both TalkBack and Display speech output to off on emulator-5582. No host accessibility setting changed. [Native checkout focus](screenshots/android/mobile-specialist-a11y/talkback-checkout-focus.png) · [Android developer guidance](https://developer.android.com/guide/topics/ui/accessibility/testing) · [TalkBack keyboard shortcuts](https://support.google.com/accessibility/android/answer/6110948)

The Device Hub appearance inspector provides a per-simulator VoiceOver control. The specialist did not change host VoiceOver. [Xcode release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes)

A separate native iOS replay used a nondefault guest count of two. Hotel details reported two guests, and Back retained two guests together with the February 6–8 dates and Belize City. [Nondefault occupancy retained](screenshots/ios/CU11/traveler-a-retained-two-guests.jpg)

## CU05 fresh iOS holds and receipt payment wording

Created two North Atlantic Air holds as synthetic Traveler A on the spare iPhone 16 Pro. Both quotes were valid until 08:33 UTC. The independent reviewer released the first hold and declined the second through the actual staff browser. On iOS My Trips showed Ticket issued and Booking declined respectively. Both reopened receipts matched their own private handoff references. [Both iOS statuses](screenshots/ios/CU05/traveler-a-risk-decisions-in-trips.jpg)

| Decision | Native receipt and read-only ledger |
| --- | --- |
| Release | Ticket issued, payment Paid, one supplier order, one capture of USD 448.00, three audit events. [Cropped native receipt](screenshots/ios/CU05/traveler-a-release-receipt-title.jpg) |
| Decline | Booking declined, payment and supplier state not started, zero captures, zero supplier orders, three audit events. [Cropped native receipt](screenshots/ios/CU05/traveler-a-decline-receipt-title.jpg) |

The first declined receipt rendered the unstarted payment as Pending. The correction maps that terminal state to No payment collected. Flutter receipt tests exercised confirmed, held, and declined states. The rebuilt iOS app reopened the exact declined receipt and showed No payment collected. The crop omits the opaque booking reference. [Corrected native payment line](screenshots/ios/CU05/traveler-a-decline-no-payment-collected.jpg)

## Previous receipt wording build

The previous receipt wording build used Android APK SHA-256 `58ce03c81eb1ddf895ec09fb32c0b407e28175cf5e7de62b8b367dfd4466d6b3`. Its iOS Runner Debug arm64 simulator build completed at 08:24 UTC. Both built successfully and were installed on the spare devices. The Android package reached the foreground, and the native iOS receipt retest confirmed the terminal decline text. `flutter analyze --no-pub` reported no issues and all nine Flutter tests passed.

## CU11 iOS catalog loading and March 13 overnight itinerary

On the final iOS build installed on iPhone 16 Pro, I submitted the Belize City query while the isolated mock catalog had a four-second delay. The visible button changed to Searching hotels, was disabled during the request, and displayed the progress track. The native accessibility snapshot also reported Searching hotels. [Native loading state](screenshots/ios/CU11/native-hotel-searching-delayed.jpg)

On one-way YYZ to BZE, selected March 13, 2027 in the native date picker. Air Meridian returned departure March 13 at 22:30 and arrival March 14 at 06:15, marked Next day, with one MIA stop and a 95-minute layover. The local date labels straddle the March travel clock change. Selecting Nonstop excluded the overnight fare. Lowest total ranked Island Connector first at USD 447.00. Opened the fare and pressed Back. The search retained March 13, One way, Nonstop, and Lowest total, and showed six fares. [One-way search](screenshots/ios/CU11/native-march-13-overnight.jpg) · [Retained filters after Back](screenshots/ios/CU11/native-march-13-back-retained-filters.jpg)

## Definitive mobile handoff and CU10 automatic checkout announcement

The definitive Android Debug APK SHA-256 is `8bf8af2466c2887df01933011ec848bf583365746b8a2661f5b064061ae2e474`. The definitive iOS Runner Debug arm64 simulator build completed at 08:58 UTC. Both handoff installers were compared with their built sources. The Android APK hashes match and the copied iOS app bundle has no differences. Flutter analysis reports no issues and all eleven tests pass, including active form stability, duplicate activation, iOS-only explicit decline announcement, and pending purchase recovery.

On disposable iOS 27 simulator DJL VoiceOver QA, enabled VoiceOver through its Device Hub inspector and Caption Panel inside the simulator’s Settings. A touch moved the visible focus to Check-in and Caption Panel read the date and button role. [Native VoiceOver date caption](screenshots/ios/mobile-specialist-a11y/native-voiceover-check-in-caption.png)

On the rebuilt app, staged an approved hotel quote with the Declined test payment selected and focused Pay USD 372.00. Activated the native payment button once without moving focus to the error. The last captured Pay caption was followed approximately 0.45 seconds later by “The test payment was declined. Choose another test payment…” in the actual iOS Caption Panel. The same announcement was visible about 0.90 seconds after the last Pay frame; subsequent frames moved to Back. The screenshot includes the full in-app message with the retry direction, cleared payment method, and disabled Pay. The active-form regression also checks that a normal in-flight payment keeps the form and does not expose a retry screen. [Automatic decline and retry caption, 1206 × 2622](screenshots/ios/CU10/final-native-voiceover-automatic-decline.png)

On that same iOS checkout I selected Approved test payment, submitted one retry, and reopened the confirmed and paid Garden Residences receipt. The isolated read-only ledger showed one new booking, one accepted supplier order, and one capture of USD 372.00. The independent reviewer verified the ledger via a protected temporary reference. [Paid receipt excerpt](screenshots/ios/native-routes/booking-help-expanded.png)

The final Android TalkBack rerun used the matching latest APK and elicited the decline and choose-another-payment wording through actual Android accessibility dispatch. [Final native Android TalkBack evidence](screenshots/android/CU10/talkback-final-apk-decline.png)

## Additional final iOS route evidence

- [Signed-out Account with synthetic sign-in controls](screenshots/ios/native-routes/account-sign-in.png)
- [Signed-in Account with blank saved traveler fields](screenshots/ios/native-routes/account-signed-in.png)
- [Air Meridian Fare details with local dates, next-day arrival, layover, duration, and baggage](screenshots/ios/native-routes/fare-details.png)
- [Booking help expanded on the native receipt, cropped to omit the booking reference](screenshots/ios/native-routes/booking-help-expanded.png)

Restored both Caption Panel and VoiceOver to Off on the disposable device and verified Device Hub keyboard capture was Off. Shut down only DJL VoiceOver QA. The primary iPhone 18 Pro, iPhone 16 Pro, and both test Android emulators remained available. [Restored simulator settings](screenshots/ios/mobile-specialist-a11y/simulator-accessibility-restored.png)
