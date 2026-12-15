// Saved traveler details, moved unchanged from account_trips_test.dart by
// F2 and now on their own pushed page (P6, docs/design/mobile.md 6.14):
// saving, removing, loading and the server's refusals. The fields, the
// consent row and "Save traveler details" are in the editor sheet; removing
// asks for a native confirmation.
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fakes.dart';
import '../../support/finders.dart';
import 'account_driver.dart';

void main() {
  void tallView(WidgetTester tester) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 1600);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
  }

  group('AccountPage saved details', () {
    Future<FakeAccountRepository> pump(
      WidgetTester tester, {
      Account initial = const Account(saved: false),
      FakeAccountRepository? repository,
    }) async {
      tallView(tester);
      final account =
          repository ?? FakeAccountRepository(onLoad: () async => initial);
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, account: account),
          home: SavedDetailsPage(session: session, repository: account),
        ),
      );
      await tester.pumpAndSettle();
      return account;
    }

    testWidgets('saving requires a valid name and email (server rule)', (
      tester,
    ) async {
      final account = await pump(tester);
      await openDetailsEditor(tester);
      await tester.tap(find.text('Save these details for future checkouts'));
      await tester.pump();
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      // The web's saved-details wording (account-panel.tsx detailsRules).
      expect(
        find.text('Enter your full name to save your details.'),
        findsOneWidget,
      );
      expect(
        find.text('Enter your email address to save your details.'),
        findsOneWidget,
      );
      expect(account.saves, isEmpty);

      await tester.enterText(field('Traveler name'), 'A');
      await tester.enterText(field('Contact email'), 'traveler@example');
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter your full name as it appears on your ID.'),
        findsOneWidget,
      );
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(account.saves, isEmpty);

      await tester.enterText(field('Traveler name'), 'Example Traveler');
      await tester.enterText(field('Contact email'), 'traveler@example.com');
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
      expect(account.saves, [('Example Traveler', 'traveler@example.com')]);
      expect(find.text('Traveler details saved.'), findsOneWidget);
      expect(find.text('Remove saved details'), findsOneWidget);
    });

    testWidgets('removing saved details withdraws consent', (tester) async {
      final account = await pump(
        tester,
        initial: const Account(
          saved: true,
          name: 'Example Traveler',
          email: 'traveler@example.com',
        ),
      );
      await tester.tap(find.text('Remove saved details'));
      await tester.pumpAndSettle();
      await confirmNative(tester, 'Remove');
      expect(account.removes, 1);
      expect(find.text('Saved traveler details cleared.'), findsOneWidget);
    });

    testWidgets('a load failure offers a retry', (tester) async {
      var calls = 0;
      await pump(
        tester,
        repository: FakeAccountRepository(
          onLoad: () async {
            calls++;
            if (calls == 1) {
              throw const TravelFailure('offline', uncertain: true);
            }
            return const Account(saved: false);
          },
        ),
      );
      expect(find.textContaining('Connection interrupted'), findsOneWidget);
      await tester.tap(find.text('Retry loading details'));
      await tester.pumpAndSettle();
      await openDetailsEditor(tester);
      expect(find.text('Save traveler details'), findsOneWidget);
    });
  });

  group('AccountPage server errors', () {
    Future<FakeAccountRepository> pump(
      WidgetTester tester,
      FakeAccountRepository account,
    ) async {
      tallView(tester);
      final session = await testSession(signedInAs: 'traveler_A');
      await tester.pumpWidget(
        TestApp(
          services: testServices(session, account: account),
          home: SavedDetailsPage(session: session, repository: account),
        ),
      );
      await tester.pumpAndSettle();
      return account;
    }

    Future<void> fillAndSave(WidgetTester tester) async {
      await openDetailsEditor(tester);
      await tester.enterText(field('Traveler name'), 'Example Traveler');
      await tester.enterText(field('Contact email'), 'traveler@example.com');
      await tester.tap(find.text('Save these details for future checkouts'));
      await tester.pump();
      await tester.tap(find.text('Save traveler details'));
      await tester.pumpAndSettle();
    }

    String? errorOf(WidgetTester tester, String label) =>
        tester.widget<BrandField>(fieldBlock(label)).error;

    for (final (field, label) in const [
      ('name', 'Traveler name'),
      ('email', 'Contact email'),
    ]) {
      testWidgets('a refused $field shows under its input', (tester) async {
        await pump(
          tester,
          FakeAccountRepository(
            onSave: (_, _) async => throw TravelFailure.fromResponse(400, {
              'error': {
                'code': 'INVALID_DETAILS',
                'message': 'Enter a valid email address.',
                'field': field,
              },
            }),
          ),
        );
        await fillAndSave(tester);
        expect(errorOf(tester, label), 'Enter a valid email address.');
        expect(find.text('Enter a valid email address.'), findsOneWidget);
        expect(find.text('Traveler details saved.'), findsNothing);
      });
    }

    testWidgets('a refusal without a field stays a notice', (tester) async {
      await pump(
        tester,
        FakeAccountRepository(
          onSave: (_, _) async => throw TravelFailure.fromResponse(400, {
            'error': {
              'code': 'INVALID_DETAILS',
              'message': 'Enter a valid email address.',
            },
          }),
        ),
      );
      await fillAndSave(tester);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(errorOf(tester, 'Traveler name'), isNull);
      expect(errorOf(tester, 'Contact email'), isNull);
    });

    testWidgets('Retry-After holds saving with a visible countdown', (
      tester,
    ) async {
      var calls = 0;
      final account = await pump(
        tester,
        FakeAccountRepository(
          onSave: (name, email) async {
            if (calls++ == 0) {
              throw TravelFailure.fromResponse(429, {
                'error': {'code': 'RATE_LIMITED', 'message': 'x'},
              }, retryAfter: '75');
            }
            return Account(saved: true, name: name, email: email);
          },
        ),
      );
      await fillAndSave(tester);
      expect(find.text('Try again in 2 minutes.'), findsOneWidget);
      final save = action('Save traveler details', kind: ActionKind.primary);
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.pump(const Duration(seconds: 15));
      expect(find.text('Try again in 1 minute.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 60));
      expect(find.textContaining('Try again in'), findsNothing);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(account.saves, hasLength(2));
      expect(find.text('Traveler details saved.'), findsOneWidget);
    });
  });
}
