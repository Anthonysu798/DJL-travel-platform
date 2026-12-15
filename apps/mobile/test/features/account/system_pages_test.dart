// Launch and system states (P6, docs/design/mobile.md 6.1, 6.16, PM
// decision 67): the bundled font licence, the configuration error card, the
// Unavailable page and Travel support.
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/features/account/launch.dart';
import 'package:djl_travel/features/account/presentation/pages/configuration_error_app.dart';
import 'package:djl_travel/features/account/presentation/pages/travel_support_page.dart';
import 'package:djl_travel/features/account/presentation/widgets/account_controls.dart';
import 'package:djl_travel/ui/ui.dart';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart';

const _message =
    'This build has no secure service address. Install an official build of DJL Travel.';

void main() {
  group('launch', () {
    tearDown(LicenseRegistry.reset);

    testWidgets('the bundled Geist licence joins the licence list', (
      tester,
    ) async {
      registerBundledLicenses();
      final entries = await tester.runAsync(
        () => LicenseRegistry.licenses.toList(),
      );
      final geist = entries!.where((entry) => entry.packages.contains('Geist'));
      expect(geist, hasLength(1));
      final text = geist.single.paragraphs.map((p) => p.text).join(' ');
      expect(text, contains('SIL OPEN FONT LICENSE'));
    });

    test('a bundle can stand in for the app bundle', () async {
      registerBundledLicenses(bundle: _FakeBundle('Licence text.'));
      final entries = await LicenseRegistry.licenses.toList();
      expect(entries.single.paragraphs.single.text, 'Licence text.');
    });

    test('without a build version the About row has nothing to show', () {
      expect(appVersion, isEmpty);
    });

    test('Android launch paths share the horizon mark and light glyphs', () {
      final styles = File(
        'android/app/src/main/res/values/styles.xml',
      ).readAsStringSync();
      final launch = RegExp(
        r'<style name="LaunchTheme"[^>]*>([\s\S]*?)</style>',
      ).firstMatch(styles)!.group(1)!;
      expect(
        launch,
        contains('"android:windowBackground">@drawable/travel_launch'),
      );
      expect(
        launch,
        contains('"android:windowSplashScreenBackground">@color/travel_splash'),
      );
      expect(launch, contains('"android:windowLightStatusBar">false'));
      expect(
        launch,
        contains('windowSplashScreenAnimatedIcon">@drawable/travel_horizon'),
      );
      final background = File(
        'android/app/src/main/res/drawable/travel_launch.xml',
      ).readAsStringSync();
      expect(background, contains('@color/travel_splash'));
      expect(background, contains('@drawable/travel_horizon'));
      final colors = File(
        'android/app/src/main/res/values/colors.xml',
      ).readAsStringSync();
      expect(colors, contains('<color name="travel_splash">#0E0E10</color>'));
    });
  });

  group('configuration error', () {
    testWidgets('a centred card on the desk with the Error Surface disc and '
        'the safe sentence as a polite live region, and no Retry', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(const ConfigurationErrorApp(message: _message));
      expect(find.text(_message), findsOneWidget);
      expect(find.byType(SystemErrorCard), findsOneWidget);
      expect(find.text('Retry'), findsNothing);
      expect(
        tester.getSemantics(find.text(_message)),
        containsSemantics(label: _message, isLiveRegion: true),
      );
      final card = tester.getSize(find.byType(DjlDocument));
      expect(card.width, lessThanOrEqualTo(SystemErrorCard.maxWidth));
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold));
      expect(scaffold.backgroundColor, DjlColor.desk);
      semantics.dispose();
    });

    testWidgets('on a tablet the card stays 520 wide and centred', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(1024, 768);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ConfigurationErrorApp(message: _message));
      final card = tester.getRect(find.byType(DjlDocument));
      expect(card.width, SystemErrorCard.maxWidth);
      expect(card.center.dx, closeTo(512, 1));
    });

    testWidgets('it holds at 200% text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(const ConfigurationErrorApp(message: _message));
      expect(tester.takeException(), isNull);
      expect(find.text(_message), findsOneWidget);
    });
  });

  group('Unavailable page', () {
    testWidgets('the title names the route; one neutral notice; Back is the '
        'only way out', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).pushNamed('/nowhere'),
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.byType(UnavailablePage), findsOneWidget);
      expect(
        tester.getSemantics(find.text('Unavailable')),
        containsSemantics(isHeader: true, namesRoute: true),
      );
      expect(
        tester.widget<InlineNotice>(find.byType(InlineNotice)).tone,
        DjlTone.neutral,
      );
      expect(find.byType(FilledButton), findsNothing);
      expect(find.byType(OutlinedButton), findsNothing);
      expect(backControl(), findsOneWidget);
      semantics.dispose();
    });
  });

  group('Travel support', () {
    testWidgets('a Read screen: the web lead and all offline topics, no '
        'contact channel', (tester) async {
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: const TravelSupportPage(),
        ),
      );
      expect(find.text('Travel support'), findsOneWidget);
      for (final topic in supportTopics) {
        expect(find.text(topic.title), findsOneWidget);
        expect(find.text(topic.body), findsOneWidget);
      }
      for (final channel in ['Chat', 'Call', 'Email us', 'Phone', 'Search']) {
        expect(find.textContaining(channel), findsNothing);
      }
    });

    testWidgets('it holds at 200% text', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: const TravelSupportPage(),
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });
}

class _FakeBundle extends CachingAssetBundle {
  _FakeBundle(this.text);

  final String text;

  @override
  Future<ByteData> load(String key) async =>
      ByteData.sublistView(Uint8List.fromList(text.codeUnits));

  @override
  Future<String> loadString(String key, {bool cache = true}) async => text;
}
