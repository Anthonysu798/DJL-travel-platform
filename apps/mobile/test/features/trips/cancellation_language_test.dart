import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/ui/documents.dart' show plainText;
import 'package:djl_travel/ui/money.dart' show TierLine;
import 'package:djl_travel/ui/trips.dart' show RefundTracker, RefundStage;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import 'trip_fixtures.dart';

void main() {
  for (final locale in languageNames.keys) {
    final id = locale.toLanguageTag();
    final comma = id == 'es' || id == 'fr';
    final fee = comma ? 'USD 75,00' : 'USD 75.00';

    testWidgets(
      '$id announces the refund steps and the amount actually shown',
      (tester) async {
        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final copy =
            await tester.runAsync(() => delegates.first.load(locale))
                as TravelCopy;
        for (final stage in RefundStage.values) {
          final paid = stage == RefundStage.settled;
          final amount = paid ? 'USD 379.50' : 'USD 0.00';
          final cancelled = stage != RefundStage.cancelled;
          await tester.pumpWidget(
            MaterialApp(
              locale: locale,
              localizationsDelegates: delegates,
              supportedLocales: languageNames.keys,
              theme: TravelTheme.light(),
              home: Scaffold(
                body: SingleChildScrollView(
                  child: RefundTracker(
                    cancelled: cancelled,
                    stage: stage,
                    refundedMinor: paid ? 37950 : 0,
                    refunded: amount,
                    refundedRoom: 'USD 454.50',
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final spoken = [
            copy.text(
              cancelled ? 'Booking cancelled' : 'Cancellation requested',
            ),
            if (cancelled) copy.text('Refund pending'),
            if (paid) copy.text('Refund settled'),
            '${copy.text("Refunded")} ${copy.text(amount)}',
          ].join(', ');
          expect(find.text(copy.text(amount)), findsOneWidget);
          final label = find.bySemanticsLabel(spoken);
          expect(label, findsOneWidget);
          expect(
            tester
                .getSemantics(label)
                .getSemanticsData()
                .flagsCollection
                .isLiveRegion,
            isTrue,
          );
          expect(tester.takeException(), isNull);
        }
      },
    );

    testWidgets('$id nested widgets never rescale local prices', (
      tester,
    ) async {
      final copy =
          await tester.runAsync(() => delegates.first.load(locale))
              as TravelCopy;
      for (final amount in [
        'USD 75.00',
        'USD 0.05',
        'CAD 1,234.56',
        'EUR 12,345.60',
        'JPY 121,001',
        'USD 99,999,999.99',
      ]) {
        final price = copy.text(amount);
        expect(copy.text(price), price);
        expect(copy.text(copy.text('Pay $amount')), contains(price));
        expect(
          copy.text(
            copy.text('I accept the total of $amount and the booking terms.'),
          ),
          contains(price),
        );
      }
      expect(copy.text('USD 75.00'), fee);
    });

    testWidgets('$id explains the original fee, later charge and local deadline', (
      tester,
    ) async {
      final copy =
          await tester.runAsync(() => delegates.first.load(locale))
              as TravelCopy;
      await tester.pumpWidget(
        MaterialApp(
          locale: locale,
          supportedLocales: languageNames.keys,
          localizationsDelegates: delegates,
          home: const SizedBox(),
        ),
      );
      await tester.pumpAndSettle();
      const deadline = 'Mon, Jan 18, 2027 · 22:30 (Toronto time)';
      for (final line in [
        'USD 75.00 fee until $deadline',
        'USD 75.00 late fee until $deadline',
        'USD 75.00 late fee until pick-up at $deadline',
        'Free until $deadline',
      ]) {
        final translated = copy.text(line);
        expect(copy.text(translated), translated);
        expect(translated, contains('22:30'));
        expect(translated, contains(copy.text('Toronto')));
        if (!line.startsWith('Free')) expect(translated, contains(fee));
        if (id != 'en') {
          expect(
            translated,
            isNot(matches(RegExp(' fee|until |Toronto time|pick-up at'))),
          );
        }
      }
      for (final line in [
        'Free cancellation ended at $deadline.',
        'Free cancellation ended at $deadline. Get a fresh quote to see the current terms.',
        'The cancellation deadline passed at $deadline. Refresh status to see the current terms.',
      ]) {
        final translated = copy.text(line);
        expect(translated, contains('22:30'));
        expect(translated, contains(copy.text('Toronto')));
        if (id != 'en') {
          expect(
            translated,
            isNot(matches(RegExp('ended at|deadline passed|current terms'))),
          );
        }
      }
      final zones = copy.text('Times shown in Toronto time and Vancouver time');
      expect(zones, contains(copy.text('Toronto')));
      expect(zones, contains(copy.text('Vancouver')));
      if (id != 'en') {
        expect(zones, isNot(contains('Times shown in')));
        final fares = copy.text(
          'One-way economy fares on Jan 19, 2027 for one traveler, taxes included.',
        );
        expect(fares, isNot(contains('One-way economy')));
        expect(fares, contains('2027'));
        expect(fares, contains('19'));
        expect(
          copy.text('Depart 22:30 · Nonstop'),
          startsWith(copy.text('Depart')),
        );
        expect(
          copy.text('Outbound · YYZ to YVR'),
          isNot(contains('YYZ to YVR')),
        );
      }
      const policy =
          'Cancel before the deadline for a refund less a USD 75.00 fee.';
      for (final message in [
        policy,
        '$policy Pay USD 21.50 separately at the property.',
        'This rate is nonrefundable. Pay USD 21.50 separately at the property.',
        'Free cancellation until 24 hours before pick-up. After that, cancelling before pick-up costs USD 75.00. The deposit is held at the counter and is not charged online.',
      ]) {
        final translated = copy.text(message);
        expect(copy.text(translated), translated);
        if (id != 'en') {
          expect(
            translated,
            isNot(
              matches(
                RegExp(
                  'deadline|separately|property|nonrefundable|before pick-up|deposit is held',
                ),
              ),
            ),
          );
        }
        if (message.contains('75.00')) expect(translated, contains(fee));
        if (message.contains('21.50')) {
          expect(translated, contains(comma ? 'USD 21,50' : 'USD 21.50'));
        }
      }
    });

    testWidgets('$id receipt and quote show and read the same fee at 200%', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final session = await testSession(signedInAs: 'traveler_A');
      addTearDown(session.dispose);
      final stay = stayTrip();
      final trips = FakeTripsRepository(
        onGet: (_) async => stay,
        onCancellationQuote: (_) async => stayQuote(),
      );
      final copy =
          await tester.runAsync(() => delegates.first.load(locale))
              as TravelCopy;
      await tester.pumpWidget(
        AppScope(
          services: testServices(session, trips: trips),
          child: MaterialApp(
            locale: locale,
            localizationsDelegates: delegates,
            supportedLocales: languageNames.keys,
            theme: TravelTheme.light(),
            home: ReceiptPage(
              session: session,
              repository: trips,
              initial: stay,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final charge = comma ? 'USD 25,00' : 'USD 25.00';
      final refund = comma ? 'USD 461,00' : 'USD 461.00';
      Future<void> press(String name) async {
        final action = find.text(copy.text(name));
        await tester.ensureVisible(action);
        await tester.pumpAndSettle();
        expect(action.hitTestable(), findsOneWidget);
        await tester.tap(action);
        await tester.pumpAndSettle();
      }

      void checkFee() {
        final rows = find.descendant(
          of: find.byType(TierLine),
          matching: find.byType(Text),
        );
        expect(rows, findsWidgets);
        for (final row in tester.widgetList<Text>(rows)) {
          expect(plainText(row.data!), contains(charge));
          expect(row.semanticsLabel, contains(charge));
          expect(row.semanticsLabel, contains('15:00'));
        }
        expect(tester.takeException(), isNull);
      }

      await tester.scrollUntilVisible(
        find.text(copy.text("Review cancellation")),
        240,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      checkFee();
      await press('Review cancellation');
      checkFee();
      expect(find.text(charge), findsOneWidget);
      expect(find.text(refund), findsOneWidget);
      expect(find.text(copy.text('Confirm cancellation')), findsOneWidget);
      await press('Keep booking');
      expect(trips.cancels, isEmpty);
      expect(tester.takeException(), isNull);
    });
  }
}
