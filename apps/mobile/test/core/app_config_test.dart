import 'package:djl_travel/core/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('resolveApiOrigin', () {
    test('debug builds default to the local stack per platform', () {
      expect(
        resolveApiOrigin(configured: '', debug: true, android: false),
        Uri.parse('http://127.0.0.1:4300'),
      );
      expect(
        resolveApiOrigin(configured: '  ', debug: true, android: true),
        Uri.parse('http://10.0.2.2:4300'),
      );
    });

    test('profile and release builds require a configured address', () {
      expect(
        () => resolveApiOrigin(configured: '', debug: false, android: false),
        throwsA(
          isA<ApiEndpointError>().having((e) => e.reason, 'reason', 'missing'),
        ),
      );
    });

    test('HTTPS is accepted in every build mode', () {
      for (final debug in [true, false]) {
        expect(
          resolveApiOrigin(
            configured: 'https://api.example.test',
            debug: debug,
            android: false,
          ),
          Uri.parse('https://api.example.test'),
        );
      }
    });

    test('plain HTTP is accepted only for loopback in debug builds', () {
      expect(
        resolveApiOrigin(
          configured: 'http://localhost:4300',
          debug: true,
          android: false,
        ).host,
        'localhost',
      );
      for (final (address, debug) in [
        ('http://localhost:4300', false),
        ('http://10.0.2.2:4300', false),
        ('http://api.example.test', true),
        ('http://192.168.1.20:4300', true),
      ]) {
        expect(
          () => resolveApiOrigin(
            configured: address,
            debug: debug,
            android: false,
          ),
          throwsA(
            isA<ApiEndpointError>().having(
              (e) => e.reason,
              'reason',
              'insecure',
            ),
          ),
          reason: '$address debug=$debug',
        );
      }
    });

    test('malformed addresses are rejected', () {
      for (final address in [
        'api.example.test',
        'https://',
        'https://user:pw@api.example.test',
        'https://api.example.test/?debug=1',
        'https://api.example.test/#x',
        // A base path would be replaced by the absolute /v1 request paths.
        'https://api.example.test/travel',
        'https://api.example.test/travel/',
      ]) {
        expect(
          () => resolveApiOrigin(
            configured: address,
            debug: true,
            android: false,
          ),
          throwsA(isA<ApiEndpointError>()),
          reason: address,
        );
      }
    });
  });

  test('a bare origin with or without a trailing slash is accepted', () {
    for (final address in [
      'https://api.example.test',
      'https://api.example.test/',
      'https://api.example.test:8443',
    ]) {
      expect(
        resolveApiOrigin(
          configured: address,
          debug: false,
          android: false,
        ).host,
        'api.example.test',
        reason: address,
      );
    }
  });

  test('configuration messages never repeat the configured address', () {
    for (final reason in ['missing', 'invalid', 'insecure']) {
      final message = ApiEndpointError(reason).message;
      expect(message, contains('official build'));
      expect(message, isNot(contains('http')));
    }
  });

  test('isAllowedApiOrigin mirrors the guard used by the transport', () {
    expect(
      isAllowedApiOrigin(Uri.parse('https://a.test'), debug: false),
      isTrue,
    );
    expect(
      isAllowedApiOrigin(Uri.parse('http://[::1]:4300'), debug: true),
      isTrue,
    );
    expect(
      isAllowedApiOrigin(Uri.parse('http://[::1]:4300'), debug: false),
      isFalse,
    );
    expect(isAllowedApiOrigin(Uri.parse('ftp://a.test'), debug: true), isFalse);
  });

  group('AppConfig.forBuild', () {
    const https = 'https://api.example.test';

    test('debug builds offer the synthetic demo shortcuts', () {
      final config = AppConfig.forBuild(
        configured: '',
        debug: true,
        release: false,
        android: false,
      );
      expect(config.showDemoProfiles, isTrue);
      expect(config.showEnvironmentBadge, isTrue);
      expect(config.apiOrigin, Uri.parse('http://127.0.0.1:4300'));
    });

    test('profile builds hide the demo shortcuts but keep the badge', () {
      final config = AppConfig.forBuild(
        configured: https,
        debug: false,
        release: false,
        android: true,
      );
      expect(config.showDemoProfiles, isFalse);
      expect(config.showEnvironmentBadge, isTrue);
      expect(config.debug, isFalse);
    });

    test('release builds show neither', () {
      final config = AppConfig.forBuild(
        configured: https,
        debug: false,
        release: true,
        android: false,
      );
      expect(config.showDemoProfiles, isFalse);
      expect(config.showEnvironmentBadge, isFalse);
    });

    test('profile and release builds still require an HTTPS address', () {
      for (final release in [false, true]) {
        expect(
          () => AppConfig.forBuild(
            configured: 'http://localhost:4300',
            debug: false,
            release: release,
            android: false,
          ),
          throwsA(isA<ApiEndpointError>()),
          reason: 'release=$release',
        );
      }
    });
  });
}
