# Internal booking help

This is a servicing change for RC-24H.H17. The release plan freezes visual redesign. Keep the established Geist type scale, Ink on Paper, traveler yellow for the primary action and the existing Hugeicons. Support should answer the question a traveler has while looking at a booking, even when a support service is unavailable.

## Interaction references

On December 14, 2026 Toronto time I reviewed two Mobbin searches and the interaction sequences shown in them.

- [Trip.com, Customer support, iOS](https://mobbin.com/flows/b0e60342-a837-4b4a-819b-7d2ee8eee9f3?tab=screens). Screen one opens support from Account. Screen two puts questions below the booking they concern. Screen three separates service topics from live contact channels. In DJL the receipt gives a relevant answer immediately and Profile shows all six topics. The signed-out guide does not fetch private bookings.
- [Expedia, Help and feedback, web](https://mobbin.com/flows/f9e93aa1-6bac-4cfd-8255-7045564742f8?tab=screens). Screen one places help in account navigation, screen two offers the help center as a direct destination. DJL uses a direct link on the receipt and the existing account and navigation routes. The help page is readable without a chatbot, new login or third-party script.

No reference artwork was copied. The internal demo has no staffed inbox, telephone number, approved live chat or verified airline links. No channel, case number, timing estimate or boarding pass is implied. The local answers refer to the actual My Trips, Refresh status and Review cancellation actions. Only the existing authenticated workflows can update a booking.

## Controls and review

Mobile uses the existing inset list, text scaling and Back behavior. Web uses native disclosure controls with visible keyboard focus, the existing booking-help icons and one link to My Trips. The receipt keeps its own status, currency, reference and refund facts. A question never starts a mutation. Recheck all translations, reduced motion, 320-pixel reflow, access from both profile and trip, and denial from another account.
