// PM decision 132 (1), release blocking: the first run after a fresh install
// clears every secure-storage item the app owns before anything is read.
//
// One startup step ([InstallCheck]) checks the install marker. When it is
// absent the step deletes the whole store (session, purchase keys, recent
// searches), writes the marker, and only then lets the app restore state.
// A marker that cannot be written fails safe: state is cleared and the
// failure is reported. The cause on iOS: the Dart VM there has no HOME, so the
// old marker path was null and no check ever ran; the path now comes from the
// app's own tmp directory and the marker lives in Application Support.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/install_check.dart';
import 'package:djl_travel/core/recent_searches.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/fixtures.dart';

const _origin = 'http://127.0.0.1:4300';
const _sessionKey = 'djl.session.$_origin';
const _purchaseKey = 'djl.purchase.$_origin.traveler_A';

/// What the previous install left in the keychain: Traveler A's session, an
/// unresolved purchase key and a recent search.
Map<String, String> _previousInstall() => {
  _sessionKey: jsonEncode(sessionJson('traveler_A')),
  _purchaseKey: jsonEncode(
    const SubmittedPurchase(
      'synthetic-key',
      Purchase(
        quoteId: 'quote-synthetic',
        paymentToken: 'tok_synthetic',
        acceptedTotalMinor: 13221,
      ),
    ).toJson(),
  ),
  RecentSearches.storageKey: jsonEncode([
    {
      'vertical': 'hotel',
      'place': 'Alpine fixture',
      'start': '2027-02-06',
      'end': '2027-02-08',
      'party': 2,
    },
  ]),
};

Future<Map<String, String>> _stored() => const FlutterSecureStorage().readAll();

DateTime _today() => DateTime(2027, 1, 7, 9);

/// An install marker in memory, logging what is asked of it.
class _Marker implements InstallMarker {
  _Marker({
    this.marked = false,
    this.unreadable = false,
    this.unwritable = false,
    this.log,
  });

  bool marked;
  final bool unreadable;
  final bool unwritable;
  final List<String>? log;

  /// Holds [present] until completed.
  Completer<void>? hold;

  @override
  Future<bool> present() async {
    log?.add('marker.present');
    await hold?.future;
    if (unreadable) throw const FileSystemException('unreadable');
    return marked;
  }

  @override
  Future<void> mark() async {
    log?.add('marker.mark');
    if (unwritable) throw const FileSystemException('read-only');
    marked = true;
  }
}

/// The device's secure storage, logging each call.
class _LoggedStorage implements FlutterSecureStorage {
  _LoggedStorage(this.log, {this.deleteAllFails = false});

