# DJL Travel · My trips

## Revised design prompt

Design the signed-out My trips page for a traveler opening their itinerary at the airport. The first glance should feel like the cover of a personal travel journal. The next tap should take them straight to their bookings.

Keep DJL’s black wordmark, warm gold details and simple white navigation. Art-direct four panoramic scenes for Paris, Vancouver, Tokyo and London. Compose each landmark on the right and leave natural shadow behind the heading on the left. On a phone, give the photograph its own space above the sign-in controls. Make Sign in the clearest action and return the traveler here after authentication. Keep Create account beside it where space permits.

Let people select a scene from a strip of photographs, swipe, or use the keyboard. Changing the destination should update the picture, city and matching flight search together. Keep the scene still until someone chooses another one. Use a quiet zoom and a small gold flight path to connect the scenes to DJL. Respect reduced motion.

Give booking help a recognizable object of its own, a leather document wallet with boarding passes and headphones. Make receipts, cancellations and refunds directly accessible. Preserve signed-in trips, calendars, status and payment behavior. Verify the experience across phone and desktop widths in English, French, Spanish, Simplified Chinese and Traditional Chinese.

## Artwork and interaction references

Five original AI-generated illustrations were created for this implementation on December 13, 2026. They depict destinations and travel accessories. They are not supplier inventory or evidence of a booking. The deployed files live in `apps/web/public/images/journal`. Each scene has 1983, 1000 and 260 pixel wide WebP variants. The wallet is a 576 pixel wide WebP with transparency.

The existing [web study](web.md) references [Klook’s date editing flow](https://mobbin.com/screens/4f4ee2cf-34af-4946-8118-8b0202357b29). The [mobile study](guest-discovery.md) includes [Booking.com’s empty trips screen](https://mobbin.com/screens/7a000076-59f5-4208-905d-46f897338966). The gallery keeps the current route visible when a traveler changes cities, and sign-in stays available without first interacting with the gallery. No reference artwork was imported.
