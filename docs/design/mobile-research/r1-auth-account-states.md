# R1 research: auth, account and system states (Flutter traveler app)

Cluster: first run, sign-in and sign-up (email and password, passkey-ready), session ended and re-auth, account home, saved traveler details, security and sign-out, help and support entry, and the cross-cutting system states (loading skeletons, empty results, offline, server error, retry with a wait, toasts versus inline banners, live status updates).

Role: UX research for the mobile redesign. This file records references and decisions only. It changes no product code. Brand stays "Lemon Light on Misty Water" from `DESIGN.md` (Ink, one Lemon accent, Geist only, Hugeicons stroke-rounded, One Lemon Rule, Black Action Rule, no lemon text, no uppercase kickers, no icon tiles on feature cards, no invented data).

## Method and limits

- Mobbin MCP was available. 18 queries ran (19 calls, one of them a second pull), listed at the end. All Mobbin results are **iOS** screens and flows. The Mobbin MCP's `platform` parameter accepts only `ios` and `web`, so there is no Android pull. Android decisions below are iOS references translated into Material 3 idioms (see "Android translation"), not Android screens. `search_sections` covers website marketing sections only, so it was not useful for a native app and was not used.
- 41 distinct apps are cited. 20 of them are travel or booking products (Viator, Trip.com, Expedia, Agoda, Booking.com, Skyscanner, Navan, Trainline, Klook, Airbnb, Vrbo, Qantas, Marriott Bonvoy, World of Hyatt, IHG, American Airlines, Singapore Airlines, Fly Delta, BlaBlaCar, Tripadvisor). Products from other domains (Kraken, Notion, Binance, Messenger, Starling and others) are cited **for structure only** and are marked so.
- The interaction sequence was read from the flow order (what a tap opens, where an error lands, where Back or sign-out returns). Mobbin images are reference only and are not copied into the repo. All DJL layout, copy and artwork stay original.
- The current DJL app was mapped from `apps/mobile/lib` (account, session, failure, retry and notice code) and from the native screenshots in `artifacts/local/native-evidence/wave2ij/{ios,android}` (account, results error, checkout uncertain state, My Trips, receipt and filter updating were inspected).

## Current DJL screens in scope, and why they read as generic

| DJL screen or state | Where it lives today | What makes it read as generic or unfinished |
|---|---|---|
| Sign-in and create account | `TravelerSignIn` in `sign_in_page.dart`, embedded in three places: the Account tab, the My Trips tab and `SignInPage` (AppBar "Account") | A stock M3 `SegmentedButton` for the mode, floating-label outlined `TextField`s, a 12 px-radius `FilledButton` (not a pill), and the whole form dropped inline under a big title in two tabs. The dev-only "or use a test traveler" divider with outlined buttons reads like a social-login stack. There is no visual hierarchy between title, lead, mode and fields, and the primary action scrolls with the form instead of sitting in the thumb zone. |
| Account (signed in) | `account_page.dart` | "Account" display title, then "Signed in with email", then a **full-width outlined Sign out as the second element on the screen**, then an always-open edit form with empty fields, a `CheckboxListTile` and a disabled grey save button. It reads as a raw settings form. The destructive action sits above the content. |
| Saved traveler details | inside Account | Fields are always editable, with no read state. There is no saved, empty or removed visual state other than a notice. The positive notice is a **lemon** box, which breaks the One Lemon Rule. |
| Session ended | `travel_app.dart` `_accountChanged`, `TravelerSession.endedMessage` | Behaviour is right (decision 15), but the message is a generic notice box on top of the same inline form. Nothing marks it as a different moment from an ordinary sign-in. |
| Loading | `LinearProgressIndicator` for "Restoring session", "Loading account" and "Loading trips", and a progress bar under the filter chips | An indeterminate bar and no skeletons. Content jumps in when it arrives. |
| Empty trips | `trips_page.dart` | A grey `Notice` box with one line and no action. |
| Errors and retry | `Notice(tone: error)` plus a separate `TextButton('Retry')` (see `ios/hotels-filter-updating-and-failure-d30-proxy/05-...png`) | A pink box with red body text, then a bare left-aligned "Retry" text button floating below it, visually detached from the message. The generic copy "This action could not be completed. Try again." is shown with no context. |
| Offline or uncertain purchase | checkout (see `android/purchase-uncertain-timeout-retry-same-key/03-...png`) | Two stacked boxes (grey pending, then pink connection error) above the primary action. The pending state, a Warning family in `DESIGN.md`, uses neutral grey. |
| Retry-After wait | `RetryWait` (`retry_wait.dart`) | A correct countdown with a fixed live-region label, but it renders as another grey notice box under a disabled button. |
| Live status (refund) | receipt (see `ios/car-book-cancel-refund/13-...png`) | "Refund settled" is a lemon box, so status borrows the "selected or next" accent. Rows are plain key and value pairs with no status pill, no steps and no freshness stamp. |
| Help | receipt "Booking help" text button that toggles a notice | No help entry from Account. The web has `/support`, but mobile has nothing equivalent. |
| Shell | `HomeShell` | The text "DJL Travel" in an AppBar on every tab, a "Local demo" text badge, and an M3 `NavigationBar` with a lemon indicator. There is no horizon mark. Geist is not bundled (`pubspec.yaml` has no fonts), so iOS renders SF and Android renders Roboto. |
| Every `Notice` | `travel_widgets.dart` | Every notice is a live region, including static ones such as the empty-trips line, so static text is announced as if it changed. There is no Warning tone at all, so pending states fall back to grey. |

## Citation table

All references are iOS (Mobbin).

