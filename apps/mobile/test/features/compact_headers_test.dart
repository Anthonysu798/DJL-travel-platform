import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/features/account/presentation/pages/profile_style.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fakes.dart';
import '../support/finders.dart' show keptText;
import '../support/text_scan.dart' show splitWords;

void main() {
  for (final language in languageNames.keys) {
    for (final (width, scale) in [(320.0, 3.12), (375.0, 2.0), (430.0, 1.0)]) {
      testWidgets(
        'Home and preference labels fit $language at width $width × $scale',
        (t) async {
          await t.runAsync(loadBrandFonts);
          t.view.devicePixelRatio = 1;
          t.view.physicalSize = Size(width, 2200);
          addTearDown(t.view.reset);
          t.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
          addTearDown(() => languagePreference.value = null);
          await t.runAsync(() => delegates.first.load(language));
          languagePreference.value = language;
          final services = testServices(await testSession());
          await t.pumpWidget(TravelApp(services: services));
          await t.pumpAndSettle();
          final context = t.element(find.byType(HomeShell));
          final copy = Localizations.of<TravelCopy>(context, TravelCopy)!;
          final greeting = find.text(copy.text('Good morning'));
          final title = keptText(copy.text('Continue planning'));
          final seeAll = find.descendant(
            of: find.ancestor(of: title, matching: find.byType(Row)).first,
            matching: find.text(copy.text('See all')),
          );
          expect(
            t.getRect(seeAll).left - t.getRect(title).right,
            greaterThanOrEqualTo(8),
          );
          expect(
            t.renderObject<RenderParagraph>(greeting).didExceedMaxLines,
            isFalse,
          );
          if (language.languageCode != 'zh') {
            for (final name in ['Popular destinations', 'Weekend drives']) {
              final label = find.text(copy.text(name));
              final paragraph = t.renderObject<RenderParagraph>(label);
              expect(splitWords(paragraph), isEmpty, reason: name);
            }
          }
          expect(t.takeException(), isNull);
          int taps = 0;
          final label = copy.text('Haptic feedback');
          final value = copy.text('Standard');
          await t.pumpWidget(
            MaterialApp(
              home: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: ProfileRow(
                    TravelIcons.haptics,
                    label,
                    () => taps++,
                    value: value,
                  ),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
          for (final caption in [label, value]) {
            final p = t.renderObject<RenderParagraph>(find.text(caption));
            expect(p.didExceedMaxLines, isFalse);
            if (language.languageCode != 'zh') expect(splitWords(p), isEmpty);
          }
          await t.tap(find.text(value));
          expect(taps, 1);
          expect(t.takeException(), isNull);
        },
      );
    }
  }
}
