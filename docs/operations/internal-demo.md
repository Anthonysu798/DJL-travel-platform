# Install the internal DJL Travel demonstration

Use the build directory and checksum list from the [release decision](24-hour-release-plan.md). This package is for local testing with fictional travelers, prices and payments. There is no public URL or app store binary. **Do not enter real personal or payment data.** The sample Shop is a Flutter integration example. It is independent of any real Shop tenant or sign-in.

## Prepare the services

Use an Apple silicon Mac with Node 24.22 or later in the 24.x series, npm, Python 3.10+, PostgreSQL 16 tools and ImageMagick 7. Put `initdb`, `pg_ctl`, `psql`, `createdb`, `lsof` and `magick` on PATH. Run as an ordinary user. Install Xcode with an iOS simulator or the Android SDK with an ARM64 emulator for native testing. The prebuilt apps do not require building Flutter yourself.

Start in the downloaded build directory. Use one fresh extraction per build. These commands leave the existing checkout and its database alone.

```sh
shasum -a 256 -c SHA256SUMS
mkdir qa-run
tar -xzf source.tar.gz -C qa-run
cd qa-run/travel
python3 infra/local/demo.py prepare
python3 infra/local/demo.py start
python3 infra/local/demo.py check
```

If the exact npm packages are already cached, `python3 infra/local/demo.py prepare --offline` works without downloading packages. Preparation installs the locked dependencies and builds both sites. If interrupted before preparation finishes, extract into a new empty directory. A successful prepare is reusable.

The launcher reads the bundled `internal-demo.json` and compares the source to its fingerprint. It supplies a separate generated instance for the build. It initializes and seeds an isolated database, serves built web and staff applications and checks API readiness, the mock provider pair and enabled products. No external sandbox, provider credentials, payment callbacks or deployment are required. Keep the app closed if a check fails.

