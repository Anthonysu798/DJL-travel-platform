import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart' show TravelProfile;
import 'package:flutter/material.dart';

import 'app/travel_app.dart' show TravelApp;
import 'core/app_config.dart';
import 'core/app_services.dart';
import 'core/feedback.dart';
import 'core/i18n.dart';
import 'core/install_check.dart';
import 'core/travel_api.dart';
import 'core/travel_diagnostics.dart';
import 'core/traveler_session.dart';
import 'features/account/launch.dart';
import 'features/account/presentation/pages/configuration_error_app.dart';
import 'features/checkout/data/card_payments.dart';

/// Both standalone entry points share installation and session handling.
/// Payment composition is selected by the entry point before startup.
void launchTravel(CardPayments Function(TravelApi) paymentFactory) {
  WidgetsFlutterBinding.ensureInitialized();
  installTravelDiagnostics();
  registerBundledLicenses();
  final AppConfig config;
  try {
    config = AppConfig.fromEnvironment();
  } on ApiEndpointError catch (problem) {
    // Fail closed: a release build without an HTTPS DJL_API_URL never sends
    // a request. The message does not repeat the configured address.
    runApp(ConfigurationErrorApp(message: problem.message));
    return;
  }
  // The first-run check runs before any secure-storage read: the session's
  // restore and the recent searches wait for it, and it clears every key the
  // app owns after a fresh install (PM decision 132 (1)). The first frame
  // does not wait for it.
  final installCheck = InstallCheck.forPlatform();
  unawaited(installCheck?.done);
  final session = TravelerSession(
    TravelApi(
      origin: config.apiOrigin,
      requiredProfile: internalMockBuild
          ? TravelProfile.mock
          : providerSandbox
          ? TravelProfile.sandbox
          : null,
    ),
    installCheck: installCheck,
  );
  unawaited(restoreLanguage());
  unawaited(TravelFeedback.restore());
  runApp(
    TravelApp(
      services: AppServices.live(
        session,
        enableDiscovery: const bool.fromEnvironment('DJL_PLATFORM_ENABLED'),
        showDemoProfiles: config.showDemoProfiles,
        showEnvironmentBadge: config.showEnvironmentBadge,
        cardPayments: paymentFactory(session.api),
      ),
    ),
  );
  unawaited(session.restore());
}
