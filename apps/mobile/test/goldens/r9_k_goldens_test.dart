// R9 lane K goldens (PM decision 132 (2)): checkout's Final total in the
// receipt's money layout at the largest sizes the device reviews used, iOS
// AX5 (312%) on the iPhone 17 Pro and 200% on the Android phone, for
// figures of 6, 8 and 9 characters ("622.00", "6,220.00", "62,200.00", and
// the CU10 journey's "316.00"): the code and the figure whole, stacked when
// they do not fit side by side, a figure wider than its line set smaller,
// never wrapped inside. The page is scrolled to the Final total. Update with:
//   flutter test test/goldens/r9_k_goldens_test.dart --update-goldens
import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/features/checkout/presentation/pages/checkout_page.dart';
import 'package:djl_travel/shared/widgets/travel_widgets.dart' show money;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/checkout/checkout_fixtures.dart';
import '../support/fakes.dart';
import 'harness.dart';

/// The totals the goldens show, by the figure's length.
const _totals = {6: 62200, 8: 622000, 9: 6220000};

/// The reader each device is shot at: iOS AX5, Android 200%.
Reader _reader(Device device) => Reader(textScale: device.ios ? 3.12 : 2.0);

Future<void> _shoot(
  WidgetTester tester, {
  required Device device,
  required int totalMinor,
  required String name,
}) async {
  final session = await testSession(signedInAs: 'traveler_A');
  final checkout = FakeCheckoutRepository(
    onQuote: (_) async => compStayQuote(totalMinor: totalMinor),
    cancellation: CancellationStatus.fromJson(compFeeTier),
  );
  await shootScreen(
    tester,
    path: 'r9k/${device.name}/$name.png',
    device: device,
    reader: _reader(device),
    screen: AppScope(
      services: testServices(
        session,
        checkout: checkout,
        today: compNow,
        showDemoProfiles: false,
      ),
      child: CheckoutPage(
        session: session,
        repository: checkout,
        offer: compStay(totalMinor: totalMinor),
      ),
    ),
    prepare: (tester) async {
      // The Final total at the top of the view, its label and the line
      // above it in view.
      final total = find.descendant(
        of: find.byKey(const ValueKey('quote-document')),
        matching: find.byType(LedgerTotal),
      );
      await tester.ensureVisible(total);
      await tester.pump();
      final position = tester
          .state<ScrollableState>(
            find
                .descendant(
                  of: find.byType(CheckoutPage),
                  matching: find.byType(Scrollable),
                )
                .first,
          )
          .position;
      final top = tester.getTopLeft(total).dy;
      position.jumpTo(
        (position.pixels + top - 140).clamp(0, position.maxScrollExtent),
      );
      await tester.pump();
      expect(find.text(money(totalMinor, 'USD')), findsOneWidget);
    },
  );
  // Ends the deadline watch before the test does.
  await tester.pumpWidget(const SizedBox());
}

void main() {
  for (final device in devices) {
    final tag = _reader(device).tag;
    for (final MapEntry(key: length, value: total) in _totals.entries) {
      testWidgets('${device.name} $tag%: checkout Final total, a figure of '
          '$length characters', (tester) async {
        await _shoot(
          tester,
          device: device,
          totalMinor: total,
          name: 'checkout_final_total_${length}ch_$tag',
        );
      });
    }
    testWidgets('${device.name} $tag%: checkout Final total, USD 316.00 '
        '(CU10)', (tester) async {
      await _shoot(
        tester,
        device: device,
        totalMinor: 31600,
        name: 'checkout_final_total_cu10_$tag',
      );
    });
  }
}
