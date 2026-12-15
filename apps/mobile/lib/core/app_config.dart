import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Explicit local test profile. Never enables test routes in a release.
const providerSandbox =
    kDebugMode && bool.fromEnvironment('DJL_PROVIDER_SANDBOX');

/// The fictional rental location and seeded accounts are opt-in for QA.
const testFixtures = kDebugMode && bool.fromEnvironment('DJL_TEST_FIXTURES');
const supplierStays = bool.fromEnvironment('DJL_SUPPLIER_STAYS');
const staysEnabled = !providerSandbox || supplierStays;
const internalMockBuild = bool.fromEnvironment('DJL_INTERNAL_MOCK');

/// Hosts that only reach the developer's own machine or emulator host.
const loopbackHosts = {'localhost', '127.0.0.1', '::1', '10.0.2.2'};

/// A build-time API address that cannot be used safely.
///
/// [message] is safe to show to a traveler: it never repeats the configured
/// address, so a misconfigured build cannot leak an internal host name.
class ApiEndpointError implements Exception {
  const ApiEndpointError(this.reason);

  /// One of `missing`, `invalid` or `insecure`.
  final String reason;

  String get message => switch (reason) {
    'missing' =>
      'This build has no secure service address. Install an official build of DJL Travel.',
    'insecure' =>
      'This build is not configured for a secure connection. Install an official build of DJL Travel.',
    _ =>
      'This build has an unusable service address. Install an official build of DJL Travel.',
  };

  @override
  String toString() => 'ApiEndpointError($reason)';
}

/// Whether requests may be sent to [origin].
///
/// HTTPS is always required, except plain HTTP to a loopback host in a debug
/// build, which is how the isolated local stack is reached from a simulator.
bool isAllowedApiOrigin(Uri origin, {required bool debug}) {
  if (origin.host.isEmpty || origin.userInfo.isNotEmpty) return false;
  if (origin.scheme == 'https') return true;
  return debug &&
      origin.scheme == 'http' &&
      loopbackHosts.contains(origin.host);
}

/// Resolves the API origin from the `DJL_API_URL` build define.
///
/// Debug builds fall back to the local stack (the Android emulator reaches the
/// host loopback through 10.0.2.2). Profile and release builds have no
/// fallback: they must be built with an HTTPS `--dart-define=DJL_API_URL=...`.
Uri resolveApiOrigin({
  required String configured,
  required bool debug,
  required bool android,
}) {
  final value = configured.trim();
  if (value.isEmpty) {
    if (!debug) throw const ApiEndpointError('missing');
    return Uri.parse(
      android ? 'http://10.0.2.2:4300' : 'http://127.0.0.1:4300',
    );
  }
  final origin = Uri.tryParse(value);
  if (origin == null ||
      !origin.hasScheme ||
      origin.host.isEmpty ||
      origin.userInfo.isNotEmpty ||
      // Requests use absolute API paths (/v1/...), which would silently
      // replace a base path, so only a bare origin is accepted.
      (origin.path.isNotEmpty && origin.path != '/') ||
      origin.hasQuery ||
      origin.hasFragment) {
    throw const ApiEndpointError('invalid');
  }
  if (!isAllowedApiOrigin(origin, debug: debug)) {
    throw const ApiEndpointError('insecure');
  }
  return origin;
}

/// Build-level settings that decide what this binary may show and reach.
@immutable
class AppConfig {
  const AppConfig({
    required this.apiOrigin,
    required this.debug,
    required this.showDemoProfiles,
    required this.showEnvironmentBadge,
  });

  /// Reads the build mode and `DJL_API_URL`. Throws [ApiEndpointError] when
  /// the address is unusable for this build mode.
  factory AppConfig.fromEnvironment() {
    const configured = String.fromEnvironment('DJL_API_URL');
    return AppConfig.forBuild(
      configured: configured,
      debug: kDebugMode,
      release: kReleaseMode,
      android: !kIsWeb && Platform.isAndroid,
    );
  }

  /// The settings for one build mode. [debug] and [release] are both false
  /// in a profile build.
  factory AppConfig.forBuild({
    required String configured,
    required bool debug,
    required bool release,
    required bool android,
  }) {
    final origin = resolveApiOrigin(
      configured: configured,
      debug: debug,
      android: android,
    );
    if (internalMockBuild &&
        (!debug ||
            release ||
            providerSandbox ||
            !loopbackHosts.contains(origin.host))) {
      throw const ApiEndpointError('invalid');
    }
    return AppConfig(
      apiOrigin: origin,
      debug: debug,
      // The synthetic Traveler A/B shortcuts exist only in debug builds.
      // Profile builds are release-like (HTTPS API, performance and device
      // QA), so they show the same sign-in as release.
      showDemoProfiles: debug && (!providerSandbox || testFixtures),
      // Profile builds still say they are not a store build.
      showEnvironmentBadge: !release,
    );
  }

  final Uri apiOrigin;
  final bool debug;
  final bool showDemoProfiles;
  final bool showEnvironmentBadge;
}