| Service | Address |
| --- | --- |
| Travel web | [Open Travel](http://127.0.0.1:3091) |
| Staff web | [Open Staff](http://localhost:3092/staff) |
| API for the browser and iOS Simulator | `http://127.0.0.1:4391` |
| API from inside Android Emulator | `http://10.0.2.2:4391` |
| Private database on the Mac | `127.0.0.1:55491` |

Use the exact browser host names above. A busy port is a reason to check for an existing run. Do not stop an unrelated process. The packaged apps expect port 4391. Neither website requires a development server or an API key.

The check command verifies the recorded process groups, working directories and loopback listeners before checking service health. If it cannot verify this extraction, confirm that you are in the same directory you used to start the demonstration. Do not copy runtime state between installations.

## Install on a dedicated test device

In another terminal, start in the original build directory containing `manifest.json`. Use a clean test simulator or emulator, with no pending purchase from another build. The two QA applications have separate package IDs. Neither replaces the regular DJL Travel application.

**Close both QA apps before changing builds.** Installing a new copy can leave an old process suspended with the previous server address. If reusing a dedicated simulator, resolve pending transactions against its original services, sign out and quit both QA apps from the app switcher. Confirm the installed version before starting the next run. Preserve the original database.

**iOS Simulator, ARM64**. Select the UDID of a booted test device.

```sh
xcrun simctl list devices booted
export SIMULATOR_ID='REPLACE_WITH_TEST_SIMULATOR_UDID'
for product in standalone shop; do
  mkdir -p "qa-run/$product"
  ditto -x -k "$product-ios-simulator-arm64.zip" "qa-run/$product"
  codesign --verify --deep --strict "qa-run/$product/Runner.app"
  xcrun simctl install "$SIMULATOR_ID" "qa-run/$product/Runner.app"
done
xcrun simctl launch "$SIMULATOR_ID" com.djltravel.qa.standalone
xcrun simctl openurl "$SIMULATOR_ID" 'djltravelqa://shop/travel/trips'
```

The last command tests the sample link and brings Shop to the foreground. Accept the simulator's Open prompt for Shop QA. To check the separate standalone flow first, use the last command after finishing that flow.

**Android Emulator, ARM64**. Put the SDK platform tools on PATH. Select a serial that begins with `emulator-`. Continue only when the boot check reports `1` and the ABI is `arm64-v8a`.

```sh
adb devices
export ANDROID_TEST_ID='REPLACE_WITH_TEST_EMULATOR_SERIAL'
adb -s "$ANDROID_TEST_ID" shell getprop sys.boot_completed
adb -s "$ANDROID_TEST_ID" shell getprop ro.product.cpu.abi
```

Wait for the launcher to finish loading. Install both packages on that same emulator.

```sh
adb -s "$ANDROID_TEST_ID" install -t standalone-android-arm64.apk
adb -s "$ANDROID_TEST_ID" install -t shop-android-arm64.apk
adb -s "$ANDROID_TEST_ID" shell am start -n com.djltravel.qa.standalone/com.djltravel.djl_travel.MainActivity
```

Wait for the yellow test label and the introduction or Home. A new debug install on a freshly booted emulator took about 12 seconds on one rehearsal. If Android reports a launch timeout, check the foreground app and give it time to finish. If it never opens, report the build and stop before starting a booking. To test the separate Shop link after the standalone journey, run

```sh
adb -s "$ANDROID_TEST_ID" shell am start -a android.intent.action.VIEW -d 'djltravelqa://shop/travel/trips' -p com.djltravel.qa.shop
```

The `-t` flag permits a test APK. The app labels are **Travel QA** and **Shop QA**. For the host retention check, open Shop normally, tap Basket once, enter Travel from a public row and return to Shop. The basket should still show one item. Only the sample owns the `djltravelqa` scheme.

Returning to a signed-in view after leaving the app, or reopening Travel from Shop, verifies the session again. After 15 minutes without input, the app covers the open account. Choose **Continue** to verify the session. If the local server is offline, restore it and choose **Try again**. **Continue as guest** hides the previous account and keeps any unresolved attempt available only to its verified owner. An expired session requires sign-in. Never start a second attempt to work around an unknown payment result.

## Make the first test booking

1. Confirm the mock and no-charge label. On Travel QA, complete or skip the introduction. In Shop QA select **Open /travel/home**. Sign in from Profile as **Traveler A** using the test profile button. Traveler B is the separate account for denial checks. For registration, use a unique address ending in `@example.invalid` and a fresh synthetic passphrase of at least 15 characters.
2. On Home select Flights, one way, Toronto Pearson (YYZ) to Vancouver (YVR), one traveler, and a valid future date. Search. Open a refundable fare and review the cabin, baggage, any overnight arrival, cancellation fee and local deadline.
3. Select **Review final quote**. Use only a fictional traveler name and any other required synthetic details. Choose the successful test payment. Read the current price and consent to that exact total. If a quote expires or changes, request and review a new quote. Submit once.
4. A pending or held reservation has no verified ticket yet. Refresh it from My Trips. For an issued test flight, open the receipt, check the price and reference controls, exit, reopen the same receipt and choose help. Review the refund topic in Profile as well. No real airline check-in, staffed ticket, telephone or payment action is connected.
5. Sign out, switch to B, and confirm that A's purchase, drafts, saves and notices are absent. Verify the same journey separately in each product. The signed-out state is independent between packages.

## Stop, resume or roll back

From the extracted `qa-run/travel` directory run `python3 infra/local/demo.py stop`. To resume, use `python3 infra/local/demo.py start` and `python3 infra/local/demo.py check`. A stop preserves local bookings. The instance is under `artifacts/local/instances/internal-<build number>/`. It contains private runtime material. Keep it on the test machine and out of screenshots or shared archives.

Ordinary restarts keep all existing sample bookings, including the example flight held for review. Its quote expires after 15 minutes. If testing release of a fresh hold, use a separate new extraction after stopping this one. Never reset an extraction that contains a pending operation.

If booking status is uncertain, keep that source directory, test device, secure store and database intact. Stop new attempts and reconcile the existing attempt and receipt through the same account. Never clear app data, reseed, reset a database or install a downgrade over an unresolved payment.

If a blocking fault appears, stop use, record the build and sanitized symptoms, and notify the assigned release lead through the authorized channel. Resume an earlier approved build only from its own matching extraction and clean test target, with all other instances using these ports stopped. If none is approved, hold the demonstration. No automatic downgrade or database rollback is performed.

For a real host, follow [the integration guide](../../SUPER_APP_INTEGRATION.md). Do not enable production identity, external payments, unsupported inventory or communication channels from this recipe.
