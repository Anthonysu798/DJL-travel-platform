import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The one secure store of the app, with the options every key is written
/// with: the session token, each account's stored purchase key, and the
/// recent searches (PM decisions 61 and 102). Saved traveler details are
/// read from the account API and never kept on the device. The first-run
/// clear ([InstallCheck]) removes everything in this store with these same
/// options.
const appSecureStorage = FlutterSecureStorage(
  iOptions: IOSOptions(
    accessibility: KeychainAccessibility.unlocked_this_device,
  ),
);

/// A mark that the app has run since it was installed, kept in the app's
/// own storage, which an uninstall removes (PM decisions 102 and 132 (1)).
/// The first run after an install finds no mark, so whatever came back with
/// the install (the iOS keychain outlives the app) is cleared before
/// anything is read.
abstract interface class InstallMarker {
  /// Whether this install has left its mark.
  Future<bool> present();

  /// Leaves the mark.
  Future<void> mark();
}

/// [InstallMarker] as an empty file.
class FileInstallMarker implements InstallMarker {
  const FileInstallMarker(this.file);

  final File file;

  /// The mark's file name.
  static const fileName = 'djl.install-marker';

  /// The mark on this device ([installMarkerPath]), or null where no place
  /// is known. The app's home on iOS is found from its temporary directory:
  /// the Dart VM on iOS has no HOME in its environment, which is why the mark
  /// was never written before (decision 132 (1)).
  static FileInstallMarker? forPlatform({String? namespace}) {
    final path = installMarkerPath(
      android: Platform.isAndroid,
      ios: Platform.isIOS,
      home: Platform.environment['HOME'],
      temp: Directory.systemTemp.path,
    );
    return path == null
        ? null
        : FileInstallMarker(
            File(namespace == null ? path : '$path.$namespace'),
          );
  }

  @override
  Future<bool> present() => file.exists();

  @override
  Future<void> mark() async {
    await file.parent.create(recursive: true);
    await file.writeAsString('', flush: true);
  }
}

/// Where the install mark lives, inside the app's own storage, which an
/// uninstall removes, and which survives a relaunch and an app update:
///
/// * Android: the app's `no_backup` directory (never backed up or
///   transferred), found beside the cache directory Flutter gives as the
///   temporary directory.
/// * iOS: `Library/Application Support` in the app's home. Unlike
///   `Library/Caches` the system never purges it under storage pressure,
///   which would sign a traveler out. The home is [home] when the
///   environment has one, else the parent of the app's `tmp` directory
///   ([temp]); the Dart VM on iOS has no HOME.
///
/// Null when neither can be found, or on another platform.
String? installMarkerPath({
  required bool android,
  required bool ios,
  String? home,
  String? temp,
}) {
  String join(List<String> parts) => parts.join(Platform.pathSeparator);
  List<String> segments(String path) =>
      path.split('/')..removeWhere((part) => part.isEmpty);
  if (android && temp != null) {
    final parts = segments(temp);
    if (parts.length < 2 ||
        !const {'cache', 'code_cache'}.contains(parts.last)) {
      return null;
    }
    final appData = '/${parts.sublist(0, parts.length - 1).join('/')}';
    return join([appData, 'no_backup', FileInstallMarker.fileName]);
  }
  if (ios) {
    String? root = home != null && home.isNotEmpty ? home : null;
    if (root == null && temp != null) {
      final parts = segments(temp);
      if (parts.length >= 2 && parts.last == 'tmp') {
        root = '/${parts.sublist(0, parts.length - 1).join('/')}';
      }
    }
    if (root == null) return null;
    return join([
      root,
      'Library',
      'Application Support',
      FileInstallMarker.fileName,
    ]);
  }
  return null;
}

/// A mark that cannot be kept: on iOS or Android when no place for it is
/// known. Every launch then counts as the first, so the store is cleared and
/// the failure is reported (fail safe, decision 132 (1)).
class UnavailableInstallMarker implements InstallMarker {
  const UnavailableInstallMarker();

  @override
  Future<bool> present() async => false;

  @override
  Future<void> mark() async =>
      throw const FileSystemException('No place for the install marker');
}

/// What the startup check found.
enum InstallState {
  /// The mark was there: the store is this install's own and is read.
  kept,

  /// The mark was missing (a fresh install): the store was cleared.
  cleared,

  /// The mark was missing and the store could not be cleared: nothing in it
  /// is read on this launch, and the check runs again on the next.
  untrusted,
}

/// The first-run check (PM decisions 102 and 132 (1)): one startup step that
/// every secure-storage read and write waits for. When the install mark is
/// absent it deletes every item the app owns in [storage], then leaves the
/// mark, and only then lets the app restore its state.
///
/// Fail safe: a mark that cannot be read counts as absent; a mark that cannot
/// be written still leaves the store cleared (and it is cleared again on the
/// next launch); a store that cannot be cleared is not read. Each failure is
/// passed to [report], never swallowed.
class InstallCheck {
  InstallCheck({
    required this.marker,
    this.storage = appSecureStorage,
    void Function(String message)? report,
  }) : report = report ?? reportInstallProblem;

  /// The check for this device: the file mark ([FileInstallMarker]) on iOS
  /// and Android, [UnavailableInstallMarker] there when no place is known,
  /// and null elsewhere (tests and desktop keep whatever the store holds).
  static InstallCheck? forPlatform({
    String? namespace,
    FlutterSecureStorage storage = appSecureStorage,
  }) {
    if (!Platform.isIOS && !Platform.isAndroid) return null;
    return InstallCheck(
      marker:
          FileInstallMarker.forPlatform(namespace: namespace) ??
          const UnavailableInstallMarker(),
      storage: storage,
    );
  }

  final InstallMarker marker;

  /// The store the app's keys live in, used here without waiting for the
  /// check itself.
  final FlutterSecureStorage storage;

  /// Where a failure is reported.
  final void Function(String message) report;

  Future<InstallState>? _done;

  /// Completes once the check has run; the first call starts it. Run once
  /// per launch.
  Future<InstallState> get done => _done ??= _run();

  /// What the finished check found, or null while it runs.
  InstallState? state;

  Future<InstallState> _run() async {
    bool present;
    try {
      present = await marker.present();
    } on Object catch (problem) {
      report('install marker unreadable (${problem.runtimeType})');
      present = false;
    }
    if (present) return state = InstallState.kept;
    try {
      await storage.deleteAll();
    } on Object catch (problem) {
      report('secure storage not cleared (${problem.runtimeType})');
      return state = InstallState.untrusted;
    }
    try {
      await marker.mark();
    } on Object catch (problem) {
      report('install marker not written (${problem.runtimeType})');
    }
    return state = InstallState.cleared;
  }
}

/// Waits for [check]; whether the store may then be read (the check kept
/// or cleared it).
Future<bool> storeReadable(InstallCheck check) async =>
    await check.done != InstallState.untrusted;

/// Reports a first-run check failure on the debug console. The message
/// names the failing step and the error type, never a path or a value.
void reportInstallProblem(String message) =>
    debugPrint('DJL_TRAVEL_INSTALL_CHECK: $message');
