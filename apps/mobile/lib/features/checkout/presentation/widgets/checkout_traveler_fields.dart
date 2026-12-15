/// Checkout's traveler (or lead driver) name and contact email as brand
/// fields: the label above, the helper or the exact FieldRules sentence
/// under it (PM decision 66). The rules, keys, autofill hints and messages
/// are the ones [TravelerDetailsController] owns.
library;

import 'package:flutter/material.dart';

import '../../../../core/validation/field_rules.dart';
import '../../../../ui/ui.dart';
import '../../../account/presentation/widgets/traveler_fields.dart';

export '../../../account/presentation/widgets/traveler_fields.dart'
    show TravelerDetailsController;

/// The two fields, each re-checked as it is edited once it shows an error.
/// [readOnly] holds them (dimmed to 60%) while a payment is checked.
/// [scrollPadding] keeps a focused field clear of the floating price stub.
class CheckoutTravelerFields extends StatelessWidget {
  const CheckoutTravelerFields({
    required this.controller,
    this.readOnly = false,
    this.scrollPadding = const EdgeInsets.all(20),
    super.key,
  });

  final TravelerDetailsController controller;
  final bool readOnly;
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
          BrandField(
            controller: controller.name,
            focusNode: controller.nameFocus,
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
          const SizedBox(height: DjlSpace.md),
          BrandField(
            controller: controller.email,
            focusNode: controller.emailFocus,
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
