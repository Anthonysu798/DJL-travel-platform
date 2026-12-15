import 'dart:async';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart' show TravelProfile;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../core/app_config.dart';
import '../core/app_services.dart';
import '../core/install_check.dart';
import '../core/travel_api.dart';
import '../core/travel_assets.dart';
import '../core/travel_routes.dart';
import '../core/travel_storage.dart';
import '../core/traveler_session.dart';
import '../features/checkout/data/card_payments.dart';
import '../features/checkout/data/internal_payments.dart';
import 'travel_app.dart';

/// One host profile and backend per module instance. Give each profile a
/// distinct opaque [namespace] (never an email, user name, or credential).
/// Unmount the view before disposing the module or changing host accounts.
///
/// [identity] exchanges the host sign-in for a short-lived Travel bearer.
/// The current-session endpoint verifies the bearer before the view mounts.
/// A null result means guest. Omit the adapter for Travel-managed sign-in.
/// [payments] belongs to the host and is responsible for SDK configuration.
/// Without one checkout cannot collect payment. [media] should accept the
/// same package-qualified keys as rootBundle.
final class DjlTravelModule {
  DjlTravelModule({
    required Uri apiOrigin,
    required String namespace,
    Future<String?> Function()? identity,
    CardPayments? payments,
    FlutterSecureStorage? secureStorage,
    ValueNotifier<Locale?>? locale,
    AssetBundle? media,
    ValueChanged<Uri>? onNavigate,
    Stream<Uri>? notifications,
    ValueChanged<TravelEvent>? analytics,
    bool enableDiscovery = const bool.fromEnvironment('DJL_PLATFORM_ENABLED'),
    bool internalMock = false,
    this.showEnvironmentBadge = !kReleaseMode,
  }) : _routes = TravelRoutes(onNavigate: onNavigate, analytics: analytics),
       _ownLocale = locale == null,
       _locale = locale ?? ValueNotifier<Locale?>(null) {
    if (internalMock &&
        (!kDebugMode ||
            providerSandbox ||
            identity != null ||
            payments != null ||
            !showEnvironmentBadge)) {
      throw ArgumentError(
        'Internal mock testing requires isolated Travel credentials and payments.',
      );
    }
    if (!RegExp(r'^[A-Za-z0-9_-]{1,64}$').hasMatch(namespace)) {
      throw ArgumentError('Expected a short, opaque Travel namespace.');
    }
    if (apiOrigin.toString().isEmpty) throw const ApiEndpointError('missing');
    final origin = resolveApiOrigin(
      configured: apiOrigin.toString(),
      debug: kDebugMode,
      android: Platform.isAndroid,
    );
    final key = 'djl.travel.$namespace';
    final storage = TravelStorage(key, storage: secureStorage);
    final install = InstallCheck.forPlatform(storage: storage, namespace: key);
    _http = HttpClient();
    _session = TravelerSession(
      TravelApi(
        origin: origin,
        http: _http,
        requiredProfile: internalMock ? TravelProfile.mock : null,
      ),
      storage: storage,
      installCheck: install,
    );
    ready = _initialize(
      identity,
      internalMock ? InternalMockPayments(_session.api) : payments,
      key,
      media,
      enableDiscovery,
    );
    _notifications = notifications?.listen(open, onError: (Object _) {});
  }

  final bool showEnvironmentBadge;
  final TravelRoutes _routes;
  final ValueNotifier<Locale?> _locale;
  final bool _ownLocale;
  late final HttpClient _http;
  late final TravelerSession _session;
  late final Future<void> ready;
  AppServices? _services;
  StreamSubscription<Uri>? _notifications;
  bool _disposed = false;
  bool get signedIn => !_disposed && _session.alias != null;

  Future<void> _initialize(
    Future<String?> Function()? identity,
    CardPayments? payments,
    String namespace,
    AssetBundle? media,
    bool enableDiscovery,
  ) async {
    if (identity == null) {
      await _session.restore();
    } else {
      await _session.restoreFromHost(identity);
    }
    if (_disposed) return;
    _services = AppServices.live(
      _session,
      assets: TravelAssets(media ?? rootBundle),
      namespace: namespace,
      enableDiscovery: enableDiscovery,
      showDemoProfiles: _session.api.requiredProfile == TravelProfile.mock,
      cardPayments: payments ?? const UnavailableCardPayments(),
      showEnvironmentBadge: showEnvironmentBadge && !kReleaseMode,
    );
  }

  /// Returns false outside this module's allowlist or while a dialog or
  /// detail screen is covering the shell. Never navigates the host.
  bool open(Uri uri) => !_disposed && _routes.open(uri);

  Future<void> signOut() async {
    await ready;
    if (!_disposed) await _session.signOut();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _routes.select = null;
    unawaited(_notifications?.cancel());
    _services?.discovery?.dispose();
    _services?.recentSearches?.dispose();
    _session.dispose();
    _http.close(force: true);
    if (_ownLocale) _locale.dispose();
  }
}

/// Mount inside the Shop app's route or tab. Owns a subtree, never a second
/// MaterialApp. Keyed by module identity so one profile cannot inherit
/// another's navigation history.
final class DjlTravelView extends StatelessWidget {
  const DjlTravelView({required this.module, this.initialUri, super.key});

  final DjlTravelModule module;
  final Uri? initialUri;

  @override
  Widget build(BuildContext context) {
    final initial = initialUri == null
        ? TravelDestination.home
        : TravelDestination.parse(initialUri!);
    if (initial == null) return const SizedBox.shrink();
    return FutureBuilder<void>(
      key: ObjectKey(module),
      future: module.ready,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final services = module._services;
        if (snapshot.hasError || module._disposed || services == null) {
          return const Center(child: Text('Travel is unavailable.'));
        }
        return TravelApp.embedded(
          services: services,
          initial: initial,
          routes: module._routes,
          language: module._locale,
        );
      },
    );
  }
}