| App | Platform | Flow or screen | Link | Observation (what happens on tap, error or Back) | Decision for DJL |
|---|---|---|---|---|---|
| Viator | iOS | Creating an account (flow) | [flow](https://mobbin.com/flows/e4ac156f-7fd7-4969-867a-69a2a3d4420d) | Explore stays browsable. Tapping Profile raises a "Welcome" sheet over a photo collage with one email field, one "Log in or Sign up" action and social buttons. After sign-in, Profile is a grouped list (Account settings, Preferences). | Adopt: sign-in is a sheet raised from where the traveler is, and the account home is a grouped list. Avoid: the identifier-first single field. DJL's API has separate sign-in and create endpoints, and an "does this email exist" step would reveal which emails have accounts. |
| Trip.com | iOS | Creating an account (flow) | [flow](https://mobbin.com/flows/cbc2d4e8-2cb8-4a31-9b8d-4b8ef5012f0b) | "Sign in or Create an Account" puts its Continue action in the bottom safe area, above the keyboard. The account hub that follows is a tile grid with coins, promo badges and a verify-email banner. | Adopt: the primary auth action is pinned to the bottom and rises with the keyboard. Avoid: tile-grid hubs, loyalty widgets and promo badges (no data, and DJL bans icon tiles). |
| Expedia | iOS | Onboarding (flow) | [flow](https://mobbin.com/flows/2bbfa0a8-b0bb-41c4-bde2-57fa2882e15e) | Splash, then an email-code step with "You can request another code in 24s" directly under the action and "Enter password instead" below it, then home with no carousel. | Adopt: wait copy directly under the disabled action, and no onboarding carousel. Avoid: a marketing-consent checkbox inside auth. |
| Agoda | iOS | Creating an account (flow) | [flow](https://mobbin.com/flows/2d8ae3ef-0d7d-4350-a70e-dbb313d8a08d) | Home shows an inline "Login/Sign up" card in context. A wrong OTP puts a full-bleed red banner at the top of the screen, far from the field, with a resend countdown under the action. | Adopt: invite sign-in in context, never as a gate. Avoid: an error banner detached from the field it is about. |
| Agoda | iOS | Onboarding (flow) | [flow](https://mobbin.com/flows/bd6cf0f5-bf57-40d4-9c52-9cd1ef01c837) | Splash, then a notification pre-prompt with a mascot, then home with the inline login card. No forced sign-in. | Adopt: launch straight into Explore. Avoid: permission pre-prompts and mascots (DJL has no notifications). |
| American Airlines | iOS | Onboarding (flow) | [flow](https://mobbin.com/flows/6b528238-ded4-48b2-8b45-8ea9d71db138) | Splash, then a gate with Log in, Continue as guest and Join, then home. | Avoid: a gate before browsing. DJL browsing needs no account. |
| Trainline | iOS | Onboarding with account creation (flow) | [flow](https://mobbin.com/flows/218110f0-9d63-43c5-b088-7e385eb658ea) | The new-customer form shows a live password checklist that ticks green as you type. Create account shows a blocking "Loading..." HUD. | Adopt: live rule feedback while typing (DJL keeps its exact "Use at least 15 characters: N more to go." text). Avoid: blocking HUDs; progress belongs in the button. |
| Trainline | iOS | Sign in screen | [screen](https://mobbin.com/screens/12fbc08f-261a-4c06-86fa-b6ab762b9ae5) | Sign in is a sheet with Cancel. "Forgot?" sits on the password label row. Create an account is a secondary outlined action at the bottom. | Adopt: a sheet with an explicit close, and create account as the secondary route. Avoid: Personal/Business tabs and social stacks. |
| Navan | iOS | Login error screen | [screen](https://mobbin.com/screens/0b571c79-3fc0-41e6-9b53-da29ea30a452) | A wrong password turns the field red with an icon and the message "Wrong username or password" directly under it. The email is shown locked with "Change". | Adopt: inline field errors with the red ring and an icon, as `DESIGN.md` "Form validation" specifies. |
| Kraken (structure only) | iOS | Logging in (flow) | [flow](https://mobbin.com/flows/91ea67c0-90d9-40e1-b59e-ac59058d6a03) | The signed-out Account tab still lists what works without an account and puts Sign in at the bottom. The sign-in screen has a close X, an eye toggle and a spinner inside the primary button while busy. | Adopt: the signed-out Account still offers Help and About, and progress shows inside the button. |
| Kraken (structure only) | iOS | Invalid credentials screen | [screen](https://mobbin.com/screens/298c6c1f-d996-45ad-9ee2-59ec7d26d9d8) | A form-level error card with an icon sits between the fields and the pinned actions. | Adopt for form-level server errors (for example "Check your email and password, then try again."): place them directly above the primary action. |
| Singapore Airlines | iOS | Invalid login details | [screen](https://mobbin.com/screens/3b43b4d9-43b4-4728-a980-e0f78022aa82) | A blocking modal with a paragraph and OKAY for a wrong password. | Avoid: a modal for a recoverable field error. |
| LARQ | iOS | Wrong credentials alert | [screen](https://mobbin.com/screens/18c7d362-9406-4405-806a-0fefb1c7072c) | A system alert reading "Whoops! Wrong credentials". | Avoid: a jokey tone and system alerts for validation. |
| Binance (structure only) | iOS | Login status expired | [screen](https://mobbin.com/screens/7dd9f150-2138-436e-bc8a-5f2e47cff09c) | A session-expired modal with an error code over the login sheet. | Avoid: modals and error codes for session end. |
| Meta Quest (structure only) | iOS | Session Expired alert | [screen](https://mobbin.com/screens/4dfcbeac-6e04-4496-be80-4323c4668041) | A system alert with a long paragraph over a spinner. | Avoid. |
| Messenger (structure only) | iOS | Re-enter password sheet | [screen](https://mobbin.com/screens/d66f1f53-df0d-4dde-ade6-0f855b484881) | A sheet saying "For your security, please re-enter your password to continue". It keeps the identity and asks only for what is missing. | Adopt the re-auth sheet shape for session end. DJL does not store the email, so it relies on platform autofill (iCloud Keychain, Android Autofill) instead of prefilling it. |
| Starling (structure only) | iOS | Password re-entry inside payment review | [screen](https://mobbin.com/screens/b7861998-28ff-4fa2-a5bb-9082296e5c57) | Re-auth happens in a sheet over the transaction, with the transaction still behind it. | Adopt for checkout session end (decision 15: checkout keeps its page and signs in there). |
| Chipotle (structure only) | iOS | You've been signed out | [screen](https://mobbin.com/screens/8fc394b3-979d-4be0-9bf1-386ccda529ec) | A full-screen statement with Sign in and Continue as guest. | Adopt: say what happened, then offer sign in and a way to keep browsing. Avoid: uppercase type and the mascot. |
| Agoda | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/e811dc9e-44ae-45ef-9f68-754f3c5d097d) | The More tab shows a welcome header, then groups (Help and info, then Manage your account with Sign out last). Signing out returns the **same tab** in its signed-out form with the groups still there. | Adopt: one tab with two states, and sign out in the last group. Avoid: showing the email in the header (DJL's account label never shows an email). |
| Booking.com | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/df284bbf-47da-4804-a40f-4d35bb7131a4) | Grouped inset lists (Help and support, Legal and privacy). Sign out is a standalone red-text row at the bottom. Signed out, the tab shows "Sign in or register" and keeps the lists, but the tab label changes to "Sign in". | Adopt: grouped inset lists, and Sign out as a separate danger row. Avoid: renaming the tab (navigation stays stable, and tests and the PRD call it Account). |
| Navan | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/a5d597ea-89d6-4c38-8e90-d65d339e1826) | A Log out link opens a system alert ("Would you like to log out?" No / Log out), then the login screen. | Adopt: a native confirmation (iOS action sheet, Android dialog). Avoid: decorative wave backgrounds. |
| Fly Delta | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/f55b83c0-b05d-41da-beb4-72a15afdb3fd) | "LOG OUT" is uppercase text in the More header. Signing out lands on Explore with "Log In or Join Now". | Avoid: uppercase, and sign-out hidden in a header. |
| Marriott Bonvoy | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/5daef9c1-04ac-4c0f-ad11-b82695820287) | The signed-in account is a grouped list with Sign Out last. The signed-out account shows an illustration, one value line, an ink "Sign In" pill and "Create an Account" as a text link. | Adopt: the signed-out state is one statement, an Ink pill and a create-account text link. Avoid: uppercase section heads and illustrations. |
| World of Hyatt | iOS | Logging out (flow) | [flow](https://mobbin.com/flows/3b91ee48-1cd7-4145-888a-b92a0d6377fb) | A long legal list in Account, then an outlined Sign Out, then home with "Join, Sign In" in the header. | Avoid: legal links dominating the account home. Group them under About. |
| Skyscanner | iOS | Logging in (flow) | [flow](https://mobbin.com/flows/7433af1f-bb29-4c60-8f96-77ea7e7f2186) | The signed-out Profile has a "Log in or sign up" pill, one line, then 2x2 illustrated tiles. Signed in, it shows an initials avatar. | Adopt: one line on why an account helps. Avoid: illustrated tiles (DJL bans icon tiles on feature cards). |
| Skyscanner | iOS | Adding a traveler (flow) | [flow](https://mobbin.com/flows/ff49d725-d350-4484-8c3e-e1411ffd5456) | "Your details" (Login info, Traveler info, Account management, Log out), then Traveler info with a purpose line, a saved row and a **dashed "Add traveler details" slot**, then Add a traveler with "exactly as they appear on their passport" and Done. | Adopt: a purpose line, read-then-edit, and a dashed empty slot (matches `DESIGN.md` dashed empty states). |
| Navan | iOS | Personal info (flow) | [flow](https://mobbin.com/flows/fc52b7b3-f29d-485f-8487-f9a4c8a0075e) | Read-only rows with "Edit personal info" pinned at the bottom. | Adopt: a read view with Edit opening the editor. |
| Klook | iOS | Saved details (flow) | [flow](https://mobbin.com/flows/be7b7e8b-c864-4cbe-b89a-9906ecdfba68) | Saved travelers show masked names ("*** Lee") with an eye toggle to reveal. An empty tab shows an illustration and a pinned Add button. | Adopt: mask the saved name and email at rest, with a reveal toggle (shoulder-surfing and screenshots). Avoid: illustrations and joke copy in the empty state. |
| Trip.com | iOS | Travelers and contacts (flow) | [flow](https://mobbin.com/flows/8e503876-d3fa-4498-b162-33f59cfe46e4) | Two rows, each with a one-line purpose ("Select travelers faster when booking"). | Adopt: every account row says what it is for. |
| Expedia | iOS | Basic information screen | [screen](https://mobbin.com/screens/4fe132ab-46b0-4149-9fa6-d061d1a355d7) | Sections with "Make sure this information matches your travel ID" and an Edit link per section. | Adopt: section-level Edit, and the travel-document hint (DJL already says "As shown on the travel document"). |
| Urban Company (structure only) | iOS | Help from a booking (flow) | [flow](https://mobbin.com/flows/a4d9b68e-8488-4a92-be56-b27e2e88e09f) | Booking detail has Help in the top bar. It opens "How can we help?" with recent bookings first, then topics. | Adopt: help starts from the booking (the same model as the web `/support`). |
| Trip.com | iOS | Customer support (flow) | [flow](https://mobbin.com/flows/b0e60342-a837-4b4a-819b-7d2ee8eee9f3) | Booking cards with status chips and per-booking questions, then chat, call and emergency rows. | Adopt: per-booking help rows. Avoid: chat and call rows (DJL has no support channel in product data). |
| Viator | iOS | Help center (flow) | [flow](https://mobbin.com/flows/06824ed7-2641-4bdc-b93e-83432f1cf15d) | Profile has a Support group with Help, which opens a Help Center with search and topic lists. | Adopt: Help in a Support group on Account. Avoid: search (there is no help corpus). |
| BlaBlaCar | iOS | Awaiting approval screen | [screen](https://mobbin.com/screens/dd6e183d-a03d-49d1-9d58-2add0853fa54) | A status headline, a deadline pill and "Get support" in the header of the booking. | Adopt: a help entry in the trip or receipt header (cross-cluster note for trips). |
| Fresha (structure only) | iOS | No internet in results | [screen](https://mobbin.com/screens/b6f7d349-7d9f-466f-87ce-a2ed5c95b585) | The offline state replaces only the list region. Search and filter chips stay, and a "Try again" pill sits under one line. | Adopt: states replace the failing region only. |
| Qantas Airways | iOS | Trips offline | [screen](https://mobbin.com/screens/18f77caf-19d5-4199-98b4-a36f34096d23) | "You're not connected" with an error code "[IN01]" and a Try again link, plus a snackbar repeating the message. | Avoid: duplicate messages and error codes. |
| AllTrails (structure only) | iOS | Offline mode strip | [screen](https://mobbin.com/screens/247ad1bd-9535-4174-879f-789bd6f8863b) | A thin "Offline mode, Refresh" strip at the top while content stays usable. | Adopt only if a connectivity signal is added (open issue 7). Otherwise per-request states. |
| CHOPT (structure only) | iOS | You are offline | [screen](https://mobbin.com/screens/ebc40138-872c-4dab-b77c-1abed601374e) | A full-screen mascot with uppercase "YOU ARE OFFLINE". | Avoid. |
| Airbnb | iOS | Loading skeleton | [screen](https://mobbin.com/screens/511f785b-c4a3-49c4-8e30-caf824b037ff) | The skeleton mirrors the real layout: search pill, chips, image cards and two text lines per card. | Adopt: skeletons drawn from the real layout of each list. |
| Vrbo | iOS | Loading skeleton | [screen](https://mobbin.com/screens/2052b6f4-d359-43b4-8f6d-0ea13b613ec0) | Skeleton cards with "Searching hundreds of properties for you!". | Avoid: invented counts or claims while loading. |
| Airbnb | iOS | No results with filters | [screen](https://mobbin.com/screens/6ce3bee2-db16-4065-8e66-ac1c8c331136) | One "Remove X" chip per active filter. | Adopt: the empty state names the filter that is on and offers to turn it off (the same chip action). |
| Agoda | iOS | No results found | [screen](https://mobbin.com/screens/92c8ae6d-a108-44a7-b5e2-bb6abf59e677) | "No results found", one line and a "Clear all filters" outline pill. The filter bar stays. | Adopt. |
| Vrbo | iOS | End of results | [screen](https://mobbin.com/screens/e81c55eb-fd17-4a4c-9541-c649f264fcfd) | "We don't have any more available properties for your search" and a "Change dates" pill after the last card. | Adopt: an end-of-list line with a change-search action. |
| Viator | iOS | Bookings empty | [screen](https://mobbin.com/screens/590af5b0-7f3f-4fc4-bfda-9b6d2ca950fe) | An icon circle, "No trips booked... yet!" and a primary action. | Adopt the structure (icon disc, line, one action). Avoid the whimsy and keep DJL's copy. |
| IHG Hotels and Rewards | iOS | No upcoming stays | [screen](https://mobbin.com/screens/cb16b01a-d986-465b-a3a6-b32ebfa943ef) | An empty Stays tab with "Find your next destination". | Same as Viator. Upcoming and past split is a trips-cluster decision. |
| Whering (structure only) | iOS | Error loading content | [screen](https://mobbin.com/screens/a51e3129-3023-4ec3-92ee-0e7643a7bd08) | An in-place one-line error and Retry. The header context stays. | Adopt: in-place errors. |
| Trainline | iOS | Error sheet | [screen](https://mobbin.com/screens/9ee5ddc8-c92d-4bd6-8db4-0d3e72f7c367) | A "Something's off track" sheet with Retry over the trip context. | Avoid: pun copy and a sheet for a load error. Keep the context visible inline. |
| Freenow (structure only) | iOS | Something went wrong | [screen](https://mobbin.com/screens/d156add0-4181-489a-8fb7-3afa0b008e96) | A generic sad-phone illustration and Try again. | Avoid. |
| Vipps (structure only) | iOS | Too many attempts | [screen](https://mobbin.com/screens/893a9846-5bae-4cc0-bc2c-76a9fff210f1) | The input is disabled with "try again in 5 minutes" directly under it. | Adopt: the wait sits right under the blocked control. |
| Gojek (structure only) | iOS | Countdown ring | [screen](https://mobbin.com/screens/79da73f8-d10b-4eb0-9cb0-a3e791e8ecf7) | A small draining ring with "00:32" beside the field, plus an amber notice. | Adopt a quiet visual drain inside the disabled action. It is excluded from semantics and static under reduced motion. |
| inDrive (structure only) | iOS | Error sheet with wait | [screen](https://mobbin.com/screens/526d48f8-1870-4d58-8939-e73b3da923b7) | A bottom sheet with "Try again in 30 seconds" and OK. | Avoid: a modal for a wait. |
| Cash App (structure only) | iOS | Request code wait | [screen](https://mobbin.com/screens/33237549-c8b3-4c3a-8a1a-ae0c0e350ad7) | "You can request another code in 45 seconds" above the disabled pinned buttons. | Adopt: the wait line sits with the pinned action. |
| Instacart (structure only) | iOS | Saved toast | [screen](https://mobbin.com/screens/bc478762-103f-4e2c-ab1a-b8d2e60ec3a7) | A dark bottom toast with a check, "Saved account information", after leaving the editor. | Adopt: an Ink toast for transient success only. |
| Waymo (structure only) | iOS | Top toast | [screen](https://mobbin.com/screens/3a12475f-c199-4bf2-9bf7-ffe70002aa5f) | A top floating pill, "Number updated successfully". | Considered and not chosen. DJL toasts sit at the bottom above the tab bar, matching Android snackbars and thumb reach. |
| CLEAR (structure only) | iOS | Inline confirmation | [screen](https://mobbin.com/screens/9b38f849-399a-4146-ad83-3ea9e0e33e75) | A mint confirmation in the page bottom: "Your email has been updated". | Adopt the Success tone for confirmations that stay on the page. |
| Booking.com | iOS | Car awaiting confirmation | [screen](https://mobbin.com/screens/29c34de2-3a02-457c-a941-82e4beceda01) | "Awaiting confirmation / We're working on it" with a step list (got your booking, done; confirming with supplier, in progress) and one explanation line. | Adopt: pending statuses as steps that update in place. |
| Klook | iOS | Processing your booking | [screen](https://mobbin.com/screens/d09dcd97-c918-47f6-8de0-78be9e578c84) | An amber "Processing your booking" headline and a line-level "Processing booking..." status. | Adopt: the Warning tone for pending (as `DESIGN.md` specifies). |
| Tripadvisor | iOS | Checkout section loading | [screen](https://mobbin.com/screens/530e67a1-de23-4dc5-9b35-c40b3a907bfe) | Price and payment sections are replaced by "Loading prices...", with a spinner in the button. | Avoid: blanking money sections during a state change (DJL keeps price and status in the same reading order). |
| Trainline | iOS | Booking spinner | [screen](https://mobbin.com/screens/413b49ad-f99c-4a4e-9cbc-7002958cc2e0) | A full-screen spinner with "Booking your ticket to...". | Avoid: full-screen spinners that remove context. |
| Singapore Airlines | iOS | Flight status (flow) | [flow](https://mobbin.com/flows/14ad4343-2f8b-4aa7-ad3e-d260a7171369) | The status card shows "Last updated 12:45, 8 Feb 2024" under the status. | Adopt: a freshness stamp next to Refresh status, from the client's last successful fetch. |
| American Airlines | iOS | Flight status search (flow) | [flow](https://mobbin.com/flows/038f59a6-f4d9-468a-a68f-95c65f54e77d) | "Updated now" above the result. A no-match result is a modal alert. | Adopt: the freshness line. Avoid: a modal for an empty result. |
| Booking.com | iOS | Searching flights (flow) | [flow](https://mobbin.com/flows/575173b6-37cd-4c35-93f1-022afb4c1ddd) | An inline amber "Important travel update" banner sits in the page flow, not as an overlay. | Adopt: inline Warning banners for informational notices. |
| Notion (structure only) | iOS | Adding a passkey (flow) | [flow](https://mobbin.com/flows/6758e285-ee03-4474-a332-33c64c409598) | A settings row ("Passkeys: Sign in with on-device biometric authentication", Add passkey), then an explainer, then the active passkey listed with "Set up 8 seconds ago". | Adopt: a Passkeys row in Security, hidden until the API supports traveler passkeys. |
| Binance (structure only) | iOS | Adding a passkey (flow) | [flow](https://mobbin.com/flows/068df5a8-fb52-489e-b725-cb4fa84152a5) | A security page with an "Account At Risk" nag and a "Recommended" tag. | Avoid: fear copy and nags. |

## Patterns across the references

1. **Browse first, account later.** The strong travel apps never gate browsing (Viator, Agoda, Booking.com, Marriott, Skyscanner, Expedia). Sign-in is raised where it is needed (Account, Trips, checkout). American Airlines' launch gate is the outlier.
2. **One account tab, two states.** The tab keeps its label and its structure. Signed out, the identity header becomes one statement, an Ink primary and a create-account link. Groups that work without an account (Help, About) stay (Booking.com, Agoda, Marriott, Kraken).
3. **Grouped inset lists for the account home.** Every row says what it is for. Sign out is the last, separate group, in a danger tone, with a native confirmation (Navan).
4. **Errors stay next to their cause.** Field errors sit under the field (Navan) and form errors sit above the primary action (Kraken). Modals and system alerts for recoverable errors read as low quality (Singapore Airlines, LARQ, Binance, Meta Quest).
5. **Waits are text under the disabled action** (Expedia, Cash App, Vipps), optionally with a quiet visual drain (Gojek). They are never a sheet (inDrive).
6. **Re-auth keeps context.** A sheet over the task asks only for what is missing (Messenger, Starling), instead of resetting the app.
7. **States replace only the failing region.** Search, filters and headers stay (Fresha, Agoda, Whering). Full-screen illustrated error or offline pages read as generic (Freenow, CHOPT).
8. **Empty states name the next action for the situation** (Airbnb's per-filter removal, Agoda's clear filters, Vrbo's change dates), not mascots or jokes.
9. **Skeletons mirror the real layout** (Airbnb) and carry no invented claims (Vrbo).
10. **Toasts are only for transient success after a user action** (Instacart). Money and booking outcomes are in-page status with steps and freshness (Booking.com, Klook, Singapore Airlines).
11. **Saved traveler details follow purpose, read view, edit and done**, masked at rest (Klook) with a dashed empty slot (Skyscanner).
12. **Help starts from the booking** (Urban Company, Trip.com, BlaBlaCar). This matches DJL web's `/support` ("Help with an existing booking starts from the trip itself.").

## Per-screen decisions

Each section lists what the references do, then what DJL adopts and avoids. Strings in quotes under "Keep exactly" are parity-tested or test-located today and must not change.

### 1. First run and launch

- **References.** Expedia and Agoda: splash, then home, with no carousel and no gate. American Airlines: gate (avoid). Agoda: permission pre-prompt (avoid).
- **Adopt.** A native splash (iOS launch storyboard and Android 12 SplashScreen API) on Ink with the horizon mark (lemon half-sun on a white horizon line). It is held only while `TravelerSession.restore()` reads secure storage, then lands on Explore. No onboarding carousel, no account gate, no permission prompt. The first account moment is the signed-out Account or My Trips tab, or checkout.
- **Avoid.** Value-prop carousels, mascots, and "Continue as guest" wording (DJL browsing never needs an account).
- **Keep exactly.** The semantics label "Restoring session" is kept as a hidden status while restore runs, if the splash ends before restore. `ConfigurationErrorApp` keeps its message as a polite live region.

### 2. Signed-out Account tab (and the My Trips sign-in gate)

- **References.** Booking.com, Agoda, Marriott and Kraken: one statement, an Ink primary, create account as a text link, and Help and About still listed. Skyscanner tiles (avoid).
- **Adopt.** The large title "Account", then a compact invitation block on paper: one line of lead copy (the existing "Sign in to book, see your trips and manage cancellations."), an Ink pill "Sign in" and a text button "Create account". Both raise the auth sheet in that mode. Below that, inset groups that work signed out: Help (section 9) and About (terms, privacy, app version). The My Trips tab signed out shows the same invitation block (title "My Trips"), not the full form. The tab label never changes.
- **Avoid.** Embedding the full form in two tabs (today's state), illustrations, and renaming the tab.
- **Behaviour.** Unchanged: signing in from either tab opens the same session. Test impact is flagged in open issue 5.

### 3. Sign-in sheet (email and password)

- **References.** Viator and Trainline (sheet with close), Trip.com (pinned primary), Kraken (spinner in button, form error above action), Navan (inline field error).
- **Adopt.**
  - iOS: a large-detent sheet with a grabber and a Close button (44 pt). Android: an M3 full-screen dialog with a close icon in the top app bar and predictive Back.
  - Title in Geist 800 (about 30 pt, -0.04em), then the lead line. The mode switch is a two-pill segmented control on a Muted tray with a white sliding pill (the mobile rule in `DESIGN.md`), not lemon. The selected state uses weight and the white pill.
  - Labels sit above the fields (14/600). Fields are 52 pt / 56 dp tall with a 14 px radius and a Control Border stroke. Focus is a 2 px Ink outline. Errors get a red ring, the label turns Danger, and the message under the field has an alert icon. It rises 4 px in about 300 ms, and only fades under reduced motion.
  - The password eye toggle is a 44 pt / 48 dp target.
  - The primary Ink pill is pinned to the bottom safe area and rides above the keyboard. Busy state: the label changes and a small progress ring appears inside the pill (no HUD).
  - A form-level server error (for example "Check your email and password, then try again.") sits in an Error-surface card directly above the primary action and gets focus. Field-mapped server errors go under their field (existing `showServer` mapping).
  - Dev builds only: test travelers move into a collapsed "Test travelers" disclosure at the very bottom with a dashed border, so they never read as social sign-in. Release builds never show it (unchanged).
- **Avoid.** Modals and alerts for credential errors, a stock `SegmentedButton`, floating labels, "Forgot password?" (there is no endpoint, open issue 3), and social buttons (none exist).
- **Keep exactly.** Headings "Sign in" and "Create your account". Leads "Sign in to book, see your trips and manage cancellations." and "Keep your bookings, receipts and cancellations together.". Segments "Sign in" and "Create account". Labels "Email" and "Password". Buttons "Sign in with email", "Create account", and busy "Signing in" / "Creating account". Tooltips "Show password" and "Hide password". Every `FieldMessages` sign-in and password string (for example "Enter the email address you signed up with.", "Enter your password.", "Enter an email address like name@example.com."), and trusted server messages such as "An account already uses this email. Sign in instead.". Autofill hints (username or email, password or newPassword), `TextInput.finishAutofillContext()` only on success, the password cleared after every attempt, and focus moving to the first invalid field.

### 4. Create account (same sheet, create mode)

- **References.** Trainline: live password checklist. Expedia: no extra steps.
- **Adopt.** The same sheet in create mode. The helper "At least 15 characters. A short phrase of unrelated words works well." stays as text. Add a purely visual 15-segment hairline meter under the password that fills Ink as characters are typed (excluded from semantics, static under reduced motion). The spoken and visible rule stays the existing message "Use at least 15 characters: N more to go.". On success the sheet closes, and the invitation block becomes the signed-in Account.
- **Avoid.** Strength labels ("weak" or "strong"), rule checklists that differ from the API's rules, and name or marketing steps (the contract has no such fields).

### 5. Passkey-ready

- **References.** Notion (a Passkeys row in settings, then an explainer, then a listed passkey). Binance (nag, avoid).
- **Adopt.** Reserve two slots and render neither today. (a) In the sign-in sheet, a "Sign in with a passkey" secondary pill above the email fields, shown only when the build has traveler passkeys enabled. (b) In Account, Security, a "Passkeys" row with a purpose line. The contract has `/v1/session/challenge`, `/v1/session/enroll` and `Assertion`, but `POST /v1/session` documents passkey assertions for staff only, so traveler passkeys need a contract change first (open issue 2).
- **Avoid.** Showing a disabled passkey button, and "Recommended" or "at risk" nags.

### 6. Too many attempts and the Retry-After wait (sign-in and every form)

- **References.** Expedia, Cash App and Vipps (wait text under the blocked action). Gojek (quiet visual drain). inDrive (sheet, avoid).
- **Adopt.** The primary pill stays in place, disabled (Muted fill, secondary text). Its inner track drains left to right over the wait (visual only, excluded from semantics, no drain under reduced motion). The countdown text sits directly under the pill in secondary text with tabular figures, not in a boxed notice. The server message (for example "Too many attempts. Wait 15 minutes, then try again.") stays in the form-level error card above the action.
- **Keep exactly.** "Try again in N seconds." / "Try again in N minutes." (rounding up), the fixed live-region label "Retry paused" with the countdown as its value, announced once. The wall-clock cap in `RetryGate`. The control stays disabled until zero.

### 7. Session ended and re-auth

- **References.** Messenger and Starling (re-auth sheet over the task). Chipotle (say what happened, then sign in or browse). Binance and Meta Quest (modal, avoid).
- **Adopt (outside checkout, decision 15).** The app pops to root as today and raises the sign-in sheet with a session-ended notice at its top. The notice is neutral Ink on Muted with a lock-clock icon, because this is not the traveler's error, so it is not red. Focus goes to the notice. Closing the sheet leaves the traveler signed out on Explore with the Account tab in its signed-out state, never a silent return to a populated screen.
- **Adopt (checkout, decision 15).** The checkout stays on screen (order identity and total visible behind), and the same sheet rises over it at medium detent with the notice. On success the sheet closes and checkout continues as today. Fields entered for the ended account are already cleared (unchanged).
- **Avoid.** Alerts, error codes, and prefilled email (DJL stores no email; platform autofill offers it).
- **Keep exactly.** "Your session ended. Sign in again." as a polite live region. "Sign in with email" visible on the re-auth surface. No "Pay USD ..." while signed out.

### 8. Account home (signed in)

- **References.** Agoda, Booking.com, Marriott, Viator and Skyscanner (grouped lists, sign out last), Trip.com (purpose lines), Navan (confirm sign-out).
- **Adopt.** The large title "Account" collapses to inline on scroll (iOS). The identity row is an Ink disc with the account glyph (or initials from saved traveler details when they exist, open issue 9) and "Signed in with email". Then inset grouped lists (20 px radius white cards on a Muted ground, hairline separators, 56 pt rows, trailing chevron, secondary-text purpose lines):
  - **Traveler details**: "Saved traveler details", value "Saved" or "Not saved" in tabular secondary text, opens section 10.
  - **Help**: "Help with a booking", opens section 9.
  - **Security**: "Sign-in method: Email and password" (a static fact), plus the future Passkeys slot.
  - **About**: Terms, Privacy, app version and build (and "Local demo" moved here from the app bar in dev builds).
  - **Sign out**: its own group, one centered row in Error text. A tap opens a native confirmation (iOS action sheet with a destructive "Sign out" and Cancel; Android M3 dialog). It is busy while `signOut()` runs, then the tab flips in place to the signed-out state (section 2) with focus on its title.
- **Avoid.** Sign out near the top (today), tile grids, loyalty or promo cards, the email in the header, and uppercase group heads.
- **Keep exactly.** "Account", "Signed in with email", "Sign out". Signing out still clears local private state even when the API is unreachable, and every screen opened for the old account closes (generation key).

### 9. Help and support entry

- **References.** Urban Company and Trip.com (help starts from the booking), Viator (Support group to help), BlaBlaCar (help in the booking header).
- **Adopt.** Account, Help opens a Read-mode page titled "Travel support" with the lead "Help with an existing booking starts from the trip itself." and three rows taken from the web's `/support` topics: "Find a receipt", "Cancel a booking" and "Check a pending status", each with its web body line. Each row opens My Trips. The receipt keeps its "Booking help" toggle. The trips researcher should consider promoting it to a header action, as BlaBlaCar does.
- **Avoid.** Chat, call, email and help search (no channel or corpus exists in product data), and topic icons in tiles (use leading 20 px stroke icons in list rows).
- **Keep exactly.** The receipt's "Booking help" / "Hide booking help" and its notice text.

### 10. Saved traveler details

- **References.** Skyscanner (purpose line, dashed add slot, editor with travel-ID hint, Done), Navan (read then edit), Klook (masked at rest with an eye toggle), Expedia (section Edit), Instacart (toast after save).
- **Adopt.**
  - **Loading.** A two-row skeleton of the read card. The semantics status "Loading account" is kept.
  - **Load failed.** An inline Error notice with the server-derived message and an outlined "Retry loading details" pill under it, plus the Retry-After treatment from section 6.
  - **Not saved.** A purpose line (the existing consent sentence "Save these details for future checkouts" reads as the purpose), then a dashed Control Border slot with a plus glyph and "Add traveler details", which opens the editor.
  - **Saved.** A read card with rows "Traveler name" and "Contact email", values masked at rest (first letter plus bullets) with an eye toggle (44 pt) to reveal. Edit is a trailing text button.
  - **Editor.** iOS sheet or Android full-screen dialog. Fields are "Traveler name" (helper "As shown on the travel document") and "Contact email". The consent checkbox is a full-row 48 dp target with a 6 px radius box. "Save traveler details" is an Ink pill pinned to the bottom and enabled only with consent (unchanged). Server field errors show under their inputs.
  - **Remove.** "Remove saved details" is an Error-text button under the read card, with a native destructive confirmation.
  - **Feedback.** "Traveler details saved." and "Saved traveler details cleared." show as an Ink toast (section 15). The read card updates in place, so the toast is never the only record.
- **Avoid.** An always-open empty form (today), lemon success boxes, illustrations, and multiple traveler profiles (the contract has one).
- **Keep exactly.** Every `FieldMessages.saved*` string, the consent rule (save only when ticked), the API rule (a name and an email are both required), and the field-error mapping by `error.field`.

### 11. Loading skeletons (cross-cutting)

- **References.** Airbnb (mirrors layout), Vrbo (invented claim, avoid), Trainline and Tripadvisor (full-screen or blanked sections, avoid).
- **Adopt.** First loads of lists and detail regions (results, My Trips, receipt, saved details) use skeletons shaped like the final cards. Muted blocks on paper use the card radius (20 px, with photos at an 8 px inset and 12 px radius), two text bars at 60% and 40% width, and a price bar right-aligned. The shimmer is one soft highlight sweep at about 1.2 s, static under reduced motion. One polite status per region carries the existing label ("Loading trips", "Loading account"). Re-fetches never use skeletons. They keep content and show the existing "Updating results" treatment (decision 30).
- **Avoid.** Indeterminate bars as the only loading signal, centered spinners, and copy that claims counts.

### 12. Empty results and empty trips

- **References.** Agoda (clear filters), Airbnb (per-filter removal), Vrbo (end-of-list with change dates), Viator and IHG (icon disc, line, action).
- **Adopt.**
  - **Results with a filter on.** The list region shows a 48 px Muted disc with a stroke icon, the existing empty copy, and an outlined pill that toggles the active refundable filter off through the same chip code path. The chip row and search summary stay on screen and keep focus rules.
  - **Results with no filter.** A "Change search" pill that scrolls to and focuses the first search field.
  - **End of list.** A hairline, one secondary line and the same change-search pill.
  - **Empty My Trips.** Keep "No bookings yet. Search Hotels, Flights or Cars to plan a trip." as static text (not a live region), plus one Ink pill that opens Explore.
- **Avoid.** Modal alerts for no results (American Airlines), mascots, "yet!" whimsy, and dashed boxes around result empties (DJL keeps dashed borders for "add" slots).
- **Keep exactly.** Every existing empty-state string and the filter re-search rules (results kept, chip reverts on failure, Retry without moving the chip).

### 13. Offline and no network

- **References.** Fresha (region-only state with chips kept), AllTrails (thin strip, conditional), Qantas (codes and duplicate snackbar, avoid), CHOPT (full-screen, avoid).
- **Adopt.** DJL detects offline per request (`TravelFailure('offline')`), so the state appears where the request failed. A Warning-tone inline notice (`DESIGN.md`: "the offline notice" uses Warning) with a wifi-off stroke icon and "Connection interrupted. Check your connection and try again.", and a Retry pill attached under it inside the same card. Previous content stays visible (decision 30). In checkout, the purchase stays uncertain and keeps its key (unchanged). A global top strip appears only if a connectivity signal is added later (open issue 7).
- **Avoid.** Full-screen offline pages, error codes, and repeating the message in a snackbar.

### 14. Server error and uncertain outcome

- **References.** Whering (in-place error with Retry), Trainline sheet and Freenow illustration (avoid), Tripadvisor (blanked money, avoid).
- **Adopt.** An Error-surface inline card in the failing region with an alert icon, the mapped message, and the Retry pill inside the card (not a detached text button, as today). For an uncertain purchase, the pending line is in Warning tone ("Payment confirmation is pending. Retry to check the same purchase.") and "Retry same purchase" is the single Ink primary. Money lines and order identity never blank out during state changes. The conflict terminal state keeps exactly "Check My Trips" and "Back to results" (decision 24 and 29).
- **Avoid.** Generic illustrations, sheets for load errors, and two stacked boxes for one situation (today's checkout).
- **Keep exactly.** All `messageForCode` strings, `genericFailureMessage`, single-flight checkout, the purchase-key rules (keep while uncertain, release on IDEMPOTENCY_CONFLICT or QUOTE_USED), and the 4xx-means-no-Retry rule for filter re-search.

### 15. Toasts versus inline banners (rule)

- **References.** Instacart (bottom toast after save), CLEAR (inline success), Booking.com (inline amber info), Waymo (top toast, not chosen).

| Situation | Surface | Tone |
|---|---|---|
| Client or server validation for one field | Inline under the field | Error |
| Form-level refusal (wrong credentials, rate limit) | Card above the primary action, focused | Error |
| Region failed to load, offline, server error | Inline card in that region with Retry inside | Error, or Warning for offline |
| Pending outcomes (payment pending, refund pending) | In-page status row with steps | Warning |
| Session ended | Notice at the top of the re-auth sheet | Neutral Ink on Muted |
| Transient success of a user action whose result is visible in place ("Traveler details saved.", "Saved traveler details cleared.") | Toast: an Ink capsule with a white check above the tab bar (iOS) or an M3 snackbar in Ink (Android), 4 s, polite live region, swipe to dismiss, fade only under reduced motion | Ink |
| Destructive confirmation (sign out, remove saved details) | iOS action sheet or Android dialog | Destructive |

  Never toast an error, a booking result, a refund or anything involving money. Never use Lemon for status (the receipt's "Refund settled" box moves to Success).

### 16. Live status updates

- **References.** Booking.com (steps that update in place), Klook (amber processing), Singapore Airlines and American Airlines (freshness stamp).
- **Adopt.** A status row component: label, then a status pill (Success for confirmed, settled and refunded; Warning for pending; Error for declined or failed; Muted for cancelled and anything else, the staff status-pill mapping in `DESIGN.md`), with the label always as text. Pending money flows show a short step list (for example "Refund requested", then "Refund pending", then "Refund settled") with the current step marked, and only steps the API state supports. The "Refresh status" outline pill sits beside an "Updated HH:MM" stamp taken from the client's last successful fetch, in tabular figures and the trip's place-time rule. The status text lives in **one persistent polite live region element** whose content changes, so it is announced (decision 10 pattern).
- **Avoid.** Lemon status boxes, full-screen spinners, and inventing ETAs ("within an hour").

### 17. Secure storage unavailable and configuration error

- **Adopt.** A centered card (max 520 pt) on paper with a 48 px Error-surface disc and alert icon, and the exact message. No Retry where the app offers none. "Secure account storage is unavailable.", "Sign in to restore your account." and "Secure storage is unavailable. Close the app and try again." stay word for word.

## Android translation

The references are iOS. This is how each decision maps to Material 3.

| iOS decision | Android (M3) equivalent |
|---|---|
| Auth sheet with grabber and Close | Full-screen dialog with close icon and title in the top app bar. Predictive Back closes it (with a confirmation only if fields are dirty and a request is not in flight). |
| Large title collapsing on scroll | `LargeTopAppBar` collapsing to small |
| Inset grouped lists | M3 list items inside 20 px surface-container cards, with 8 dp between groups |
| Sign-out action sheet | M3 alert dialog with "Sign out" as the confirming text button in the Error colour |
| Ink toast capsule | M3 `SnackBar` themed Ink on white text, floating above the navigation bar |
| Draining disabled pill for a wait | Same visual, and `Semantics(liveRegion)` maps to an accessibility live region (polite) |
| 44 pt targets | 48 dp targets with at least 8 dp between them |
| Splash on Ink with the mark | Android 12 SplashScreen API (icon on Ink background) |
| Platform autofill | Android Autofill service hints (`AutofillHints.username`, `.password`, `.newPassword`) |

## Behaviour that must survive (cluster checklist)

- Decision 15: session end goes to sign-in with "Your session ended. Sign in again.". Checkout keeps its page and signs in there. Other screens close first.
- Decision 40: every validation string in `FieldMessages` is parity-tested with web and the API. No rewording.
- Retry-After: `RetryGate` rounding, wall-clock cap, fixed "Retry paused" label, controls disabled until zero.
- Password handling: never stored, cleared after each attempt, autofill context committed only on success.
- `accountLabel` never shows an email.
- Purchase-key rules, single-flight checkout and the terminal conflict state are unchanged (decisions 20, 23, 24 and 29).
- Filter re-search (decision 30): results, count, chip and focus are kept, the chip reverts on failure, Retry does not move the chip, and 4xx gives no Retry.
- Live regions are polite. Focus is retained or moved to the first invalid field or the new message.
- Text scaling to 200% without clipping (pinned actions become in-flow when the keyboard plus large text would cover the form), 44 pt / 48 dp targets, AA contrast (Ink on Lemon and white on Ink only), and reduced motion (no drains, sweeps or rises; fades only).

## Open issues

1. Mobbin MCP offers iOS and web only. There are no Android Mobbin references, and the Android decisions are translations (table above).
2. Traveler passkeys are not in the contract for travelers (the passkey assertion on `POST /v1/session` is documented for staff). The slots are reserved and hidden. This needs a contract and PM decision before any passkey UI ships.
3. There is no password-reset endpoint, so no "Forgot password?" link. Every reference has one, and travelers will look for it. This needs a PM decision.
4. There is no traveler support channel (phone, chat or email) in product data. Help routes to trips and booking-help text only.
5. Moving the inline sign-in form out of the Account and My Trips tabs into a sheet adds one tap. Widget tests that tap "Sign in with email" directly on a tab need a "Sign in" tap first. This is a presentation change, flagged for the build and QA owners.
6. Saved details become read then edit, which changes widget-test paths in the same way.
7. A global offline strip needs a connectivity signal, which is a new dependency. This is a PM call. The default is per-request states only.
8. Masking saved name and email at rest, with reveal, is a privacy improvement over today's open fields. It needs PM confirmation.
9. An initials avatar from saved details (the web shows an Ink initials avatar) versus a glyph only. This needs a PM call.
10. Sign-out confirmation is a new step (Agoda and Booking.com do not confirm, Navan does). The recommendation is to keep it, because sign-out drops the in-memory pending purchase for that account.
11. Terms and Privacy exist only as web pages. Linking from About needs an in-app browser decision.
12. `Notice` positive uses Lemon (breaks the One Lemon Rule) and every `Notice` is a live region. Both change in the redesign: Success tone, and live regions only for content that changes. This crosses into the trips and receipt cluster.
13. Geist is not bundled in `apps/mobile`. The font owner must add the converted TTFs before any comp is judged.

## Searches run

All on Mobbin, platform `ios`.

1. `search_flows` "travel booking app sign up with email and password"
2. `search_flows` "logging in with a passkey"
3. `search_screens` (deep) "travel app login screen with incorrect password error"
4. `search_screens` (deep) "session expired message asking to log in again"
5. `search_screens` (standard) "travel booking app profile tab"
6. `search_flows` "travel app logging out from account"
7. `search_flows` "editing saved traveler details in travel app"
8. `search_flows` "getting help with a booking in travel app"
9. `search_screens` (deep) "travel app no internet connection state"
10. `search_screens` (deep) "hotel search results loading with skeleton placeholders", plus a second pull with exclusions
11. `search_flows` "searching for flights with loading state"
12. `search_screens` (deep) "hotel search with no results found"
13. `search_screens` (deep) "too many attempts error with countdown before trying again"
14. `search_screens` (deep) "profile details saved confirmation toast"
15. `search_screens` (deep) "travel booking with pending confirmation status"
16. `search_flows` "travel app first launch onboarding"
17. `search_flows` "signing in during hotel booking checkout"
18. `search_screens` (deep) "travel app error loading page with retry button"
