import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_languages/booking_help.dart';
import 'package:djl_travel/features/account/presentation/pages/travel_support_page.dart';
import 'package:djl_travel/features/trips/presentation/view_models/booking_help.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../goldens/harness.dart' show loadBrandFonts;
import '../../support/fakes.dart';
import '../../support/fixtures.dart';

void main() {
  for (final language in [
    const Locale('en'),
    const Locale('fr'),
    const Locale('es'),
  ]) {
    testWidgets(
      'compact ${language.languageCode} help keeps long words together at 200%',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.runAsync(loadBrandFonts);
        final copy =
            await tester.runAsync(() => delegates.first.load(language))
                as TravelCopy;
        await tester.pumpWidget(
          MaterialApp(
            locale: language,
            localizationsDelegates: delegates,
            supportedLocales: languageNames.keys,
            home: const TravelSupportPage(),
          ),
        );
        await tester.pumpAndSettle();
        final broken = <String>{};
        for (final topic in supportTopics) {
          for (final raw in [topic.title, topic.body]) {
            final words = copy.text(raw);
            final message = find.text(words);
            await tester.ensureVisible(message);
            await tester.pumpAndSettle();
            final paragraph = tester.renderObject<RenderParagraph>(message);
            for (final word in RegExp(
              r'[\p{Letter}]{7,}',
              unicode: true,
            ).allMatches(words)) {
              final boxes = paragraph.getBoxesForSelection(
                TextSelection(baseOffset: word.start, extentOffset: word.end),
              );
              if (boxes.map((box) => box.top.round()).toSet().length > 1) {
                broken.add(word[0]!);
              }
            }
          }
        }
        expect(broken, isEmpty);
        expect(tester.takeException(), isNull);
      },
    );
  }
  for (final language in languageNames.keys) {
    testWidgets('support can open from Profile with large text in $language', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(375, 667);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(() => languagePreference.value = null);
      await tester.runAsync(() => delegates.first.load(language));
      languagePreference.value = language;
      await tester.pumpWidget(
        TravelApp(services: testServices(await testSession())),
      );
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(HomeShell));
      final copy = Localizations.of<TravelCopy>(context, TravelCopy)!;
      expect(copy.locale, language);
      await tester.tap(find.text(copy.text('Profile')).last);
      await tester.pumpAndSettle();
      final help = find.text(copy.text('Help with a booking'));
      // Profile lazily builds the help group after the taller localized
      // rows above it enter the viewport.
      for (var step = 0; step < 10 && help.evaluate().isEmpty; step++) {
        await tester.drag(find.byType(ListView).first, const Offset(0, -280));
        await tester.pumpAndSettle();
      }
      await Scrollable.ensureVisible(tester.element(help), alignment: .45);
      await tester.pumpAndSettle();
      await tester.tap(help.hitTestable());
      await tester.pumpAndSettle();
      expect(find.byType(TravelSupportPage), findsOneWidget);
      for (final answer in BookingHelpTopic.values) {
        final text = find.text(copy.text(answer.body));
        expect(text, findsOneWidget);
        await Scrollable.ensureVisible(tester.element(text), alignment: .3);
        await tester.pumpAndSettle();
        expect(tester.getRect(text).left, greaterThanOrEqualTo(0));
        expect(tester.getRect(text).right, lessThanOrEqualTo(375));
      }
      expect(tester.takeException(), isNull);
    });
  }

  test(
    'receipt guidance never implies issuance or a refund for pending payment',
    () {
      expect(
        receiptTopic(trip(kind: 'flight', status: 'pending')),
        BookingHelpTopic.pending,
      );
      expect(
        receiptTopic(trip(kind: 'flight', status: 'ticketed')),
        BookingHelpTopic.checkIn,
      );
      expect(
        receiptTopic(trip(kind: 'car', status: 'confirmed')),
        BookingHelpTopic.carReturn,
      );
      expect(
        receiptTopic(trip(kind: 'hotel', status: 'confirmed')),
        BookingHelpTopic.receipt,
      );
      expect(
        receiptTopic(trip(kind: 'car', status: 'cancelled')),
        BookingHelpTopic.refund,
      );
      expect(
        receiptTopic(trip(kind: 'flight', status: 'recovery_required')),
        BookingHelpTopic.pending,
      );
    },
  );
  testWidgets(
    'all six offline answers are readable on a small screen at 200%',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        TestApp(
          services: testServices(await testSession()),
          home: const TravelSupportPage(),
        ),
      );
      expect(supportTopics, hasLength(6));
      for (final entry in BookingHelpTopic.values) {
        final answer = find.text(entry.body);
        await tester.ensureVisible(answer);
        await tester.pumpAndSettle();
        expect(answer, findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      expect(find.textContaining('Chat'), findsNothing);
      expect(find.textContaining('agent'), findsNothing);
    },
  );
}
