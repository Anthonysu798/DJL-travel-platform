/// The traveler details a quote's supplier needs to book (contract v1.2.6,
/// Quote.travelerRequirements): one entry per passenger (a flight) or the
/// lead guest (a stay), with the booking contact. Shown only when the quote
/// asks; every other checkout keeps its usual name and email.
///
/// These details go to the API with the purchase and are never logged,
/// shown elsewhere or put in a route.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../core/validation/traveler_detail_rules.dart';
import '../../../../ui/ui.dart';

/// One passenger's inputs.
class PassengerEntry {
  PassengerEntry(this.index);

  final int index;
  final givenName = TextEditingController();
  final familyName = TextEditingController();
  final bornOn = TextEditingController();
  final title = ValueNotifier<String?>(null);
  final gender = ValueNotifier<String?>(null);
  final givenNameFocus = FocusNode();
  final familyNameFocus = FocusNode();
  final bornOnFocus = FocusNode();
  final titleFocus = FocusNode();
  final genderFocus = FocusNode();

  /// The server's name for [field] of this entry (Error.error.field).
  String id(String field) => 'travelers[$index].$field';

  void clear() {
    givenName.clear();
    familyName.clear();
    bornOn.clear();
    title.value = null;
    gender.value = null;
  }

  void dispose() {
    for (final controller in [givenName, familyName, bornOn]) {
      controller.dispose();
    }
    title.dispose();
    gender.dispose();
    for (final node in [
      givenNameFocus,
      familyNameFocus,
      bornOnFocus,
      titleFocus,
      genderFocus,
    ]) {
      node.dispose();
    }
  }
}

/// The inputs and their validation for [requirements]. Field ids are the
/// API's field names, so a server refusal maps to its input directly.
class PassengerDetailsController {
  PassengerDetailsController(this.requirements)
    : entries = List.generate(
        requirements.travelers.clamp(1, 9),
        PassengerEntry.new,
      );

  final TravelerRequirements requirements;
  final List<PassengerEntry> entries;
  final email = TextEditingController();
  final phone = TextEditingController();
  final emailFocus = FocusNode();
  final phoneFocus = FocusNode();
  final errors = FieldErrors();

  /// A stable form of [requirements]: a fresh quote with the same needs
  /// keeps what the traveler entered.
  static String shapeOf(TravelerRequirements requirements) =>
      jsonEncode(requirements.toJson());

  bool asks(String field) => requirements.fields.contains(field);
  bool get emailRequired => requirements.contact.contains('contactEmail');
  bool get phoneRequired => requirements.contact.contains('contactPhone');

  ValidatedField _field(PassengerEntry entry, String name) => switch (name) {
    'title' => ValidatedField(
      entry.id(name),
      entry.titleFocus,
      () => TravelerDetailRules.title(entry.title.value),
    ),
    'givenName' => ValidatedField(
      entry.id(name),
      entry.givenNameFocus,
      () => TravelerDetailRules.name(
        entry.givenName.text,
        missing: TravelerDetailMessages.givenNameMissing,
      ),
    ),
    'familyName' => ValidatedField(
      entry.id(name),
      entry.familyNameFocus,
      () => TravelerDetailRules.name(
        entry.familyName.text,
        missing: TravelerDetailMessages.familyNameMissing,
      ),
    ),
    'gender' => ValidatedField(
      entry.id(name),
      entry.genderFocus,
      () => TravelerDetailRules.gender(entry.gender.value),
    ),
    _ => ValidatedField(
      entry.id('bornOn'),
      entry.bornOnFocus,
      () => TravelerDetailRules.bornOn(
        entry.bornOn.text,
        earliest: requirements.bornOnEarliest,
        latest: requirements.bornOnLatest,
      ),
    ),
  };

  /// The fields [entry] shows, in screen order. Names are always asked.
  List<String> shownFor(PassengerEntry entry) => [
    if (asks('title')) 'title',
    'givenName',
    'familyName',
    if (asks('gender')) 'gender',
    if (asks('bornOn')) 'bornOn',
  ];

  ValidatedField field(PassengerEntry entry, String name) =>
      _fields.putIfAbsent(entry.id(name), () => _field(entry, name));
  final _fields = <String, ValidatedField>{};

  late final emailField = ValidatedField(
    'contactEmail',
    emailFocus,
    () => emailRequired
        ? TravelerDetailRules.requiredEmail(email.text)
        : FieldRules.contactEmail(email.text),
  );

  late final phoneField = ValidatedField(
    'contactPhone',
    phoneFocus,
    () => !phoneRequired && phone.text.trim().isEmpty
        ? null
        : TravelerDetailRules.phone(phone.text),
  );

