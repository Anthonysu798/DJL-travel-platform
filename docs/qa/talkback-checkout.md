# Android TalkBack checkout dispatch

## Method

The test used API 36 emulator 5582 and the device's preinstalled Google TalkBack. It ran only on the disposable emulator with a synthetic traveler and a mock payment. No real contact details were entered. A temporary Android `TextToSpeechService` declared no permissions. It compared each `SynthesisRequest.getCallerUid()` with the installation UID of `com.google.android.marvin.talkback`. Only matching calls reached the in-memory phrase matcher. Its log contained constant category names and no utterance payload. The service acknowledged synthesis with silent PCM. This verifies actual TalkBack utterance dispatch. Acoustic playback and quality remain untested. [Android TextToSpeechService](https://developer.android.com/reference/android/speech/tts/TextToSpeechService) · [Android SynthesisRequest](https://developer.android.com/reference/android/speech/tts/SynthesisRequest)

Chrome on this emulator opens its first-run Terms of Service screen before exposing a browser tab. The test left that prompt untouched. The web portion used a separate temporary, local-only Android System WebView host. That host allowed the synthetic website's local origins and blocked external loads. The network permission belonged to the WebView host. The speech sink declared none.

## Native Flutter checkout

On 4 December 2026, the reviewer opened a real refundable hotel quote as synthetic Traveler B, left both contact fields blank, and selected the declined test payment. After TalkBack was enabled, touch exploration and TalkBack keyboard navigation moved between the contact controls. The service classified `CONTACT_EMAIL_CONTROL` and `TRAVELER_NAME_CONTROL` after verifying the TalkBack caller. The running app showed the real decline, reset the payment choice, and offered a retry. The probe classified `PAYMENT_DECLINED` and `RETRY_GUIDANCE` together on the resulting TalkBack utterance.

- [Native contact focus and software keyboard](screenshots/android/CU10/talkback-contact-focus.png)
- [Native decline and retry guidance](screenshots/android/CU10/talkback-native-decline.png)

## Mobile web in Android System WebView

The same operating-system TalkBack service traversed the real traveler checkout at `http://10.0.2.2:3000` in Android System WebView at 412 CSS px. The contact fields stayed blank. Touch exploration and keyboard navigation produced `TRAVELER_NAME_CONTROL` and `CONTACT_EMAIL_CONTROL`. The WebView test then submitted a synthetic decline from the rendered form. The booking request returned HTTP 402. The visible alert gained TalkBack focus under the payment control, and the probe classified `PAYMENT_DECLINED` and `RETRY_GUIDANCE`.

The first WebView attempt received a successful HTTP 201 quote and displayed a generic failure. On that emulator HTTP origin, `crypto.randomUUID` was unavailable while `crypto.getRandomValues` worked. Checkout now draws 128 random bits through `getRandomValues` for each new idempotency key. The same origin on rebuilt traveler web `39cfb05004d154d8` rendered the HTTP 201 quote and passed the HTTP 402 decline with `randomUUID` still unavailable. Only the local traveler web process was rebuilt and restarted.

- [WebView traveler name focus](screenshots/mobile_web/CU10/talkback-webview-name-focus.png)
- [WebView contact email focus](screenshots/mobile_web/CU10/talkback-webview-email-focus.png)
- [WebView decline receives TalkBack focus](screenshots/mobile_web/CU10/talkback-webview-decline.png)
- [Time-stamped, allowlisted categories and HTTP results](talkback-checkout-events.json)

## Cleanup

The saved accessibility and default speech-engine settings matched exactly after restoration. Both temporary Android packages and their local debugger forwards were removed, and the native app returned to the foreground. No action was taken on emulator 5580 or any host accessibility setting.

## Final Android APK repeat

The installed base APK on emulator 5582 matched SHA-256 `8bf8af2466c2887df01933011ec848bf583365746b8a2661f5b064061ae2e474`. On this build, the same no-permission sink verified the TalkBack caller and classified decline and retry guidance from a single utterance after the native mock payment. The checkout showed the decline with the payment selector reset. [Final Android decline](screenshots/android/CU10/talkback-final-apk-decline.png) · [Final repeat categories](talkback-checkout-events.json)

The same checkout then accepted one approved synthetic retry and displayed Booking confirmed at USD 316.00. The receipt reference went to the independent reviewer in a protected local file and is omitted from shared evidence. Emulator accessibility and speech settings were restored exactly after the repeat. The temporary sink was removed and the final APK remains installed.
