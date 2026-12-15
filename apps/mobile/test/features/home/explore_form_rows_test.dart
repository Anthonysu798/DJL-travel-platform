// The compact Home ticket and the expanded editor use the same application
// state. Check geometry, assistive input, errors and the active product.
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/validation/field_rules.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/features/home/presentation/widgets/home_stay_form.dart';
import 'package:djl_travel/features/hotels/presentation/pages/hotels_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import '../../goldens/harness.dart' show loadBrandFonts;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/icons.dart';

const _width = 430.0;

Future<void> _pump(
  WidgetTester tester, {
  TargetPlatform? platform,
  double textScale = 1,
  double width = _width,
  bool disableAnimations = false,
  bool highContrast = false,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 3000);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  final services = testServices(await testSession());
  await tester.pumpWidget(
    TestApp(
      services: services,
      platform: platform,
      disableAnimations: disableAnimations,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            highContrast: highContrast,
          ),
          child: HomeShell(services: services),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Any box painted with the raised shadow or the stub's Desk fill around
/// [of]: the card the form used to sit in.
Finder _cardAround(Finder of) => find.ancestor(
  of: of,
  matching: find.byWidgetPredicate((widget) {
    final decoration = switch (widget) {
      Container(:final decoration) => decoration,
      DecoratedBox(:final decoration) => decoration,
      AnimatedContainer(:final decoration) => decoration,
      _ => null,
    };
    return decoration is BoxDecoration &&
        (decoration.boxShadow == DjlShadow.raised ||
            decoration.color == DjlColor.stub);
  }),
);

Finder _pill(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(DjlPill)).first;
Finder _tab(String label) =>
    find.ancestor(of: vertical(label), matching: find.byType(InkWell)).first;
Finder _ticket() => find.byKey(const ValueKey('home-ticket'));
Finder _submit(String label) =>
    find.ancestor(of: find.text(label), matching: find.byType(Pressable)).first;
Finder _marker(String product) => find.descendant(
  of: _tab(product),
  matching: find.byType(AnimatedContainer),
);

void main() {
  for (final width in [320.0, 360.0, 375.0, 402.0]) {
    testWidgets('airport labels and swaps stay whole at $width', (
      tester,
    ) async {
      await tester.runAsync(loadBrandFonts);
      await _pump(tester, width: width);
      await tester.tap(vertical('Flights'));
      await tester.pumpAndSettle();
      for (final swap in [false, true]) {
        if (swap) {
          await tester.tap(
            find.byTooltip('Swap departure and arrival airports'),
          );
          await tester.pumpAndSettle();
        }
        for (final label in ['From', 'To']) {
          final target = cell(label);
          final field = tester.widget<CompactField>(target);
          final code = field.value.split(' · ').first;
          final name = field.value.split(' · ').last;
          expect(tester.getSemantics(target).label, contains(code));
          expect(tester.getSemantics(target).label, contains(name));
          final text = find.descendant(
            of: target,
            matching: find.byType(RichText),
          );
          final values = <String>[];
          for (final element in text.evaluate()) {
            final para = element.renderObject! as RenderParagraph;
            expect(
              para.didExceedMaxLines,
              isFalse,
              reason: '${field.value} must not be cut off in $width',
            );
            values.add(para.text.toPlainText());
          }
          expect(values.join(' ').replaceAll('\u00a0', ' '), contains(code));
          expect(values.join(' ').replaceAll('\u00a0', ' '), contains(name));
        }
      }
      expect(tester.takeException(), isNull);
    });
  }

  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    final target = platform == TargetPlatform.iOS
        ? DjlSpace.targetIos
        : DjlSpace.targetAndroid;
    group('${platform.name} compact booking controls', () {
      for (final product in ['Hotels', 'Flights', 'Cars']) {
        testWidgets(
          '$product keeps one surface, editable rows and a full-width submit',
          (tester) async {
            await _pump(tester, platform: platform);
            await tester.tap(vertical(product));
            await tester.pumpAndSettle();
            final action = _submit('Search ${product.toLowerCase()}');
            final form = tester.widget<CompactSearch>(
              find.byType(CompactSearch),
            );
            final header = tester.getRect(_tab(product));
            final section = tester.getRect(_ticket());
            final bounds = tester.getRect(find.byType(CompactSearch));
            final location = tester.getRect(find.byWidget(form.location));
            final dates = tester.getRect(find.byWidget(form.dates));
            final party = tester.getRect(find.byWidget(form.party));
            final submit = tester.getRect(action);
            expect(section.top, lessThanOrEqualTo(header.top));
            expect(header.bottom, lessThan(location.top));
            expect(location.bottom, lessThan(dates.top));
            expect(dates.bottom, lessThan(party.top));
            expect(party.bottom, lessThan(submit.top));
            expect(submit.bottom, lessThan(section.bottom));
            for (final rect in [location, dates, party, submit]) {
              expect(rect.height, greaterThanOrEqualTo(target));
              expect(rect.width, closeTo(bounds.width, .1));
              expect(rect.left, closeTo(bounds.left, .1));
            }
            expect(form.busy, isFalse);
            expect(form.onSubmit, isNotNull);
            expect(
              tester.getSemantics(action),
              containsSemantics(isButton: true, isEnabled: true),
            );
            expect(
              find.descendant(
                of: action,
                matching: findTravelIcon(TravelIcons.search),
              ),
              findsOneWidget,
            );
            expect(
              find.descendant(
                of: _ticket(),
                matching: find.byType(CompactField),
              ),
              findsNWidgets(product == 'Hotels' ? 4 : 5),
            );
            for (final e in find.byType(CompactField).evaluate()) {
              final box = tester.getRect(find.byWidget(e.widget));
              expect(box.width, greaterThanOrEqualTo(target));
              expect(box.height, greaterThanOrEqualTo(target));
            }
            expect(tester.takeException(), isNull);
          },
        );
      }
      testWidgets(
        'switching product keeps the live hotel state and exactly one selected choice',
        (tester) async {
          await _pump(tester, platform: platform);
          final original = tester
              .widget<HomeStayForm>(find.byType(HomeStayForm))
              .searches
              .hotels;
          original.setDestination('Halifax');
          await tester.pumpAndSettle();
          for (final product in ['Flights', 'Cars', 'Hotels']) {
            await tester.tap(vertical(product));
            await tester.pump();
            expect(find.byType(CompactSearch), findsOneWidget);
            await tester.pumpAndSettle();
            for (final name in ['Hotels', 'Flights', 'Cars']) {
              final active = product == name;
              expect(
                tester.getSemantics(vertical(name)),
                containsSemantics(
                  label: name,
                  isButton: true,
                  isSelected: active,
                ),
              );
              final line = tester.getRect(_marker(name));
              expect(line.width, active ? greaterThan(0) : equals(0));
            }
          }
          expect(
            tester
                .widget<HomeStayForm>(find.byType(HomeStayForm))
                .searches
                .hotels,
            same(original),
          );
          expect(
            tester.widget<CompactField>(cell('Destination')).value,
            'Halifax',
          );
        },
      );
      testWidgets('keyboard focus and Enter select the requested product', (
        tester,
      ) async {
        await _pump(tester, platform: platform);
        final focus = Focus.of(tester.element(vertical('Flights')));
        focus.requestFocus();
        await tester.pumpAndSettle();
        expect(focus.hasPrimaryFocus, isTrue);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
        expect(find.text('Search flights'), findsOneWidget);
        expect(
          tester.getSemantics(vertical('Flights')),
          containsSemantics(isSelected: true),
        );
        expect(focus.hasPrimaryFocus, isTrue);
      });
      for (final scale in [2.0, 3.12]) {
        testWidgets(
          'dates and airport controls reflow at $scale on a 320-wide phone',
          (tester) async {
            await _pump(
              tester,
              width: 320,
              textScale: scale,
              platform: platform,
            );
            for (final label in ['Hotels', 'Flights', 'Cars']) {
              await tester.tap(vertical(label));
              await tester.pumpAndSettle();
              final fields = find.byType(CompactField);
              for (var i = 0; i < fields.evaluate().length; i++) {
                final rect = tester.getRect(fields.at(i));
                expect(rect.width, greaterThanOrEqualTo(target));
                expect(rect.height, greaterThanOrEqualTo(target));
                expect(rect.left, greaterThanOrEqualTo(0));
                expect(rect.right, lessThanOrEqualTo(320));
                if (i > 0) {
                  expect(
                    rect.top,
                    greaterThanOrEqualTo(
                      tester.getRect(fields.at(i - 1)).bottom,
                    ),
                  );
                }
              }
              expect(tester.takeException(), isNull);
            }
          },
        );
      }
      testWidgets('reduced motion settles the new selection without a slide', (
        tester,
      ) async {
        await _pump(tester, platform: platform, disableAnimations: true);
        await tester.tap(vertical('Cars'));
        await tester.pump();
        expect(
          tester.widget<AnimatedContainer>(_marker('Cars')).duration,
          Duration.zero,
        );
        expect(tester.getRect(_marker('Cars')).width, greaterThan(0));
        expect(find.text('Search cars'), findsOneWidget);
      });
      testWidgets(
        'missing destination has one live error directly above submit',
        (tester) async {
          await _pump(tester, platform: platform);
          final form = tester.widget<HomeStayForm>(find.byType(HomeStayForm));
          form.searches.hotels.setDestination('');
          await tester.pumpAndSettle();
          await tester.tap(_submit(hotelSearchLabel));
          await tester.pumpAndSettle();
          expect(
            form.searches.hotels.errors['destination'],
            FieldMessages.destinationMissing,
          );
          final error = find.bySemanticsLabel(
            'Error: ${FieldMessages.destinationMissing}',
          );
          expect(error, findsOneWidget);
          expect(
            tester.getSemantics(error).flagsCollection.isLiveRegion,
            isTrue,
          );
          expect(
            tester.getRect(error).bottom,
            lessThanOrEqualTo(tester.getRect(_submit(hotelSearchLabel)).top),
          );
        },
      );
      testWidgets(
        'increased contrast keeps the booking surface opaque above the photograph',
        (tester) async {
          await _pump(tester, platform: platform, highContrast: true);
          final color =
              (tester.widget<AnimatedContainer>(_ticket()).decoration!
                      as BoxDecoration)
                  .color!;
          expect(color.a, 1);
          expect(
            find.descendant(
              of: _ticket(),
              matching: find.byType(BackdropFilter),
            ),
            findsNothing,
          );
          expect(_submit(hotelSearchLabel).hitTestable(), findsOneWidget);
        },
      );
    });
  }
  testWidgets('shown alone (and in the sheet over the results) the ticket '
      'keeps its landmark at its head, over the same rows, with no card', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(_width, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final semantics = tester.ensureSemantics();
    final services = testServices(await testSession());
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Scaffold(
          body: HotelsPage(repository: services.hotels, clock: services.clock),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final ticket = find.byType(SearchTicket);
    expect(
      find.descendant(of: ticket, matching: find.text('Find a stay')),
      findsOneWidget,
    );
    expect(
      tester.getSemantics(find.text('Find a stay')),
      containsSemantics(isHeader: true),
    );
    expect(_cardAround(cell('Destination')), findsNothing);
    final button = tester.getRect(_pill(hotelSearchLabel));
    expect(button.width, tester.getRect(ticket).width);
    expect(tester.getRect(cell('Guests')).bottom, lessThan(button.top));
    semantics.dispose();
  });
}