  List<ValidatedField> get fields => [
    for (final entry in entries)
      for (final name in shownFor(entry)) field(entry, name),
    emailField,
    phoneField,
  ];

  /// Server field names and their inputs.
  Map<String, ValidatedField> get serverInputs => {
    for (final input in fields) input.id: input,
    'email': emailField,
    'travelers': field(entries.first, 'givenName'),
  };

  /// Shows every problem and focuses the first. True when all are valid.
  bool validate() => errors.validate(fields);

  /// Purchase.travelers: only the fields the quote asks for, names trimmed.
  List<PurchaseTraveler> get travelers => [
    for (final entry in entries)
      PurchaseTraveler(
        title: asks('title') ? entry.title.value : null,
        givenName: entry.givenName.text.trim(),
        familyName: entry.familyName.text.trim(),
        gender: asks('gender') ? entry.gender.value : null,
        bornOn: asks('bornOn') ? entry.bornOn.text.trim() : null,
      ),
  ];

  String? get emailValue {
    final value = email.text.trim();
    return value.isEmpty ? null : value;
  }

  /// The phone as sent (punctuation removed), or null when left blank.
  String? get phoneValue {
    final value = TravelerDetailRules.phoneValue(phone.text);
    return value.isEmpty ? null : value;
  }

  /// Saved details: the first passenger's names (the saved name split at
  /// its last space) and the contact email.
  void fill(Account account) {
    final name = (account.name ?? '').trim();
    final split = name.lastIndexOf(' ');
    final first = entries.first;
    if (split > 0) {
      first.givenName.text = name.substring(0, split).trim();
      first.familyName.text = name.substring(split + 1);
    } else {
      first.givenName.text = name;
    }
    email.text = account.email ?? '';
    errors.clear();
  }

  /// The details a stored purchase sent, to correct and send again.
  void restore(Purchase purchase) {
    final sent = purchase.travelers ?? const <PurchaseTraveler>[];
    for (var i = 0; i < entries.length && i < sent.length; i++) {
      final entry = entries[i];
      entry.title.value = sent[i].title;
      entry.givenName.text = sent[i].givenName;
      entry.familyName.text = sent[i].familyName;
      entry.gender.value = sent[i].gender;
      entry.bornOn.text = sent[i].bornOn ?? '';
    }
    email.text = purchase.contactEmail ?? '';
    phone.text = purchase.contactPhone ?? '';
    errors.clear();
  }

  void clear() {
    for (final entry in entries) {
      entry.clear();
    }
    email.clear();
    phone.clear();
    errors.clear();
  }

  void dispose() {
    for (final entry in entries) {
      entry.dispose();
    }
    email.dispose();
    phone.dispose();
    emailFocus.dispose();
    phoneFocus.dispose();
    errors.dispose();
  }
}

/// What a stored purchase's travelers ask for, when its quote is no longer
/// held (an app restart): the entries and fields it sent.
TravelerRequirements? requirementsOfPurchase(Purchase purchase) {
  final sent = purchase.travelers;
  if (sent == null || sent.isEmpty) return null;
  final first = sent.first;
  return TravelerRequirements(
    travelers: sent.length,
    fields: [
      if (first.title != null) 'title',
      'givenName',
      'familyName',
      if (first.gender != null) 'gender',
      if (first.bornOn != null) 'bornOn',
    ],
    contact: [
      if (purchase.contactEmail != null) 'contactEmail',
      if (purchase.contactPhone != null) 'contactPhone',
    ],
  );
}

/// The passenger entries and the booking contact as brand fields.
class PassengerDetailsFields extends StatelessWidget {
  const PassengerDetailsFields({
    required this.controller,
    required this.flight,
    this.readOnly = false,
    this.scrollPadding = const EdgeInsets.all(20),
    super.key,
  });

  final PassengerDetailsController controller;

  /// A flight names each passenger; a stay names its lead guest.
  final bool flight;
  final bool readOnly;
  final EdgeInsets scrollPadding;

