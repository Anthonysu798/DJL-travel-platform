// Account and sign-in on the F1d components (P6, docs/design/mobile.md 6.2,
// 6.14, 7.1 and 7.4, PM decision 66): the password visibility button as the
// field's own suffix, helpers carried as the field's hint, every line of a
// form sheet as its own node, the busy Sign out row announced as disabled
// with the busy ring, Retry stacking inside the saved-details notice, and
// inline glyphs that grow with the text. Each rule is tested where it holds
// and where it must not.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/account/presentation/pages/travel_support_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fake_transport.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import '../../support/icons.dart';
import '../../goldens/harness.dart' show loadBrandFonts;
import 'account_driver.dart';

const _helper =
    'At least 15 characters. A short phrase of unrelated words works well.';
const _documentHelper = 'As shown on the travel document';

void _size(WidgetTester tester, Size size) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
}

void _textScale(WidgetTester tester, double scale) {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Whether any node above [node] is a text field: a field that holds other
/// lines of the form as its children.
bool _underTextField(SemanticsNode node) {
  for (var parent = node.parent; parent != null; parent = parent.parent) {
    if (parent.getSemanticsData().flagsCollection.isTextField) return true;
  }
  return false;
}

void main() {
  group('sign-in sheet', () {
    late FakeTransport transport;
    late TravelerSession session;

    Future<void> pumpSheet(
      WidgetTester tester, {
      bool createAccount = false,
      Size size = const Size(420, 1400),
    }) async {
      _size(tester, size);
      transport = FakeTransport();
      session = await testSession(transport: transport);
      await tester.pumpWidget(
        TestApp(
          services: testServices(session),
          home: Scaffold(
            body: ListView(children: [TravelerSignIn(session: session)]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await openSignIn(tester, createAccount: createAccount);
    }

    testWidgets('the visibility button is the password field\'s own suffix, '
        'drawn inside the field by the field', (tester) async {
      await pumpSheet(tester);
      final button = find.ancestor(
        of: find.byTooltip('Show password'),
        matching: find.byType(IconButton),
      );
      expect(
        find.descendant(of: fieldBlock('Password'), matching: button),
        findsOneWidget,
      );
      // Denied: no follower drawn over the field from outside it.
      expect(
        find.descendant(
          of: find.byType(SignInPage),
          matching: find.byType(CompositedTransformFollower),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: fieldBlock('Email'), matching: button),
        findsNothing,
      );
    });

    testWidgets('at 200% text the button stays inside the field and still '
        'toggles', (tester) async {
      _textScale(tester, 2);
      await pumpSheet(tester);
      expect(tester.takeException(), isNull);
      final fieldBox = tester.getRect(field('Password'));
      final buttonBox = tester.getRect(
        find.ancestor(
          of: find.byTooltip('Show password'),
          matching: find.byType(IconButton),
        ),
      );
      expect(fieldBox.contains(buttonBox.center), isTrue);
      expect(buttonBox.right, lessThanOrEqualTo(fieldBox.right));
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(tester.widget<TextField>(field('Password')).obscureText, isFalse);
    });

    testWidgets('create mode: the helper is the password field\'s hint, '
        'read with the field and not as a line of its own', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpSheet(tester, createAccount: true);
      final password = tester.getSemantics(field('Password'));
      expect(
        password,
        containsSemantics(isTextField: true, label: 'Password', hint: _helper),
      );
      // The visible helper is read as the field's hint only, never as a
      // line of its own or as part of another node's label.
      expect(find.bySemanticsLabel(RegExp('A short phrase')), findsNothing);
      semantics.dispose();
    });

    testWidgets('denied: sign-in mode has no helper, and an error replaces it '
        'as the hint in create mode', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpSheet(tester);
      expect(find.text(_helper), findsNothing);
      expect(tester.getSemantics(field('Password')).hint, isEmpty);
      final switchPill = find.descendant(
        of: find.byType(SignInPage),
        matching: find.widgetWithText(OutlinedButton, 'Create account'),
      );
      await tester.ensureVisible(switchPill);
      await tester.tap(switchPill);
      await tester.pumpAndSettle();
      await tester.enterText(field('Email'), 'traveler@example.com');
      await tester.enterText(field('Password'), 'pebble');
      await tester.tap(signInPrimary(createAccount: true));
      await tester.pumpAndSettle();
      expect(
        find.text('Use at least 15 characters: 9 more to go.'),
        findsOneWidget,
      );
      expect(find.text(_helper), findsNothing);
      expect(
        tester.getSemantics(field('Password')).hint,
        isNot(contains('A short phrase')),
      );
      semantics.dispose();
    });

    testWidgets('every line of the sheet is its own node, and no field holds '
        'the rest of the form', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpSheet(tester);
      for (final line in [
        signInLead,
        'or use a test traveler',
        'Test profiles with sample trips. No password needed.',
      ]) {
        final node = tester.getSemantics(find.text(line));
        expect(node, matchesSemantics(label: line));
        expect(node.childrenCount, 0);
        expect(_underTextField(node), isFalse);
      }
      final title = tester.getSemantics(
        find
            .descendant(
              of: find.byType(SignInPage),
              matching: find.text('Sign in'),
            )
            .first,
      );
      expect(
        title,
        matchesSemantics(label: 'Sign in', isHeader: true, namesRoute: true),
      );
      // Denied: the heading is never inside a field's node, and the email
      // field holds nothing.
      expect(_underTextField(title), isFalse);
      expect(tester.getSemantics(field('Email')).childrenCount, 0);
      semantics.dispose();
    });
  });

  group('saved details editor', () {
    Future<void> pumpEditor(WidgetTester tester) async {
      _size(tester, const Size(420, 1200));
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            session,
            account: FakeAccountRepository(
              onLoad: () async => const Account(
                saved: true,
                name: 'Example Traveler',
                email: 'traveler@example.com',
              ),
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      AppNavigator.push(context, const SavedDetailsRoute()),
                  child: const Text('Open details'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
      await openDetailsEditor(tester);
    }

    testWidgets('the name helper is the name field\'s hint, in a node of its '
        'own apart from the heading', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpEditor(tester);
      final name = tester.getSemantics(field('Traveler name'));
      expect(
        name,
        containsSemantics(
          isTextField: true,
          label: 'Traveler name',
          hint: _documentHelper,
        ),
      );
      expect(name.childrenCount, 0);
      final heading = tester.getSemantics(
        find.descendant(
          of: detailsEditor(),
          matching: find.text('Traveler details'),
        ),
      );
      expect(_underTextField(heading), isFalse);
      expect(heading.id, isNot(name.id));
      semantics.dispose();
    });

    testWidgets('denied: a name error replaces the helper as the hint', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpEditor(tester);
      await tester.enterText(field('Traveler name'), '');
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(find.text(_documentHelper), findsNothing);
      expect(
        tester.getSemantics(field('Traveler name')).hint,
        isNot(contains(_documentHelper)),
      );
      semantics.dispose();
    });
  });

  group('Sign out', () {
    late FakeTransport transport;
    late TravelerSession session;

    Future<void> pumpAccount(
      WidgetTester tester, {
      bool disableAnimations = false,
    }) async {
      _size(tester, const Size(420, 1200));
      transport = FakeTransport();
      session = await testSession(
        transport: transport,
        signedInAs: 'traveler_K3J9QX',
      );
      final repository = FakeAccountRepository();
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, account: repository),
          disableAnimations: disableAnimations,
          home: Scaffold(
            body: ListenableBuilder(
              listenable: session,
              builder: (context, _) => AccountPage(
                key: ValueKey(session.generation),
                session: session,
                repository: repository,
                version: '',
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder row() => find
        .ancestor(of: find.text('Sign out'), matching: find.byType(Pressable))
        .first;

    /// Confirms Sign out and leaves the session changing.
    Future<Completer<Map<String, dynamic>>> startSignOut(
      WidgetTester tester,
    ) async {
      final ended = Completer<Map<String, dynamic>>();
      transport.on('DELETE', '/v1/session', (_) => ended.future);
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Sign out'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(session.changing, isTrue);
      return ended;
    }

    testWidgets('at rest the row is an enabled button', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAccount(tester);
      expect(
        tester.getSemantics(row()),
        containsSemantics(
          label: 'Sign out',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasTapAction: true,
        ),
      );
      expect(find.byType(BusyRing), findsNothing);
      semantics.dispose();
    });

    testWidgets('denied: while signing out it stays a button announced as '
        'disabled, with no tap, and a tap asks nothing', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpAccount(tester);
      final ended = await startSignOut(tester);
      expect(
        tester.getSemantics(row()),
        containsSemantics(
          label: 'Sign out',
          isButton: true,
          hasEnabledState: true,
          isEnabled: false,
          hasTapAction: false,
        ),
      );
      expect(
        find.descendant(of: row(), matching: find.byType(BusyRing)),
        findsOneWidget,
      );
      await tester.tap(find.text('Sign out'), warnIfMissed: false);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byType(AlertDialog), findsNothing);
      ended.complete(<String, dynamic>{});
      await tester.pumpAndSettle();
      expect(session.alias, isNull);
      semantics.dispose();
    });

    testWidgets('the busy ring turns, in Error like the row', (tester) async {
      await pumpAccount(tester);
      final ended = await startSignOut(tester);
      final ring = tester.widget<CircularProgressIndicator>(
        find.descendant(
          of: row(),
          matching: find.byType(CircularProgressIndicator),
        ),
      );
      expect(ring.value, isNull);
      expect(ring.color, DjlColor.error);
      ended.complete(<String, dynamic>{});
      await tester.pumpAndSettle();
    });

    testWidgets('denied: under reduced motion the ring never turns', (
      tester,
    ) async {
      await pumpAccount(tester, disableAnimations: true);
      final ended = await startSignOut(tester);
      final ring = tester.widget<CircularProgressIndicator>(
        find.descendant(
          of: row(),
          matching: find.byType(CircularProgressIndicator),
        ),
      );
      expect(ring.value, BusyRing.stillValue);
      ended.complete(<String, dynamic>{});
      await tester.pumpAndSettle();
    });

    for (final (scale, side) in [(1.0, 18.0), (1.3, 23.4), (2.0, 27.0)]) {
      testWidgets('at ${(scale * 100).round()}% text the ring is $side pt '
          '(inline, capped at 1.5x)', (tester) async {
        _textScale(tester, scale);
        await pumpAccount(tester);
        final ended = await startSignOut(tester);
        final size = tester.getSize(
          find.descendant(of: row(), matching: find.byType(BusyRing)),
        );
        expect(size.width, closeTo(side, .01));
        expect(size.height, closeTo(side, .01));
        ended.complete(<String, dynamic>{});
        await tester.pumpAndSettle();
      });
    }
  });

  group('saved details load failure', () {
    // With Geist's own metrics, as on a device: whether Retry fits beside
    // the sentence depends on the real width of its label.
    Future<void> pumpRefused(WidgetTester tester, Size size) async {
      await tester.runAsync(loadBrandFonts);
      _size(tester, size);
      var loads = 0;
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(
            session,
            account: FakeAccountRepository(
              onLoad: () async {
                if (loads++ == 0) {
                  throw TravelFailure.fromResponse(429, {
                    'error': {'code': 'RATE_LIMITED', 'message': 'x'},
                  }, retryAfter: '20');
                }
                return const Account(saved: false);
              },
            ),
          ),
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () =>
                      AppNavigator.push(context, const SavedDetailsRoute()),
                  child: const Text('Open details'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open details'));
      await tester.pumpAndSettle();
    }

    RenderFitRow fitRow(WidgetTester tester) => tester.renderObject(
      find.descendant(
        of: find.byType(InlineNotice),
        matching: find.byType(FitRow),
      ),
    );

    testWidgets('on a wide screen Retry sits beside the sentence', (
      tester,
    ) async {
      await pumpRefused(tester, const Size(900, 1200));
      expect(fitRow(tester).isStacked, isFalse);
      final sentence = tester.getRect(find.text('Too many attempts.'));
      final retry = tester.getRect(action('Retry loading details'));
      expect(retry.left, greaterThan(sentence.right));
      await tester.pump(const Duration(seconds: 20));
    });

    for (final (label, size, scale) in [
      ('on a phone', const Size(420, 1200), 1.0),
      ('at 200% text on a wide screen', const Size(900, 1600), 2.0),
    ]) {
      testWidgets('denied: $label Retry moves under the sentence and the '
          'wait, held until the wait ends', (tester) async {
        _textScale(tester, scale);
        await pumpRefused(tester, size);
        expect(tester.takeException(), isNull);
        expect(fitRow(tester).isStacked, isTrue);
        final wait = tester.getRect(find.text('Try again in 20 seconds.'));
        final retry = action('Retry loading details');
        expect(tester.getRect(retry).top, greaterThanOrEqualTo(wait.bottom));
        expect(tester.widget<TextButton>(retry).onPressed, isNull);
        await tester.pump(const Duration(seconds: 20));
        expect(find.textContaining('Try again in'), findsNothing);
        expect(tester.widget<TextButton>(retry).onPressed, isNotNull);
      });
    }
  });

  group('inline glyphs grow with the text, capped at 1.5x', () {
    double width(WidgetTester tester, TravelIconData icon) =>
        tester.getSize(findTravelIcon(icon).first).width;

    for (final (scale, factor) in [(1.0, 1.0), (1.3, 1.3), (2.0, 1.5)]) {
      final tag = '${(scale * 100).round()}%';

      testWidgets('Travel support rows at $tag', (tester) async {
        _size(tester, const Size(420, 2400));
        _textScale(tester, scale);
        final session = await testSession();
        await tester.pumpWidget(
          TestApp(
            services: testServices(session),
            home: const TravelSupportPage(),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        for (final topic in supportTopics) {
          expect(width(tester, topic.icon), closeTo(20 * factor, .01));
        }
      });

      testWidgets('saved details Show and Add at $tag', (tester) async {
        _size(tester, const Size(420, 2400));
        _textScale(tester, scale);
        final account = FakeAccountRepository(
          onLoad: () async => const Account(
            saved: true,
            name: 'Example Traveler',
            email: 'traveler@example.com',
          ),
        );
        final session = await testSession(signedInAs: 'traveler_A');
        await tester.pumpWidget(
          TestApp(
            services: testServices(session, account: account),
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () =>
                        AppNavigator.push(context, const SavedDetailsRoute()),
                    child: const Text('Open details'),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Open details'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          width(tester, TravelIcons.showPassword),
          closeTo(16 * factor, .01),
        );

        // Not saved: the dashed slot's plus glyph.
        account.onLoad = () async => const Account(saved: false);
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Open details'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(width(tester, TravelIcons.plus), closeTo(20 * factor, .01));
        // It sits on the label's first line.
        final glyph = tester.getRect(findTravelIcon(TravelIcons.plus));
        final label = tester.getRect(find.text('Add traveler details'));
        expect(glyph.center.dy, lessThan(label.top + label.height / 2 + 1));
        expect(glyph.top, greaterThanOrEqualTo(label.top - 1));
      });
    }
  });
}
