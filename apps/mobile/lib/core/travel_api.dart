import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import 'app_config.dart';
import 'travel_failure.dart';

export 'travel_failure.dart';

/// Authenticated transport for the generated [DjlClient].
///
/// Repositories are the only callers of [client]; widgets never use it.
class TravelApi {
  TravelApi({
    HttpClient? http,
    Uri? origin,
    Transport? transport,
    bool? allowInsecureLoopback,
    this.requiredProfile,
  }) : _http = http ?? HttpClient(),
       origin = origin ?? _defaultOrigin(),
       _allowInsecureLoopback = allowInsecureLoopback ?? kDebugMode {
    if (requiredProfile != null &&
        (!kDebugMode ||
            requiredProfile == TravelProfile.unavailable ||
            !loopbackHosts.contains(this.origin.host))) {
      throw const ApiEndpointError('invalid');
    }
    _transport = transport ?? _request;
    client = DjlClient(_send);
  }

  static Uri _defaultOrigin() => resolveApiOrigin(
    configured: const String.fromEnvironment('DJL_API_URL'),
    debug: kDebugMode,
    android: Platform.isAndroid,
  );

  final Uri origin;
  final TravelProfile? requiredProfile;
  Future<void>? _verified;
  final HttpClient _http;
  final bool _allowInsecureLoopback;
  late final Transport _transport;
  late final DjlClient client;

  /// Guest credentials are scoped to favorites and the in-app inbox. The
  /// consent endpoint alone accepts both identities. Never mutate the shared
  /// account token while a guest operation is running.
  DjlClient guestClient(String credential) => DjlClient((
    method,
    path,
    body,
    headers,
  ) {
    final endpoint = Uri.parse(path).path;
    if (!(endpoint == '/v1/favorites' ||
        endpoint.startsWith('/v1/favorites/') ||
        endpoint == '/v1/notifications' ||
        endpoint.startsWith('/v1/notifications/'))) {
      throw const TravelFailure('invalid_endpoint');
    }
    return _send(method, path, body, {...headers, 'X-DJL-Guest': credential});
  });

  /// Bearer token for the signed-in traveler. Kept in memory and in OS secure
  /// storage only (see TravelerSession); it is never logged.
  String? token;

  /// Verify a stored or exchanged bearer without publishing it to other
  /// requests. Revocation likewise uses only the just-removed credential.
  DjlClient _sessionClient(String bearer) =>
      DjlClient((method, path, body, headers) {
        if (path != '/v1/session' || (method != 'GET' && method != 'DELETE')) {
          throw const TravelFailure('invalid_endpoint');
        }
        return _send(method, path, body, {
          ...headers,
          HttpHeaders.authorizationHeader: 'Bearer $bearer',
        });
      });

  Future<SessionInfo> verifySession(String bearer) =>
      _sessionClient(bearer).currentSession();
  Future<void> revokeSession(String bearer) async {
    await _sessionClient(bearer).signOut();
  }

  /// Called once when a request made with the current token is rejected with
  /// 401, so the session can end locally.
  void Function()? onUnauthorized;

  static const timeout = Duration(seconds: providerSandbox ? 50 : 12);

  // Pin every subsequent operation as well. A stack switched under a running
  // client must refuse the next write even after a successful initial read.
  Future<void> _verify(TravelProfile profile) async {
    try {
      final result = await _transport('GET', '/v1/capabilities', null, {
        'X-DJL-Require-Profile': profile.value,
      });
      final supported = TravelCapabilities.fromJson(result);
      final mock = profile == TravelProfile.mock;
      if (supported.profileValue != profile ||
          !supported.flights ||
          supported.cars != mock ||
          supported.counterRentals == mock ||
          supported.stays != (mock || supplierStays)) {
        throw const TravelFailure('profile_mismatch');
      }
    } on TravelFailure catch (failure) {
      _verified = null;
      if (failure.code == 'offline') rethrow;
      throw const TravelFailure('profile_mismatch');
    } on Object {
      _verified = null;
      throw const TravelFailure('profile_mismatch');
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path,
    Map<String, dynamic>? body,
    Map<String, String> headers,
  ) async {
    // Transport is public on the generated client. Only the configured API
    // may receive a session, guest credential or profile check.
    final endpoint = Uri.tryParse(path);
    if (endpoint == null ||
        !endpoint.hasAbsolutePath ||
        endpoint.hasScheme ||
        endpoint.hasAuthority ||
        endpoint.hasFragment) {
      throw const TravelFailure('invalid_endpoint');
    }
    final requestToken = token;
    final profile = requiredProfile;
    if (profile != null) {
      await (_verified ??= _verify(profile));
      if (requestToken != token &&
          !headers.containsKey(HttpHeaders.authorizationHeader)) {
        throw const TravelFailure('unauthorized');
      }
      headers = {...headers, 'X-DJL-Require-Profile': profile.value};
    }
    try {
      return await _transport(method, path, body, headers);
    } on TravelFailure catch (problem) {
      if (problem.status == 401 &&
          !headers.containsKey('X-DJL-Guest') &&
          !headers.containsKey(HttpHeaders.authorizationHeader) &&
          path != '/v1/guest-sessions' &&
          requestToken != null &&
          token == requestToken) {
        onUnauthorized?.call();
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _request(
    String method,
    String path,
    Map<String, dynamic>? body,
    Map<String, String> headers,
  ) async {
    if (!isAllowedApiOrigin(origin, debug: _allowInsecureLoopback)) {
      throw const TravelFailure('invalid_endpoint');
    }

    final anonymous =
        headers.containsKey(HttpHeaders.authorizationHeader) ||
        path == '/v1/capabilities' ||
        path == '/v1/guest-sessions' ||
        (headers.containsKey('X-DJL-Guest') && path != '/v1/favorites/merge');
    final requestToken = anonymous ? null : token;
    try {
      final req = await _http
          .openUrl(method, origin.resolve(path))
          .timeout(timeout);
      req.followRedirects = false;
      req.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (requestToken != null) {
        req.headers.set(
          HttpHeaders.authorizationHeader,
          'Bearer $requestToken',
        );
      }
      headers.forEach(req.headers.set);
      if (body != null) {
        req.headers.contentType = ContentType.json;
        req.write(jsonEncode(body));
      }
      final response = await req.close().timeout(
        timeout,
        onTimeout: () {
          req.abort();
          throw TimeoutException('Request timed out');
        },
      );
      final contents = await utf8.decoder
          .bind(response)
          .join()
          .timeout(timeout);
      if (response.statusCode == HttpStatus.noContent) return {};
      if (response.statusCode < 200 || response.statusCode >= 300) {
        Object? decoded;
        try {
          decoded = jsonDecode(contents);
        } on FormatException {
          // The server's raw error body must stay out of the UI.
        }
        throw TravelFailure.fromResponse(
          response.statusCode,
          decoded,
          retryAfter: response.headers.value('retry-after'),
        );
      }
      return jsonDecode(contents) as Map<String, dynamic>;
    } on IOException {
      throw const TravelFailure('offline', uncertain: true);
    } on TimeoutException {
      throw const TravelFailure('offline', uncertain: true);
    } on FormatException {
      throw const TravelFailure('invalid_response', uncertain: true);
    } on TypeError {
      throw const TravelFailure('invalid_response', uncertain: true);
    }
  }
}
