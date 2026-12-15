// Navigation steps for the saved traveler details (P6): the page shows the
// details as a document, and Add or Edit opens the editor sheet with the
// fields, the consent row and "Save traveler details"
// (docs/design/mobile.md 6.14).
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The editor sheet's content.
Finder detailsEditor() => find.byType(SavedDetailsEditor);

/// Opens the editor from the not-saved slot ("Add traveler details") or the
/// saved document ("Edit"), and waits for it to rise.
Future<void> openDetailsEditor(WidgetTester tester) async {
  final add = find.text('Add traveler details');
  final target = add.evaluate().isNotEmpty ? add : find.text('Edit');
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Chooses [action] in the native destructive confirmation (the Android
/// dialog or the iOS action sheet).
Future<void> confirmNative(WidgetTester tester, String action) async {
  await tester.tap(_inConfirmation(action));
  await tester.pumpAndSettle();
}

/// Cancels the native destructive confirmation.
Future<void> cancelNative(WidgetTester tester) async {
  await tester.tap(_inConfirmation('Cancel'));
  await tester.pumpAndSettle();
}

Finder _inConfirmation(String label) => find.descendant(
  of: find.byWidgetPredicate(
    (widget) => widget is AlertDialog || widget is CupertinoActionSheet,
  ),
  matching: find.text(label),
);