  static const intro =
      'Enter each name as it appears on the passport or ID used to travel.';
  static const phoneHint =
      'Include the country code, for example +1 416 555 0100.';

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ListenableBuilder(
      listenable: Listenable.merge([
        c.errors,
        for (final entry in c.entries) ...[entry.title, entry.gender],
      ]),
      builder: (context, _) {
        final t = DjlType.of(context);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(trCopy(context, intro), style: t.caption),
            for (final entry in c.entries) ...[
              const SizedBox(height: DjlSpace.lg),
              Semantics(
                header: true,
                child: Text(
                  trCopy(
                    context,
                    flight ? 'Passenger ${entry.index + 1}' : 'Lead guest',
                  ),
                  style: t.headline,
                ),
              ),
              for (final name in c.shownFor(entry)) ...[
                const SizedBox(height: DjlSpace.md),
                _input(context, entry, name),
              ],
            ],
            const SizedBox(height: DjlSpace.lg),
            BrandField(
              key: const ValueKey('passenger-contactEmail'),
              controller: c.email,
              focusNode: c.emailFocus,
              readOnly: readOnly,
              label: c.emailRequired
                  ? 'Contact email'
                  : 'Contact email (optional)',
              error: c.errors['contactEmail'],
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              scrollPadding: scrollPadding,
              onChanged: (_) => c.errors.recheck(c.emailField),
            ),
            const SizedBox(height: DjlSpace.md),
            BrandField(
              key: const ValueKey('passenger-contactPhone'),
              controller: c.phone,
              focusNode: c.phoneFocus,
              readOnly: readOnly,
              label: 'Phone number',
              helper: phoneHint,
              error: c.errors['contactPhone'],
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumber],
              scrollPadding: scrollPadding,
              onChanged: (_) => c.errors.recheck(c.phoneField),
            ),
          ],
        );
      },
    );
  }

  Widget _input(BuildContext context, PassengerEntry entry, String name) {
    final c = controller;
    final field = c.field(entry, name);
    final key = ValueKey('passenger-${entry.index}-$name');
    void recheck(_) => c.errors.recheck(field);
    return switch (name) {
      'title' => _Choice(
        key: key,
        label: 'Title',
        focusNode: entry.titleFocus,
        options: TravelerDetailRules.titles,
        value: entry.title.value,
        error: c.errors[field.id],
        onChanged: readOnly
            ? null
            : (value) {
                entry.title.value = value;
                c.errors.recheck(field);
              },
      ),
      'gender' => _Choice(
        key: key,
        label: 'Gender',
        focusNode: entry.genderFocus,
        options: TravelerDetailRules.genders,
        value: entry.gender.value,
        error: c.errors[field.id],
        onChanged: readOnly
            ? null
            : (value) {
                entry.gender.value = value;
                c.errors.recheck(field);
              },
      ),
      'givenName' => BrandField(
        key: key,
        controller: entry.givenName,
        focusNode: entry.givenNameFocus,
        readOnly: readOnly,
        label: 'Given names',
        error: c.errors[field.id],
        maxLength: TravelerDetailRules.nameMax,
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.words,
        autofillHints: entry.index == 0
            ? const [AutofillHints.givenName]
            : null,
        scrollPadding: scrollPadding,
        onChanged: recheck,
      ),
      'familyName' => BrandField(
        key: key,
        controller: entry.familyName,
        focusNode: entry.familyNameFocus,
        readOnly: readOnly,
        label: 'Family name',
        error: c.errors[field.id],
        maxLength: TravelerDetailRules.nameMax,
        textInputAction: TextInputAction.next,
        textCapitalization: TextCapitalization.words,
        autofillHints: entry.index == 0
            ? const [AutofillHints.familyName]
            : null,
        scrollPadding: scrollPadding,
        onChanged: recheck,
      ),
      _ => BrandField(
        key: key,
        controller: entry.bornOn,
        focusNode: entry.bornOnFocus,
        readOnly: readOnly,
        label: 'Date of birth',
        placeholder: 'YYYY-MM-DD',
        error: c.errors[field.id],
        maxLength: 10,
        keyboardType: TextInputType.datetime,
        textInputAction: TextInputAction.next,
        autofillHints: entry.index == 0 ? const [AutofillHints.birthday] : null,
        scrollPadding: scrollPadding,
        onChanged: recheck,
      ),
    };
  }
}

/// A labelled single choice (title, gender) with its error under it, in
/// the brand field's label and message styles. Takes focus when it is the
/// first invalid input.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.focusNode,
    required this.options,
    required this.value,
    required this.error,
    required this.onChanged,
    super.key,
  });

  final String label;
  final FocusNode focusNode;
  final Map<String, String> options;
  final String? value;
  final String? error;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final invalid = error != null;
    return Focus(
      focusNode: focusNode,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Text(
              trCopy(context, label),
              style: t.label.copyWith(
                color: invalid ? DjlColor.error : DjlColor.ink,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ChoiceGroup<String>(
            label: label,
            options: [
              for (final MapEntry(key: wire, value: shown) in options.entries)
                ChoiceOption(wire, shown),
            ],
            value: value,
            onChanged: onChanged,
          ),
          AnimatedFieldMessage(error, padding: const EdgeInsets.only(top: 8)),
        ],
      ),
    );
  }
}
