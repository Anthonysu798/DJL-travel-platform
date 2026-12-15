// Optional visual review. Run explicitly with flutter test test/profile_review.dart.
import 'dart:io';
import 'dart:ui' as ui;
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/icons.dart';
import 'goldens/harness.dart' show loadBrandFonts, precache;
import 'support/fakes.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadBrandFonts);
  for (final signed in [true, false]) {
    testWidgets('Render synthetic profile signed=$signed', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(375, 720);
      addTearDown(t.view.reset);
      final session = await testSession(
        signedInAs: signed ? 'traveler_A' : null,
      );
      final services = testServices(session);
      final frame = GlobalKey();
      await t.pumpWidget(
        RepaintBoundary(
          key: frame,
          child: TestApp(
            services: services,
            platform: TargetPlatform.iOS,
            home: Scaffold(
              body: AccountPage(
                session: session,
                repository: services.account,
                onInbox: () {},
              ),
            ),
          ),
        ),
      );
      await precache(t, [
        const AssetImage('assets/images/home/wing-clouds.webp'),
        const AssetImage('assets/images/home/profile-flight.webp'),
        const AssetImage('assets/images/home/profile-globe.webp'),
        for (final image in ['passport.webp', 'boarding.png', 'bag.webp'])
          ResizeImage(AssetImage('assets/images/home/$image'), width: 320),
        ResizeImage(
          const AssetImage('assets/images/home/pilot.png'),
          width: 320,
        ),
        ResizeImage(
          const AssetImage('assets/images/home/boarding.png'),
          width: 430,
        ),
      ]);
      Future<void> capture(String name) async {
        await t.pumpAndSettle();
        await t.runAsync(() async {
          final target =
              frame.currentContext!.findRenderObject() as RenderRepaintBoundary;
          final image = await target.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          final file = File('../../artifacts/local/profile-review/$name.png');
          file.parent.createSync(recursive: true);
          file.writeAsBytesSync(data!.buffer.asUint8List());
        });
      }

      Future<void> tap(String label) async {
        final target = find.text(label).first;
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pumpAndSettle();
      }

      if (!signed) {
        await capture('guest');
        await tap('Sign in');
        await capture('signin');
        return;
      }
      await capture('profile');
      await tap('Edit');
      await capture('edit');
      await t.tap(findTravelIcon(TravelIcons.camera));
      await capture('avatar');
      await t.tap(find.byKey(const ValueKey('avatar-boarding.png')));
      await capture('selected');
      await tap('Use avatar');
      await tap('+1');
      await capture('country');
      Navigator.of(t.element(find.text('Country or region'))).pop();
      await t.pumpAndSettle();
      await tap('Save changes');
      await capture('saved');
      await tap('Done');
      profileMode.value = 'Dark';
      await capture('dark');
      await tap('Edit');
      await tap('Save changes');
      await capture('dark-saved');
      await tap('Done');
      profileMode.value = 'Light';
      await t.pumpAndSettle();
      for (final label in [
        'Security',
        'Language',
        'Theme',
        'Haptic feedback',
        'Privacy policy',
        'Terms and conditions',
      ]) {
        await tap(label);
        await capture(label.split(' ').first);
        await t.tap(find.byTooltip('Back').first);
        await t.pumpAndSettle();
      }
    });
  }
}
