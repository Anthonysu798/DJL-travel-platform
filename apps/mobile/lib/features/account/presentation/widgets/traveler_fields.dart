import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../ui/fields.dart';

/// Name and email inputs with their validation state, shared by checkout
/// (both optional) and saved account details (both required by the API).
class TravelerDetailsController {
  TravelerDetailsController({
    required this.optional,
    this.nameRule = TravelerNameRule.traveler,
  });

  /// Whether the email (and, for [TravelerNameRule.traveler], the name) may
  /// be left blank.
  final bool optional;

  final TravelerNameRule nameRule;
  final name = TextEditingController();
  final email = TextEditingController();
  final nameFocus = FocusNode();
  final emailFocus = FocusNode();
  final errors = FieldErrors();

  late final nameField = ValidatedField(
    'name',
    nameFocus,
    () => switch (nameRule) {
      TravelerNameRule.traveler when optional => FieldRules.travelerName(
        name.text,
      ),
      TravelerNameRule.traveler => FieldRules.savedName(name.text),
      TravelerNameRule.leadDriver => FieldRules.leadDriverName(name.text),
    },
  );

  /// Checkout's optional contact email, or the saved-details email.
  late final emailField = ValidatedField(
    'email',
    emailFocus,
    () => optional
        ? FieldRules.contactEmail(email.text)
        : FieldRules.savedEmail(email.text),
  );

  /// Shows every problem and focuses the first. True when both are valid.
  bool validate() => errors.validate([nameField, emailField]);

  /// The trimmed name, or null when left blank.
  String? get nameValue => _valueOf(name);
  String? get emailValue => _valueOf(email);

  void fill(Account account) {
    name.text = account.name ?? '';
    email.text = account.email ?? '';
    errors.clear();
  }

  void clear() {
    name.clear();
    email.clear();
    errors.clear();
  }

  void dispose() {
    name.dispose();
    email.dispose();
    nameFocus.dispose();
    emailFocus.dispose();
    errors.dispose();
  }

  static String? _valueOf(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }
}

/// The traveler's name and contact email as brand fields (label above, the
/// helper or the error under it), shared by checkout and the saved-details
/// editor (PM decision 66). Labels, helpers, autofill hints, length limits
/// and validation are the same wherever it is shown.
class TravelerFields extends StatelessWidget {
  const TravelerFields({
    required this.controller,
    this.enabled = true,
    this.readOnly = false,
    this.scrollPadding = const EdgeInsets.all(20),
    super.key,
  });

  final TravelerDetailsController controller;
  final bool enabled;
  final bool readOnly;

  /// Keeps a focused field clear of floating chrome (a price stub, a pinned
  /// action) when it scrolls into view (mobile.md 7.3).
  final EdgeInsets scrollPadding;

  @override
  Widget build(BuildContext context) {
    final suffix = controller.optional ? ' (optional)' : '';
    final driver = controller.nameRule == TravelerNameRule.leadDriver;
    return ListenableBuilder(
      listenable: controller.errors,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The helper under the name is the field's own hint, so it is
          // read with the name, never with a heading above the fields.
          BrandField(
            controller: controller.name,
            focusNode: controller.nameFocus,
            enabled: enabled,
            readOnly: readOnly,
            label: driver ? 'Lead driver name' : 'Traveler name$suffix',
            helper: driver
                ? "As written on the driver's licence"
                : 'As shown on the travel document',
            maxLength: driver ? FieldRules.driverNameMax : null,
            error: controller.errors['name'],
            textInputAction: TextInputAction.next,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            scrollPadding: scrollPadding,
            onChanged: (_) => controller.errors.recheck(controller.nameField),
          ),
          const SizedBox(height: 16),
          BrandField(
            controller: controller.email,
            focusNode: controller.emailFocus,
            enabled: enabled,
            readOnly: readOnly,
            label: 'Contact email$suffix',
            error: controller.errors['email'],
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            scrollPadding: scrollPadding,
            onChanged: (_) => controller.errors.recheck(controller.emailField),
          ),
        ],
      ),
    );
  }
}
