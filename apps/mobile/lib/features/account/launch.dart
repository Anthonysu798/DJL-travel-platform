/// What the app sets up before its first frame that the traveler can see
/// later: the bundled font's licence and the build's version (mobile.md 6.1
/// and 6.14, PM decision 67).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// The SIL Open Font License that travels with the bundled Geist files.
const geistLicenseAsset = 'assets/fonts/OFL.txt';

/// Adds the Geist licence to the app's licence list (the platform's
/// "Licenses" page reads [LicenseRegistry]).
void registerBundledLicenses({AssetBundle? bundle}) {
  LicenseRegistry.addLicense(() async* {
    final text = await (bundle ?? rootBundle).loadString(geistLicenseAsset);
    yield LicenseEntryWithLineBreaks(const ['Geist'], text);
  });
}

/// The version shown in Account's About group, passed when the app is built
/// (`--dart-define=DJL_APP_VERSION=1.4.0`). Without it the row is hidden: the
/// app reads no package for it.
const appVersion = String.fromEnvironment('DJL_APP_VERSION');
