// The profile editor: choosing an avatar, restoring the default, a photo
// from the library that is cancelled or unreadable, a stored photo that
// cannot be decoded, the calling code, the date of birth, and a save that
// cannot reach secure storage.
import 'dart:convert';
import 'dart:io';

import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';

const _picker = MethodChannel('plugins.flutter.io/image_picker');

void main() {
  late TravelerSession session;
  late LocalProfile profile;
  String? picked;

  setUp(() {
    picked = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, (call) async => picked);
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_picker, null);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1600);
    addTearDown(tester.view.reset);
    session = await testSession(signedInAs: 'traveler_A');
    profile = LocalProfile.of(session);
    await profile.read();
    await tester.pumpWidget(
      TestApp(
        services: testServices(session),
        home: Scaffold(body: ProfileEditor(profile)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> photoSheet(WidgetTester tester) async {
    await tester.tap(find.bySemanticsLabel('Change photo').first);
    await tester.pumpAndSettle();
    expect(find.text('Profile photo'), findsOneWidget);
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    final target = find.text(text).last;
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('choosing an avatar, then restoring the default', (tester) async {
    await pump(tester);
    await photoSheet(tester);
    await tester.tap(find.byKey(const ValueKey('avatar-passport.webp')));
    await tester.pumpAndSettle();
    await tapText(tester, 'Use avatar');
    expect(find.text('Profile photo'), findsNothing);
    final portrait = tester.widget<Portrait>(find.byType(Portrait).first);
    expect(portrait.avatar, 'passport.webp');

    await photoSheet(tester);
    await tapText(tester, 'Restore default');
    expect(
      tester.widget<Portrait>(find.byType(Portrait).first).avatar,
      avatars.first,
    );
  });

  testWidgets('a cancelled library pick changes nothing; an unreadable '
      'photo asks for another', (tester) async {
    await pump(tester);
    await photoSheet(tester);
    await tapText(tester, 'Choose from photos');
    expect(
      find.text('Choose a smaller photo or try another image.'),
      findsNothing,
    );

    final dir = Directory.systemTemp.createTempSync('djl-profile-test');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/not-an-image.jpg')
      ..writeAsBytesSync(utf8.encode('synthetic, not an image'));
    picked = file.path;
    await photoSheet(tester);
    await tester.tap(find.text('Choose from photos').last);
    final error = find.text('Choose a smaller photo or try another image.');
    for (var i = 0; i < 20 && error.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(
      find.text('Choose a smaller photo or try another image.'),
      findsOneWidget,
    );
  });

  testWidgets('a stored photo that cannot be decoded shows the default', (
    tester,
  ) async {
    for (final stored in ['not base64 !!', base64Encode(utf8.encode('x'))]) {
      await tester.pumpWidget(
        MaterialApp(home: Center(child: Portrait(stored))),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(Image), findsWidgets);
    }
  });

  testWidgets('the calling code and the date of birth are chosen from '
      'their pickers', (tester) async {
    await pump(tester);
    await tapText(tester, '+1');
    await tester.enterText(find.byType(TextField).last, 'Belize');
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('Belize').last);
    await tester.pumpAndSettle();
    expect(find.text('+501'), findsOneWidget);

    await tapText(tester, 'Select date');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(find.text('Select date'), findsNothing);
  });

  testWidgets('a save after the traveler changed says it could not save', (
    tester,
  ) async {
    await pump(tester);
    await session.signOut();
    await tapText(tester, 'Save changes');
    expect(
      find.text('Could not save to secure storage. Try again.'),
      findsOneWidget,
    );
  });
}
