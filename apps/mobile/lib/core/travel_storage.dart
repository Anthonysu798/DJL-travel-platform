import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Travel owns one encrypted record per host namespace. Even at reinstall,
/// no operation needs to enumerate, read or clear unrelated host secrets.
/// Read/modify/write is serialized across sessions, including quick remounts.
final class TravelStorage extends FlutterSecureStorage {
  TravelStorage(this.namespace, {FlutterSecureStorage? storage})
    : _delegate =
          storage ??
          FlutterSecureStorage(
            aOptions: AndroidOptions(storageNamespace: namespace),
            iOptions: IOSOptions(
              accountName: namespace,
              accessibility: KeychainAccessibility.unlocked_this_device,
            ),
          );

  final String namespace;
  final FlutterSecureStorage _delegate;
  static Future<void> _pending = Future.value();

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Map<String, String>> _records() async {
    final data = await _delegate.read(key: namespace);
    if (data == null) return {};
    try {
      return Map<String, String>.from(jsonDecode(data) as Map);
    } on Object {
      throw PlatformException(code: 'travel_store_unreadable');
    }
  }

  Future<void> _update(String key, String? value) => _serial(() async {
    final records = await _records();
    if (value == null) {
      records.remove(key);
    } else {
      records[key] = value;
    }
    if (records.isEmpty) {
      await _delegate.delete(key: namespace);
    } else {
      await _delegate.write(key: namespace, value: jsonEncode(records));
    }
  });

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _serial(() async => (await _records())[key]);

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _update(key, value);

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _update(key, null);

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _serial(() => _delegate.delete(key: namespace));

  @override
  Future<bool> containsKey({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _serial(() async => (await _records()).containsKey(key));

  @override
  Future<Map<String, String>> readAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => _serial(_records);
}
