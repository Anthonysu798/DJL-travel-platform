import 'package:djl_contracts/djl_contracts.dart';

typedef TransportHandler =
    Object? Function(
      ({
        String method,
        Uri uri,
        Map<String, dynamic>? body,
        Map<String, String> headers,
      })
      request,
    );

/// An in-memory [Transport] keyed by method and path. A handler returns a JSON
/// map (or a Future of one) or throws, typically a TravelFailure.
class FakeTransport {
  final _routes = <String, TransportHandler>{};
  final requests =
      <
        ({
          String method,
          Uri uri,
          Map<String, dynamic>? body,
          Map<String, String> headers,
        })
      >[];

  void on(String method, String path, TransportHandler handler) =>
      _routes['$method $path'] = handler;

  Future<Map<String, dynamic>> call(
    String method,
    String path,
    Map<String, dynamic>? body,
    Map<String, String> headers,
  ) async {
    final uri = Uri.parse(path);
    final request = (method: method, uri: uri, body: body, headers: headers);
    requests.add(request);
    final handler = _routes['$method ${uri.path}'];
    if (handler == null) {
      throw StateError('Unexpected request $method ${uri.path}');
    }
    final result = await Future<Object?>.value(handler(request));
    return result as Map<String, dynamic>;
  }

  Transport get transport => call;
}
