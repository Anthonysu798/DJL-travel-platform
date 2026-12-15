// Device check for PM decision 132 (1) (reviewer A2): the first-run check
// finds its install marker on the device itself, in the app's own storage,
// and the platform keychain or keystore clears through it.
//
// Unit tests run off device, where there is no marker (InstallCheck.
// forPlatform is null). This runs on the iOS simulator and the Android
// emulator, where the Dart VM's environment and temporary directory are the
// real ones (the Dart VM on iOS has no HOME, the cause of the missing marker
// in the final device run):
//
//   flutter test integration_test/install_check_test.dart -d <device-id>
//
// It writes one synthetic key, removes the marker as an uninstall would,
// runs the check (the store is cleared and the marker written), then runs
// it again as a relaunch would (the marker is there and a key written
// since is kept). It does not uninstall the app: that an uninstall removes
// the app's container (iOS) and data directory (Android) is the platform's,
// and is checked by hand on the integrated build.
import 'dart:io';

import 'package:djl_travel/core/install_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const probe = 'djl.install-check-probe';

  testWidgets('the install marker has a place on this device, and the check '
      'clears on a fresh install and keeps on a relaunch', (tester) async {
    final check = InstallCheck.forPlatform();
    expect(check, isNotNull, reason: 'iOS or Android has a first-run check');
    final marker = check!.marker;
    expect(
      marker,
      isA<FileInstallMarker>(),
      reason: 'the marker path resolves on this device',
    );
    final file = (marker as FileInstallMarker).file;
    expect(
      file.path,
      Platform.isAndroid
          ? endsWith('/no_backup/${FileInstallMarker.fileName}')
          : endsWith(
              '/Library/Application Support/${FileInstallMarker.fileName}',
            ),
    );
    // The app's own storage, not the shared temporary directory.
    expect(file.path, isNot(startsWith(Directory.systemTemp.path)));

    // A fresh install: no marker, and a key that came back with it.
    if (file.existsSync()) file.deleteSync();
    await appSecureStorage.write(key: probe, value: 'synthetic');
    final reports = <String>[];
    final fresh = InstallCheck(marker: marker, report: reports.add);
    expect(await fresh.done, InstallState.cleared);
    expect(await appSecureStorage.read(key: probe), isNull);
    expect(file.existsSync(), isTrue, reason: 'the marker is written');
    expect(reports, isEmpty, reason: 'nothing failed');

    // A relaunch of the same install: the marker is there, the store kept.
    await appSecureStorage.write(key: probe, value: 'synthetic');
    final relaunch = InstallCheck.forPlatform()!;
    expect(await relaunch.done, InstallState.kept);
    expect(await appSecureStorage.read(key: probe), 'synthetic');
    await appSecureStorage.delete(key: probe);
  });
}
