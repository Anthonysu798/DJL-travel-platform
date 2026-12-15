import 'package:djl_travel/features/home/presentation/pages/home_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'support/fakes.dart';

void main() {
  testWidgets(
    'swipe exposes removal, updates badge, undo restores and deletion persists',
    (t) async {
      final services = testServices(await testSession());
      final inbox = HomeInboxController(services);
      addTearDown(inbox.dispose);
      inbox.updateSaved('Toronto', true);
      inbox.updateSaved('London', true);
      await t.pumpWidget(
        TestApp(
          services: services,
          home: HomeInboxPage(controller: inbox),
        ),
      );
      await t.pumpAndSettle();
      await t.drag(find.text('Toronto'), const Offset(-115, 0));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('remove-saved.Toronto')));
      await t.pumpAndSettle();
      expect(inbox.unread, 1);
      await t.tap(find.text('Undo'));
      await t.pumpAndSettle();
      expect(inbox.unread, 2);
      await t.drag(find.text('Toronto'), const Offset(-620, 0));
      await t.pumpAndSettle();
      await t.pump(const Duration(seconds: 6));
      await t.pumpAndSettle();
      expect(inbox.unread, 1);
      final next = HomeInboxController(services);
      addTearDown(next.dispose);
      next.updateSaved('Toronto', true);
      await next.refresh();
      expect(next.unread, 0);
    },
  );
}
