import 'dart:convert';
import 'dart:io';

import 'package:djl_travel/core/travel_api.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drives the real HTTP transport against a loopback server, so error mapping,
/// headers and the HTTPS guard are tested without mocks.
void main() {
  late HttpServer server;
  late List<HttpRequest> seen;
  late Future<void> Function(HttpRequest request) respond;

  setUp(() async {
    seen = [];
    respond = (request) async {
      request.response.statusCode = 200;
      request.response.write('{}');
    };
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      seen.add(request);
      await respond(request);
      await request.response.close();
    });
  });

  tearDown(() => server.close(force: true));

  TravelApi api({bool debug = true}) => TravelApi(
    origin: Uri.parse('http://127.0.0.1:${server.port}'),
    allowInsecureLoopback: debug,
  );

  void reply(int status, Object? body) {
    respond = (request) async {
      request.response.statusCode = status;
      if (body != null) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(body is String ? body : jsonEncode(body));
      }
    };
  }

  test('sends JSON with the bearer token and decodes the response', () async {
    reply(200, {'saved': true, 'name': 'Example Traveler'});
    final client = api()..token = 'synthetic-token';
    final account = await client.client.account();
    expect(account.saved, isTrue);
    expect(seen.single.method, 'GET');
    expect(seen.single.uri.path, '/v1/account');
    expect(
      seen.single.headers.value(HttpHeaders.authorizationHeader),
      'Bearer synthetic-token',
    );
    expect(
      seen.single.headers.value(HttpHeaders.acceptHeader),
      'application/json',
    );
  });

  test('a 429 carries Retry-After and a 4xx carries the field', () async {
    respond = (request) async {
      request.response.statusCode = 429;
      request.response.headers.set('Retry-After', '60');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'error': {'code': 'RATE_LIMITED', 'message': 'Slow down.'},
        }),
      );
    };
    final limited = await _failure(api().client.account());
    expect(limited.code, 'rate_limited');
    expect(limited.retryAfter, const Duration(seconds: 60));

    respond = (request) async {
      request.response.statusCode = 400;
      // Retry-After is honoured only on 429 and 503.
      request.response.headers.set('Retry-After', '5');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'error': {
            'code': 'INVALID_DATES',
            'message': 'Choose a drop-off after pickup.',
            'field': 'dropoffDate',
          },
        }),
      );
    };
    final invalid = await _failure(api().client.account());
    expect(invalid.field, 'dropoffDate');
    expect(invalid.retryAfter, isNull);
    // The server's older "pickup" spelling is shown as "pick-up".
    expect(invalid.message, 'Choose a drop-off after pick-up.');
  });

  test('a 503 Retry-After is kept and the failure stays uncertain', () async {
    respond = (request) async {
      request.response.statusCode = 503;
      request.response.headers.set('Retry-After', '1');
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'error': {'code': 'SERVICE_BUSY', 'message': 'busy'},
        }),
      );
    };
    final busy = await _failure(api().client.account());
    expect(busy.code, 'service_busy');
    expect(busy.uncertain, isTrue);
    expect(busy.retryAfter, const Duration(seconds: 1));
  });

  test('204 responses decode as an empty body', () async {
    reply(204, null);
    await expectLater(api().client.signOut(), completes);
  });

  test('maps an API error code and keeps trusted messages only', () async {
    reply(409, {
      'error': {
        'code': 'EMAIL_UNAVAILABLE',
        'message': 'An account already uses this email. Sign in instead.',
      },
    });
    final failure = await _failure(api().client.account());
    expect(failure.code, 'email_unavailable');
    expect(failure.status, 409);
    expect(failure.uncertain, isFalse);
    expect(
      failure.message,
      'An account already uses this email. Sign in instead.',
    );

    reply(400, {
      'error': {
        'code': 'INVALID_DETAILS',
        'message': 'internal host db-7 said no',
      },
    });
    final hidden = await _failure(api().client.account());
    expect(hidden.code, 'invalid_details');
    expect(hidden.message, isNot(contains('db-7')));
  });

  test('a non-JSON server error is uncertain and never shown raw', () async {
    reply(502, '<html>gateway stack trace</html>');
    final failure = await _failure(api().client.account());
    expect(failure.code, 'unavailable');
    expect(failure.uncertain, isTrue);
    expect(failure.message, isNot(contains('stack')));
  });

  test('401 with the current token ends the session once', () async {
    reply(401, {
      'error': {'code': 'UNAUTHORIZED'},
    });
    var expired = 0;
    final client = api()
      ..token = 'synthetic-token'
      ..onUnauthorized = () => expired++;
    final failure = await _failure(client.client.account());
    expect(failure.code, 'unauthorized');
    expect(failure.denied, isTrue);
    expect(expired, 1);
  });

  test('401 without a token does not end a session', () async {
    reply(401, {
      'error': {
        'code': 'SESSION_UNAVAILABLE',
        'message': 'Check your email and password, then try again.',
      },
    });
    var expired = 0;
    final client = api()..onUnauthorized = () => expired++;
    final failure = await _failure(client.client.account());
    expect(failure.message, 'Check your email and password, then try again.');
    expect(expired, 0);
  });

  test('status codes without a body map to stable codes', () async {
    for (final (status, code) in [
      (403, 'forbidden'),
      (404, 'not_found'),
      (429, 'rate_limited'),
      (500, 'unavailable'),
    ]) {
      reply(status, null);
      final failure = await _failure(api().client.account());
      expect(failure.code, code, reason: '$status');
      expect(failure.uncertain, status >= 500, reason: '$status');
    }
  });

  test('redirects are not followed', () async {
    respond = (request) async {
      request.response.statusCode = 302;
      request.response.headers.set(HttpHeaders.locationHeader, '/elsewhere');
    };
    final failure = await _failure(api().client.account());
    expect(failure.status, 302);
    expect(seen, hasLength(1));
  });

  test('a malformed success body is an uncertain invalid response', () async {
    reply(200, '[1, 2');
    final failure = await _failure(api().client.account());
    expect(failure.code, 'invalid_response');
    expect(failure.uncertain, isTrue);
  });

  test('a refused connection is an uncertain offline failure', () async {
    final port = server.port;
    await server.close(force: true);
    final client = TravelApi(
      origin: Uri.parse('http://127.0.0.1:$port'),
      allowInsecureLoopback: true,
    );
    final failure = await _failure(client.client.account());
    expect(failure.code, 'offline');
    expect(failure.uncertain, isTrue);
  });

  group('HTTPS guard', () {
    test(
      'a transport path cannot choose an origin or carry a fragment',
      () async {
        final client = api()..token = 'synthetic-token';
        for (final path in [
          '${client.origin}/v1/account',
          '//${client.origin.authority}/v1/account',
          'v1/account',
          '/v1/account#unexpected',
        ]) {
          final failure = await _failure(
            client.client.transport('GET', path, null, const {}),
          );
          expect(failure.code, 'invalid_endpoint');
        }
        expect(seen, isEmpty);
      },
    );

    test('release builds refuse plain HTTP even to loopback', () async {
      final failure = await _failure(api(debug: false).client.account());
      expect(failure.code, 'invalid_endpoint');
      expect(seen, isEmpty);
    });

    test('debug builds refuse plain HTTP to a non-loopback host', () async {
      final client = TravelApi(
        origin: Uri.parse('http://api.example.test'),
        allowInsecureLoopback: true,
      );
      final failure = await _failure(client.client.account());
      expect(failure.code, 'invalid_endpoint');
    });

    test('an origin with credentials is refused', () async {
      final client = TravelApi(
        origin: Uri.parse('https://user:secret@api.example.test'),
        allowInsecureLoopback: false,
      );
      final failure = await _failure(client.client.account());
      expect(failure.code, 'invalid_endpoint');
    });
  });
}

Future<TravelFailure> _failure(Future<Object?> call) async {
  try {
    await call;
  } on TravelFailure catch (failure) {
    return failure;
  }
  fail('Expected a TravelFailure');
}
