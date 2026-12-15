// The saved traveler details page (P6, docs/design/mobile.md 6.14): its one
// landmark, the loading skeleton, the Retry-After wait on loading, masking
// with Show (reset when the page closes), the editor's consent rule, the
// remove confirmation and its failure, and the iOS toast.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/drivers/sign_in_driver.dart';
import '../../support/fakes.dart';
import '../../support/finders.dart';
import 'account_driver.dart';

const _saved = Account(
  saved: true,
  name: 'Example Traveler',
  email: 'traveler@example.com',
);

void main() {
  late TravelerSession session;

  /// Pumps a screen that opens the details page, as Account does, so the
  /// page has Back and can close.
  Future<FakeAccountRepository> pump(
    WidgetTester tester, {
    FakeAccountRepository? account,
    TargetPlatform? platform,
    String? signedInAs = 'traveler_A',
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final repository =
        account ?? FakeAccountRepository(onLoad: () async => _saved);
    session = await testSession(signedInAs: signedInAs);
    await tester.pumpWidget(
      TestApp(
        services: testServices(session, account: repository),
        platform: platform,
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
    return repository;
  }

  testWidgets('one "Saved traveler details" landmark and no Account title', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Saved traveler details'), findsOneWidget);
    expect(find.text('Account'), findsNothing);
    expect(backControl(), findsOneWidget);
  });

  testWidgets('while loading it is a skeleton read as "Loading account"', (
    tester,
  ) async {
    final load = Completer<Account>();
    await pump(
      tester,
      account: FakeAccountRepository(onLoad: () => load.future),
    );
    expect(find.bySemanticsLabel('Loading account'), findsOneWidget);
    expect(find.text('Add traveler details'), findsNothing);
    load.complete(const Account(saved: false));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Loading account'), findsNothing);
    expect(
      find.text('Save these details for future checkouts'),
      findsOneWidget,
    );
    expect(find.text('Add traveler details'), findsOneWidget);
  });

  testWidgets('a refused load with Retry-After holds "Retry loading details" '
      'with the countdown, then reloads', (tester) async {
    var loads = 0;
    await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async {
          if (loads++ == 0) {
            throw TravelFailure.fromResponse(429, {
              'error': {'code': 'RATE_LIMITED', 'message': 'x'},
            }, retryAfter: '20');
          }
          return _saved;
        },
      ),
    );
    expect(find.text('Too many attempts.'), findsOneWidget);
    expect(keptText('Try again in 20 seconds.'), findsOneWidget);
    final retry = action('Retry loading details');
    expect(tester.widget<TextButton>(retry).onPressed, isNull);
    await tester.pump(const Duration(seconds: 20));
    expect(find.textContaining('Try again in'), findsNothing);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(find.text('Remove saved details'), findsOneWidget);
  });

  testWidgets('a server error on load is an error notice, not the offline '
      'warning', (tester) async {
    await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async =>
            throw const TravelFailure('unavailable', status: 500),
      ),
    );
    final notice = tester.widget<InlineNotice>(find.byType(InlineNotice));
    expect(notice.tone, DjlTone.error);
    expect(find.text('Retry loading details'), findsOneWidget);
  });

  testWidgets('saved details are masked until Show, and masked again when '
      'the page opens next time', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(find.text('Example Traveler'), findsNothing);
    expect(find.text('traveler@example.com'), findsNothing);
    expect(find.text('E•••• T••••'), findsOneWidget);
    expect(find.text('t•••••@example.com'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'Traveler name\s+Hidden')),
      findsOneWidget,
    );
    await tester.tap(find.text('Show'));
    await tester.pump();
    expect(find.text('Example Traveler'), findsOneWidget);
    expect(find.text('traveler@example.com'), findsOneWidget);
    expect(find.text('Hide'), findsOneWidget);
    await tester.tap(find.text('Hide'));
    await tester.pump();
    expect(find.text('Example Traveler'), findsNothing);
    await tester.tap(find.text('Show'));
    await tester.pump();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open details'));
    await tester.pumpAndSettle();
    expect(find.text('Example Traveler'), findsNothing);
    expect(find.text('Show'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the editor fills in the saved details, and saving needs '
      'consent', (tester) async {
    final account = await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async => const Account(saved: false),
      ),
    );
    await openDetailsEditor(tester);
    expect(find.text('Traveler details'), findsOneWidget);
    expect(find.text('As shown on the travel document'), findsOneWidget);
    final save = action('Save traveler details', kind: ActionKind.primary);
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.enterText(field('Traveler name'), 'Example Traveler');
    await tester.enterText(field('Contact email'), 'traveler@example.com');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    await tester.tap(find.text('Save these details for future checkouts'));
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(account.saves, [('Example Traveler', 'traveler@example.com')]);
    expect(find.byType(SavedDetailsEditor), findsNothing);

    // Edit opens the editor with the saved details and consent kept.
    await openDetailsEditor(tester);
    expect(
      tester.widget<TextField>(field('Traveler name')).controller!.text,
      'Example Traveler',
    );
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await closeSignIn(tester);
    expect(find.byType(SavedDetailsEditor), findsNothing);
  });

  group('review: the editor sheet', () {
    List<Object?> autofillFinishes(WidgetTester tester) => [
      for (final call in tester.testTextInput.log)
        if (call.method == 'TextInput.finishAutofillContext') call.arguments,
    ];

    testWidgets('its route name is its title alone; the name helper is '
        'read with the name', (tester) async {
      final semantics = tester.ensureSemantics();
      await pump(tester);
      await openDetailsEditor(tester);
      expect(
        tester.getSemantics(
          find.descendant(
            of: detailsEditor(),
            matching: find.text('Traveler details'),
          ),
        ),
        matchesSemantics(
          label: 'Traveler details',
          isHeader: true,
          namesRoute: true,
        ),
      );
      expect(
        tester
            .getSemantics(
              find.descendant(
                of: detailsEditor(),
                matching: find.text('Traveler details'),
              ),
            )
            .childrenCount,
        0,
      );
      expect(
        tester.getSemantics(find.text('As shown on the travel document')),
        containsSemantics(isHeader: false),
      );
      semantics.dispose();
    });

    testWidgets('closing it without saving cancels the autofill context, '
        'so the platform never offers to keep unsaved details', (tester) async {
      final account = await pump(tester);
      await openDetailsEditor(tester);
      await tester.enterText(field('Traveler name'), 'Other Traveler');
      tester.testTextInput.log.clear();
      await closeSignIn(tester);
      expect(account.saves, isEmpty);
      expect(autofillFinishes(tester), [false]);
    });

    testWidgets('saving commits the autofill context once', (tester) async {
      final account = await pump(tester);
      await openDetailsEditor(tester);
      tester.testTextInput.log.clear();
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(account.saves, hasLength(1));
      expect(autofillFinishes(tester), [true]);
    });

    testWidgets('closed while saving, the page still shows what the server '
        'stored; closed without saving, it keeps what it showed', (
      tester,
    ) async {
      final answer = Completer<Account>();
      final account = await pump(
        tester,
        account: FakeAccountRepository(
          onLoad: () async => const Account(saved: false),
          onSave: (_, _) => answer.future,
        ),
      );
      // Denied: opened and closed with nothing saved.
      await openDetailsEditor(tester);
      await closeSignIn(tester);
      expect(find.text('Add traveler details'), findsOneWidget);

      // Allowed: the save is answered after the sheet has closed.
      await openDetailsEditor(tester);
      await tester.enterText(field('Traveler name'), 'Example Traveler');
      await tester.enterText(field('Contact email'), 'traveler@example.com');
      await tester.tap(find.text('Save these details for future checkouts'));
      await tester.pump();
      await tester.tap(find.text('Save traveler details'));
      await tester.pump();
      expect(find.text('Saving'), findsOneWidget);
      await closeSignIn(tester);
      expect(detailsEditor(), findsNothing);
      answer.complete(_saved);
      await tester.pumpAndSettle();
      expect(account.saves, hasLength(1));
      expect(find.text('Add traveler details'), findsNothing);
      expect(find.text('E•••• T••••'), findsOneWidget);
      expect(find.text('Remove saved details'), findsOneWidget);
    });

    testWidgets('a refused save keeps the sheet and commits nothing', (
      tester,
    ) async {
      await pump(
        tester,
        account: FakeAccountRepository(
          onLoad: () async => _saved,
          onSave: (_, _) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'INVALID_DETAILS',
              'message': 'Enter a valid email address.',
            },
          }),
        ),
      );
      await openDetailsEditor(tester);
      tester.testTextInput.log.clear();
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(detailsEditor(), findsOneWidget);
      expect(autofillFinishes(tester), isEmpty);
      await closeSignIn(tester);
      expect(autofillFinishes(tester), [false]);
    });
  });

  testWidgets('saving shows "Saving" in the primary while it runs', (
    tester,
  ) async {
    await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async => _saved,
        onSave: (name, email) => pending(),
      ),
    );
    await openDetailsEditor(tester);
    await tester.tap(find.text('Save traveler details'));
    await tester.pump();
    expect(find.text('Saving'), findsOneWidget);
    expect(tester.widget<TextField>(field('Traveler name')).enabled, isFalse);
  });

  testWidgets('Cancel in the confirmation keeps the saved details', (
    tester,
  ) async {
    final account = await pump(tester);
    await tester.tap(find.text('Remove saved details'));
    await tester.pumpAndSettle();
    expect(find.text('Remove saved details?'), findsOneWidget);
    await cancelNative(tester);
    expect(account.removes, 0);
    expect(find.text('Remove saved details'), findsOneWidget);
  });

  testWidgets('a refused removal stays a notice and holds Remove for its '
      'Retry-After wait', (tester) async {
    final account = await pump(
      tester,
      account: FakeAccountRepository(
        onLoad: () async => _saved,
        onRemove: () async => throw TravelFailure.fromResponse(503, {
          'error': {'code': 'SERVICE_BUSY', 'message': 'x'},
        }, retryAfter: '30'),
      ),
    );
    await tester.tap(find.text('Remove saved details'));
    await tester.pumpAndSettle();
    await confirmNative(tester, 'Remove');
    expect(account.removes, 1);
    expect(
      find.text('The service is busy. Wait a moment, then try again.'),
      findsOneWidget,
    );
    expect(find.text('Try again in 30 seconds.'), findsOneWidget);
    expect(
      tester.widget<TextButton>(action('Remove saved details')).onPressed,
      isNull,
    );
    expect(find.text('Saved traveler details cleared.'), findsNothing);
    await tester.pump(const Duration(seconds: 30));
  });

  testWidgets('iOS: saving shows the Ink toast, announced politely', (
    tester,
  ) async {
    await pump(tester, platform: TargetPlatform.iOS);
    await openDetailsEditor(tester);
    tester.takeAnnouncements();
    await tester.tap(find.text('Save traveler details'));
    await tester.pumpAndSettle();
    expect(find.byType(DjlToast), findsOneWidget);
    expect(find.text('Traveler details saved.'), findsOneWidget);
    expect(
      tester.takeAnnouncements().map((a) => a.message),
      contains('Traveler details saved.'),
    );
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.byType(DjlToast), findsNothing);
  });

  testWidgets('signed out, the page offers sign-in instead of details', (
    tester,
  ) async {
    await pump(tester, signedInAs: null);
    expect(find.byKey(signInOpenKey), findsOneWidget);
    expect(find.text('Remove saved details'), findsNothing);
  });

  test('masking keeps the first letter of each word and the email domain', () {
    expect(maskName('Example Traveler'), 'E•••• T••••');
    expect(maskName('  Ana   María  '), 'A•••• M••••');
    expect(maskName(''), '');
    expect(maskEmail('traveler@example.com'), 't•••••@example.com');
    expect(maskEmail('not-an-email'), '••••••');
    expect(maskEmail('@example.com'), '••••••');
  });
}
