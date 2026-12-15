import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../support/booking_journey.dart';

void main() {
  test('resolves regional preferences and Chinese scripts', () {
    expect(
      resolveLanguage([
        const Locale('zh', 'HK'),
      ], languageNames.keys).scriptCode,
      'Hant',
    );
    expect(
      resolveLanguage([
        const Locale('xx'),
        const Locale('fr', 'CA'),
      ], languageNames.keys).languageCode,
      'fr',
    );
  });
  for (final lang in languageNames.keys.skip(1)) {
    testWidgets(
      'renders the hotel, flight and car search in ${lang.toLanguageTag()}',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2856);
        tester.view.devicePixelRatio = 3;
        addTearDown(tester.view.reset);
        addTearDown(() => languagePreference.value = null);
        // Large translation assets are decoded on an isolate outside the fake test clock.
        await tester.runAsync(() => delegates.first.load(lang));
        languagePreference.value = lang;
        await launchJourneyApp(tester);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final context = tester.element(find.byType(Scaffold).first);
        final copy = Localizations.of<TravelCopy>(context, TravelCopy)!;
        expect(copy.locale, lang);
        for (final word in ['Flights', 'Cars', 'Hotels']) {
          expect(copy.text(word), isNot(word));
          expect(find.text(copy.text(word)), findsWidgets);
        }
        expect(copy.text('Flights from YVR to YYC'), contains('YVR'));
        expect(
          copy.text('Flights from YVR to YYC'),
          isNot(contains('Flights from')),
        );
        expect(copy.text('USD 21.43'), contains('USD'));
        final fee = copy.text('One-way fee USD 75.00');
        expect(fee, isNot(contains('One-way fee')));
        expect(fee, contains(copy.text('USD 75.00')));
        expect(copy.text('USD 15.00 fee'), isNot(contains(' fee')));
        final cutoff = copy.text('Until Wed, Feb 3, 2027 · 10:00 (Toronto)');
        expect(cutoff, isNot(contains('Until')));
        expect(cutoff, contains('10:00'));
        expect(copy.text('Drop-off time'), isNot(contains('弃机')));
        expect(copy.text('Drop-off time'), isNot(contains('棄機')));
        expect(copy.text('1 passenger'), isNot('1 passenger'));
        await tester.tap(find.text(copy.text('Cars')).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.text(copy.text('Flights')).first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      },
    );
  }
}
