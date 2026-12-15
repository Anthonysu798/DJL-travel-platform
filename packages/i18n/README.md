# DJL language support

The traveler web, staff web and Flutter clients share the message catalogs in this folder. English is the source locale. French, Spanish, Simplified Chinese and Traditional Chinese ship as JSON assets with matching keys. Each entry uses its English message as a key. The four catalogs started with offline machine translation, followed by edits to the booking terminology, core controls, dates, prices, cancellation wording and common travel flows. They need human review before use for real bookings.

## Selecting a language

Web reads the djl_language cookie first, then weighted browser preferences. The globe control changes the language for the current host and reloads the page. Finish or save form edits first. The two development hosts are separate. Flutter uses the device locale until a preference is chosen in Account. It saves the choice locally and uses the Flutter Material, Cupertino and widget localization delegates. Chinese script preferences take priority over regional defaults.

## Adding UI

Use useCopy() inside a React component, or await requestCopy() in async server components. The package import named #copy selects the server or client implementation at build time. For a full sentence containing values use tx.msg with numbered placeholders so the order can vary by language. Add the same English key and all placeholders to each JSON file. Use trCopy at Flutter presentation boundaries. Keep labels separate from protocol fields, airport codes, canonical dates, currency amounts and form values. Never pass private customer information to a translation service.

Currency formatting preserves the currency and never converts prices. Supplier names, booking codes and original inventory descriptions can appear in their source language. Unrecognized strings fall back to their source. Numbered keys and English fallback are a compatibility path for existing dynamic messages. New domain copy needs its own entries and language tests.

## Checks

Run npm test in apps/web and apps/staff. The web translation tests compare catalog keys and placeholders, validate locale choice and check formatting and hotel room display. In apps/mobile run flutter pub get, flutter analyze and flutter test test/core/language_test.dart. Test layout on a small device with long labels before shipping changes. The native language selector is in Account under Travel tools.

## Offline booking help

The web and Flutter apps use the six answers in `booking-help.json`. Update the four message catalogs with any English changes, then run `python3 packages/i18n/generate-help.py` and `node --test tests/contract/booking-help.test.mjs`. The Flutter enum is generated to keep answers available without a network connection. Live eligibility, fees and status must still come from an authenticated receipt.
