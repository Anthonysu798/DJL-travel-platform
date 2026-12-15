import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/validation/field_errors.dart';
import 'package:djl_travel/shared/widgets/field_error.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The Material field this test drives: [ValidatedTextField] floats its label
/// inside the [TextField] (no screen uses it any more, so the shared finders
/// no longer match it).
final _nameInput = find.widgetWithText(TextField, 'Name');

void main() {
  Widget host(Widget child, {bool reduceMotion = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: reduceMotion),
      child: Scaffold(body: child),
    ),
  );

  testWidgets('shows red text with a decorative icon and an error label', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(host(const FieldError('Enter a destination.')));
      await tester.pumpAndSettle();
      final text = tester.widget<Text>(find.text('Enter a destination.'));
      expect(text.style?.color, TravelPalette.error);
      final icon = tester.widget<TravelIcon>(
        find.byKey(const ValueKey('field-error-icon')),
      );
      expect(icon.icon, TravelIcons.error);
      expect(icon.color, TravelPalette.error);
      expect(icon.semanticLabel, isNull);

      final node = tester.getSemantics(find.byType(FieldErrorText));
      final data = node.getSemanticsData();
      expect(data.label, 'Error: Enter a destination.');
      expect(data.flagsCollection.isLiveRegion, isTrue);
      // The icon adds nothing for screen readers.
      expect(
        find.bySemanticsLabel(RegExp('error_outline|Error icon')),
        findsNothing,
      );
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('animates in normally and instantly with reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(host(const FieldError(null)));
    await tester.pumpWidget(host(const FieldError('Choose a date.')));
    await tester.pump(const Duration(milliseconds: 60));
    final mid = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.text('Choose a date.'),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(mid.opacity.value, lessThan(1));
    // It rises into place: 4 pt below at the start, settling at zero.
    final rise = tester.widget<Transform>(
      find
          .ancestor(
            of: find.text('Choose a date.'),
            matching: find.byType(Transform),
          )
          .first,
    );
    expect(rise.transform.getTranslation().y, greaterThan(0));
    expect(rise.transform.getTranslation().y, lessThanOrEqualTo(4));
    await tester.pumpAndSettle();

    await tester.pumpWidget(host(const FieldError(null), reduceMotion: true));
    await tester.pumpAndSettle();
    await tester.pumpWidget(
      host(const FieldError('Choose a date.'), reduceMotion: true),
    );
    await tester.pump();
    final instant = tester.widget<AnimatedSwitcher>(
      find.byType(AnimatedSwitcher),
    );
    expect(instant.duration, Duration.zero);
    expect(find.text('Choose a date.'), findsOneWidget);
    // No movement under reduced motion: no rise, no size animation.
    expect(
      find.ancestor(
        of: find.text('Choose a date.'),
        matching: find.byType(SizeTransition),
      ),
      findsNothing,
    );
  });

  testWidgets(
    'validate focuses the first invalid field and recheck clears it',
    (tester) async {
      final errors = FieldErrors();
      final nameFocus = FocusNode();
      final emailFocus = FocusNode();
      final name = TextEditingController();
      final email = TextEditingController();
      addTearDown(() {
        errors.dispose();
        nameFocus.dispose();
        emailFocus.dispose();
        name.dispose();
        email.dispose();
      });
      final nameField = ValidatedField(
        'name',
        nameFocus,
        () => name.text.isEmpty ? 'Enter the traveler name.' : null,
      );
      final emailField = ValidatedField(
        'email',
        emailFocus,
        () => email.text.contains('@') ? null : 'Enter an email.',
      );

      await tester.pumpWidget(
        host(
          ListenableBuilder(
            listenable: errors,
            builder: (context, _) => Column(
              children: [
                ValidatedTextField(
                  controller: name,
                  focusNode: nameFocus,
                  label: 'Name',
                  error: errors['name'],
                  onChanged: (_) => errors.recheck(nameField),
                ),
                ValidatedTextField(
                  controller: email,
                  focusNode: emailFocus,
                  label: 'Email',
                  error: errors['email'],
                  onChanged: (_) => errors.recheck(emailField),
                ),
              ],
            ),
          ),
        ),
      );

      email.text = 'not-an-email';
      expect(errors.validate([nameField, emailField]), isFalse);
      await tester.pumpAndSettle();
      expect(find.text('Enter the traveler name.'), findsOneWidget);
      expect(find.text('Enter an email.'), findsOneWidget);
      expect(nameFocus.hasFocus, isTrue);

      await tester.enterText(_nameInput, 'Al');
      await tester.pumpAndSettle();
      expect(find.text('Enter the traveler name.'), findsNothing);
      expect(find.text('Enter an email.'), findsOneWidget);

      // A field without an error does not start validating while typing.
      errors.clear();
      await tester.enterText(_nameInput, '');
      await tester.pumpAndSettle();
      expect(find.text('Enter the traveler name.'), findsNothing);

      expect(errors.validate([nameField]), isFalse);
      errors.show('email', 'Server says no.');
      await tester.pumpAndSettle();
      expect(find.text('Server says no.'), findsOneWidget);
      expect(errors.isEmpty, isFalse);
    },
  );
}
