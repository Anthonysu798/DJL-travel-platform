import 'package:djl_travel/features/account/presentation/pages/account_page.dart';
// The sign-in driver (P6): how a test reaches the sign-in form from a
// signed-out screen (My Trips, Account, checkout, saved details). Those
// screens show the invitation block (key `sign-in-open`), which raises the
// sign-in sheet: the iOS large-detent sheet or the Android full-screen
// dialog (docs/design/mobile.md 6.2). Tests call [openSignIn] before they
// fill in the form; when the sheet is already up (the one a session that
// ended raised) nothing happens.
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/trips_signed_out.dart';
import 'package:djl_travel/ui/notices.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The invitation block's "Sign in" pill.
const signInOpenKey = InvitationBlock.signInKey;

/// The sign-in sheet's primary: "Sign in with email", or "Create account" in
/// create mode.
Finder signInPrimary({bool createAccount = false}) => find.ancestor(
  of: find.text(createAccount ? 'Create account' : 'Sign in with email'),
  matching: find.byType(FilledButton),
);

/// Opens the sign-in sheet from the invitation block when the screen shows
/// one, and waits for it to rise. With [createAccount] it opens the sheet in
/// "Create account" mode through the block's text action. When the sheet is
/// already on screen nothing happens.
Future<void> openSignIn(
  WidgetTester tester, {
  bool createAccount = false,
}) async {
  final invitation = find.byKey(signInOpenKey);
  if (invitation.evaluate().isEmpty) return;
  // The sheet is already up over the screen (iOS keeps the screen under it
  // on stage).
  if (signInPrimary().evaluate().isNotEmpty ||
      signInPrimary(createAccount: true).evaluate().isNotEmpty) {
    return;
  }
  final target = createAccount
      ? find.descendant(
          of: find.byWidgetPredicate(
            (widget) =>
                widget is AccountPage ||
                widget is InvitationBlock ||
                widget is TripsSignedOut ||
                widget is TravelerSignIn,
          ),
          matching: find.text('Create account'),
        )
      : invitation;
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Closes the sign-in sheet with its Close control.
Future<void> closeSignIn(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Close').last);
  await tester.pumpAndSettle();
}