  static const _real = FlutterSecureStorage();
  final List<String> log;
  final bool deleteAllFails;

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    log.add('read $key');
    return _real.read(key: key);
  }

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
  }) {
    log.add('write $key');
    return _real.write(key: key, value: value);
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) {
    log.add('delete $key');
    return _real.delete(key: key);
  }

  @override
  Future<void> deleteAll({
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    log.add('deleteAll');
    if (deleteAllFails) {
      throw PlatformException(code: 'unavailable', message: 'synthetic');
    }
    return _real.deleteAll();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One launch of the app's storage layer: the session and the recent
/// searches behind one first-run check, the way main() wires them.
class _Launch {
  _Launch(
    InstallMarker marker, {
    FlutterSecureStorage storage = appSecureStorage,
    FakeTransport? transport,
  }) : reports = [],
       transport = transport ?? FakeTransport() {
    this.transport.on('GET', '/v1/session', (request) {
      final credential = request.headers['authorization'];
      for (final owner in ['traveler_A', 'traveler_B']) {
        if (credential == 'Bearer synthetic-session-$owner') {
          return sessionJson(owner);
        }
      }
      throw const TravelFailure('unauthorized', status: 401);
    });
    check = InstallCheck(marker: marker, storage: storage, report: reports.add);
    session = TravelerSession(
      TravelApi(origin: Uri.parse(_origin), transport: this.transport.call),
      storage: storage,
      installCheck: check,
    );
    recents = RecentSearches(
      storage: storage,
      clock: _today,
      clearOnSignOut: session,
      installCheck: session.installCheck,
    );
  }

  final List<String> reports;
  final FakeTransport transport;
  late final InstallCheck check;
  late final TravelerSession session;
  late final RecentSearches recents;

  /// What main() does: restore runs in the background while Explore reads
  /// the recents.
  Future<void> start() async {
    await Future.wait([session.restore(), recents.load()]);
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues(_previousInstall()));

  group('marker absent: a fresh install', () {
    test(
      'clears the session, purchase keys and recent searches, then '
      'writes the marker; the app starts signed out with no recents',
      () async {
        final marker = _Marker();
        final launch = _Launch(marker);
        await launch.start();
        expect(launch.check.state, InstallState.cleared);
        expect(launch.session.alias, isNull);
        expect(launch.session.pendingPurchase, isNull);
        expect(launch.session.restoring, isFalse);
        expect(launch.recents.entries, isEmpty);
        expect(await _stored(), isEmpty);
        expect(marker.marked, isTrue);
        expect(launch.reports, isEmpty);
        // Nothing reached the API with the old token.
        expect(launch.transport.requests, isEmpty);
      },
    );

    test('every key the app owns goes, not only the known ones', () async {
      FlutterSecureStorage.setMockInitialValues({
        ..._previousInstall(),
        'djl.purchase.https://other.example.test.traveler_B': '{}',
        'djl.some-later-key': 'x',
      });
      await _Launch(_Marker()).start();
      expect(await _stored(), isEmpty);
    });

    test('the check runs once per launch, however many readers wait', () async {
      final log = <String>[];
      final launch = _Launch(_Marker(log: log));
      await Future.wait([
        launch.start(),
        launch.recents.load(),
        launch.check.done,
      ]);
      expect(log.where((e) => e == 'marker.present'), hasLength(1));
      expect(log.where((e) => e == 'marker.mark'), hasLength(1));
    });
  });

  group('marker present: a later launch or an app update', () {
    test('keeps the session, the purchase key and the recents', () async {
      final launch = _Launch(_Marker(marked: true));
      await launch.start();
      expect(launch.check.state, InstallState.kept);
      expect(launch.session.alias, 'traveler_A');
      expect(launch.session.pendingPurchase?.key, 'synthetic-key');
      expect(
        [for (final e in launch.recents.entries) e.place],
        ['Alpine fixture'],
      );
      expect(await _stored(), _previousInstall());
      expect(launch.reports, isEmpty);
    });

    test('a fresh install, sign-in and search, then a relaunch: still signed '
        'in with the search kept', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final marker = _Marker();
      final first = _Launch(marker);
      await first.start();
      first.transport.on(
        'POST',
        '/v1/session',
        (_) => sessionJson('traveler_B'),
      );
      expect(await first.session.signIn('traveler_B'), isTrue);
      await first.recents.add(
        RecentSearch(
          vertical: 'hotel',
          place: 'Halifax',
          start: DateTime(2027, 2, 10),
          end: DateTime(2027, 2, 12),
          party: 2,
        ),
      );
      final next = _Launch(marker);
      await next.start();
      expect(next.check.state, InstallState.kept);
      expect(next.session.alias, 'traveler_B');
      expect([for (final e in next.recents.entries) e.place], ['Halifax']);
    });
  });

  group('fail safe', () {
    test('a marker that cannot be written: state is still cleared, the '
        'failure is reported, and the next launch clears again', () async {
      final marker = _Marker(unwritable: true);
      final launch = _Launch(marker);
      await launch.start();
      expect(launch.check.state, InstallState.cleared);
      expect(launch.session.alias, isNull);
      expect(launch.recents.entries, isEmpty);
      expect(await _stored(), isEmpty);
      expect(launch.reports, [
        'install marker not written (FileSystemException)',
      ]);

      FlutterSecureStorage.setMockInitialValues(_previousInstall());
      final next = _Launch(marker);
      await next.start();
      expect(next.session.alias, isNull);
      expect(await _stored(), isEmpty);
      expect(next.reports, hasLength(1));
    });

    test(
      'a marker that cannot be read counts as absent and is reported',
      () async {
        final launch = _Launch(_Marker(unreadable: true));
        await launch.start();
        expect(launch.check.state, InstallState.cleared);
        expect(launch.session.alias, isNull);
        expect(await _stored(), isEmpty);
        expect(launch.reports, [
          'install marker unreadable (FileSystemException)',
        ]);
      },
    );

    test('a store that cannot be cleared is never read, the marker is not '
        'written, and the failure is reported', () async {
      final log = <String>[];
      final marker = _Marker(log: log);
      final launch = _Launch(
        marker,
        storage: _LoggedStorage(log, deleteAllFails: true),
      );
      await launch.start();
      expect(launch.check.state, InstallState.untrusted);
      expect(launch.session.alias, isNull);
      expect(launch.session.restoring, isFalse);
      expect(launch.recents.entries, isEmpty);
      expect(marker.marked, isFalse);
      expect(log.where((e) => e.startsWith('read ')), isEmpty);
      expect(launch.reports, [
        'secure storage not cleared (PlatformException)',
      ]);
    });

    test('no place for the marker on iOS or Android: every launch clears '
        'and reports', () async {
      final reports = <String>[];
      final check = InstallCheck(
        marker: const UnavailableInstallMarker(),
        report: reports.add,
      );
      expect(await check.done, InstallState.cleared);
      expect(await _stored(), isEmpty);
      expect(reports, ['install marker not written (FileSystemException)']);
    });

    test('the default report names the step on the debug console, never a '
        'value', () {
      final printed = <String?>[];
      final saved = debugPrint;
      debugPrint = (message, {wrapWidth}) => printed.add(message);
      addTearDown(() => debugPrint = saved);
      reportInstallProblem('install marker not written (FileSystemException)');
      expect(printed, [
        'DJL_TRAVEL_INSTALL_CHECK: install marker not written '
            '(FileSystemException)',
      ]);
    });
  });

  group('ordering', () {
    test('no secure read or write happens before the check; the clear and '
        'the marker come first', () async {
      final log = <String>[];
      final marker = _Marker(log: log)..hold = Completer<void>();
      final storage = _LoggedStorage(log);
      final launch = _Launch(marker, storage: storage);
      launch.transport.on(
        'POST',
        '/v1/session',
        (_) => sessionJson('traveler_A'),
      );
      final started = launch.start();
      // A sign-in and a search that start before the check has finished.
      final signIn = launch.session.signIn('traveler_A');
      await pumpEventQueue();
      expect(log, ['marker.present']);
      expect(launch.session.restoring, isTrue);

      marker.hold!.complete();
      await started;
      expect(await signIn, isTrue);
      expect(log.take(3), ['marker.present', 'deleteAll', 'marker.mark']);
      final firstStoreCall = log.indexWhere(
        (e) => e.startsWith('read ') || e.startsWith('write '),
      );
      expect(firstStoreCall, greaterThan(log.indexOf('marker.mark')));
      // The sign-in made after the clear is kept.
      expect((await _stored()).keys, contains(_sessionKey));
      expect(launch.session.alias, 'traveler_A');
    });

    test(
      'a sign-out or a forgotten search before the check waits for it',
      () async {
        final log = <String>[];
        final marker = _Marker(marked: true, log: log)
          ..hold = Completer<void>();
        final launch = _Launch(marker, storage: _LoggedStorage(log));
        final cleared = launch.recents.clear();
        await pumpEventQueue();
        expect(log, ['marker.present']);
        marker.hold!.complete();
        await cleared;
        expect(log, ['marker.present', 'delete ${RecentSearches.storageKey}']);
      },
    );
  });

  group('the marker lives where an uninstall removes it', () {
    test('iOS: the Dart VM has no HOME, so the home is the parent of the '
        "app's tmp; the marker is in Application Support (never purged)", () {
      const container =
          '/Users/t/Library/Developer/CoreSimulator/Devices/D/data/Containers/'
          'Data/Application/A';
      expect(
        installMarkerPath(android: false, ios: true, temp: '$container/tmp'),
        '$container/Library/Application Support/djl.install-marker',
      );
      expect(
        installMarkerPath(android: false, ios: true, temp: '$container/tmp/'),
        '$container/Library/Application Support/djl.install-marker',
      );
      expect(
        installMarkerPath(
          android: false,
          ios: true,
          home: '/var/mobile/Containers/Data/Application/B',
          temp: '$container/tmp',
        ),
        '/var/mobile/Containers/Data/Application/B/Library/'
        'Application Support/djl.install-marker',
      );
      // Not the app's tmp: no place known (the check then fails safe).
      expect(
        installMarkerPath(android: false, ios: true, temp: '/private/var/x'),
        isNull,
      );
      expect(
        installMarkerPath(android: false, ios: true, temp: '/tmp'),
        isNull,
      );
      expect(installMarkerPath(android: false, ios: true), isNull);
    });

    test('Android keeps its no_backup marker', () {
      expect(
        installMarkerPath(
          android: true,
          ios: false,
          temp: '/data/user/0/app.djl.travel/cache',
        ),
        '/data/user/0/app.djl.travel/no_backup/djl.install-marker',
      );
    });

    test(
      'a file marker writes into a directory that does not exist yet',
      () async {
        final dir = await Directory.systemTemp.createTemp('djl-r9s');
        addTearDown(() => dir.delete(recursive: true));
        final marker = FileInstallMarker(
          File(
            '${dir.path}/Library/Application Support/'
            '${FileInstallMarker.fileName}',
          ),
        );
        expect(await marker.present(), isFalse);
        await marker.mark();
        expect(await marker.present(), isTrue);
        expect(await InstallCheck(marker: marker).done, InstallState.kept);
      },
    );

    test('off iOS and Android (tests, desktop) there is no check', () {
      expect(InstallCheck.forPlatform(), isNull);
    });
  });

  group('wiring', () {
    test('the recent searches share the session\'s check', () async {
      final check = InstallCheck(marker: _Marker());
      final session = TravelerSession(
        TravelApi(origin: Uri.parse(_origin), transport: FakeTransport().call),
        installCheck: check,
      );
      final services = AppServices.live(session);
      expect(services.recentSearches!.installCheck, same(check));
    });

    test('main() builds the session with the platform check before it runs '
        'the app and restores', () {
      for (final entry in ['lib/main.dart', 'lib/main_internal.dart']) {
        final launcher = File(entry).readAsStringSync();
        expect(launcher, contains("import 'standalone.dart';"));
        expect(launcher, contains('launchTravel('));
      }
      final main = File('lib/standalone.dart').readAsStringSync();
      final check = main.indexOf('InstallCheck.forPlatform()');
      final session = main.indexOf('installCheck: installCheck');
      final restore = main.indexOf('session.restore()');
      expect(check, greaterThan(0));
      expect(session, greaterThan(check));
      expect(restore, greaterThan(session));
    });

    test('the session and the recents write with the options the clear '
        'uses', () {
      for (final path in [
        'lib/core/traveler_session.dart',
        'lib/core/recent_searches.dart',
      ]) {
        final source = File(path).readAsStringSync();
        expect(source, contains('storage ?? appSecureStorage'), reason: path);
        expect(source, isNot(contains('const FlutterSecureStorage(')));
      }
    });
  });

  group('the app after a reinstall', () {
    for (final scale in [1.0, 2.0]) {
      for (final previous in [false, true]) {
        final name = previous ? 'a relaunch keeps' : 'a fresh install clears';
        testWidgets(
          '$name the traveler and recents (text ${scale}x)',
          (tester) async {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(
              tester.platformDispatcher.clearTextScaleFactorTestValue,
            );
            tester.view.devicePixelRatio = 1;
            tester.view.physicalSize = const Size(430, 1400);
            addTearDown(tester.view.resetDevicePixelRatio);
            addTearDown(tester.view.resetPhysicalSize);
            // The marker answers a frame late, as file IO does, so a read
            // that did not wait for the check would see the old session.
            final marker = _Marker(marked: previous)..hold = Completer<void>();
            final launch = _Launch(marker);
            final base = testServices(launch.session);
            final services = AppServices(
              session: launch.session,
              hotels: base.hotels,
              flights: base.flights,
              cars: base.cars,
              checkout: base.checkout,
              trips: base.trips,
              account: base.account,
              clock: _today,
              showDemoProfiles: true,
              recentSearches: launch.recents,
            );
            // What main() does: the check starts, the first frame is drawn,
            // and the session restores in the background.
            unawaited(launch.check.done);
            await tester.pumpWidget(TravelApp(services: services));
            unawaited(launch.session.restore());
            await tester.pump();
            await tester.pump();
            marker.hold!.complete();
            await tester.pumpAndSettle();
            if (!previous) {
              expect(find.text('Skip'), findsOneWidget);
              await tester.tap(find.text('Skip'));
              await tester.pumpAndSettle();
            }
            expect(find.text('Continue planning'), findsOneWidget);
            expect(
              find.text('Alpine fixture'),
              previous ? findsWidgets : findsNothing,
            );
            expect(
              launch.recents.entries.map((e) => e.place),
              previous ? ['Alpine fixture'] : isEmpty,
            );
            await tester.tap(find.text('Profile').last);
            await tester.pumpAndSettle();
            expect(
              find.text('Traveler A'),
              previous ? findsOneWidget : findsNothing,
            );
            expect(
              find.byKey(const ValueKey('sign-in-open')),
              previous ? findsNothing : findsOneWidget,
            );
            tester.platformDispatcher.clearTextScaleFactorTestValue();
          },
          variant: TargetPlatformVariant(const {
            TargetPlatform.iOS,
            TargetPlatform.android,
          }),
        );
      }
    }
  });
}
