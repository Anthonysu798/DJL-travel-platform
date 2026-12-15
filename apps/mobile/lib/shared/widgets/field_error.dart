import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../ui/fields.dart';
import '../../ui/tokens.dart';

/// The red inline message for one field: a decorative icon and the text,
/// announced as "Error: …" to assistive technology.
class FieldErrorText extends StatelessWidget {
  const FieldErrorText(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) =>
      FieldMessage(message, iconKey: const ValueKey('field-error-icon'));
}

/// A field message placed under a non-text control (date pair, airport
/// choice). It rises 4 pt and fades in over 200 ms and leaves in 120 ms;
/// under reduced motion it appears and leaves at once.
class FieldError extends StatelessWidget {
  const FieldError(this.message, {super.key});

  final String? message;

  /// How long the message takes to appear.
  static const motion = DjlMotion.errorIn;

  @override
  Widget build(BuildContext context) => AnimatedFieldMessage(
    message,
    builder: FieldErrorText.new,
    padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
  );
}

/// A text input that shows its [error] inline with [FieldErrorText] and a red
/// outline, keeping the label and any helper text.
class ValidatedTextField extends StatelessWidget {
  const ValidatedTextField({
    required this.controller,
    required this.focusNode,
    required this.label,
    this.error,
    this.helper,
    this.onChanged,
    this.onSubmitted,
    this.enabled = true,
    this.readOnly = false,
    this.obscureText = false,
    this.maxLength,
    this.keyboardType,
    this.textInputAction,
    this.textCapitalization = TextCapitalization.none,
    this.autofillHints,
    this.prefixIcon,
    this.suffixIcon,
    this.privateInput = true,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String label;
  final String? error;
  final String? helper;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool enabled;
  final bool readOnly;
  final bool obscureText;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final TextCapitalization textCapitalization;
  final Iterable<String>? autofillHints;
  final Widget? prefixIcon;
  final Widget? suffixIcon;

  /// Turns off keyboard learning and autocorrect for personal details.
  final bool privateInput;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      enabled: enabled,
      readOnly: readOnly,
      obscureText: obscureText,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      textCapitalization: textCapitalization,
      autofillHints: autofillHints,
      autocorrect: !privateInput,
      enableSuggestions: !privateInput && !obscureText,
      enableIMEPersonalizedLearning: !privateInput,
      maxLength: maxLength,
      maxLengthEnforcement: MaxLengthEnforcement.enforced,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: trCopy(context, label),
        helperText: trCopy(context, error == null ? helper : null),
        helperMaxLines: 3,
        counterText: '',
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        error: error == null ? null : FieldErrorText(error),
      ),
    );
  }
}
