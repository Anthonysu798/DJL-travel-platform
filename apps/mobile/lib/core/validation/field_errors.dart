import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/widgets.dart';

import '../travel_failure.dart';

/// One input that takes part in form validation.
class ValidatedField {
  const ValidatedField(this.id, this.focusNode, this.check);

  final String id;

  /// Receives focus when this is the first invalid field.
  final FocusNode focusNode;

  /// Returns the message to show, or null when the value is acceptable.
  final String? Function() check;
}

/// Inline error state for one form, matching the web behaviour: submitting
/// shows every problem under its field and focuses the first invalid field; a
/// field that shows an error re-checks as the traveler edits it and clears
/// once the value is valid.
class FieldErrors extends ChangeNotifier {
  final Map<String, String> _messages = {};

  String? operator [](String id) => _messages[id];

  bool get isEmpty => _messages.isEmpty;

  /// Checks [fields] in order. Returns true when all are valid.
  bool validate(List<ValidatedField> fields) {
    _messages.clear();
    ValidatedField? first;
    for (final field in fields) {
      final message = field.check();
      if (message == null) continue;
      _messages[field.id] = message;
      first ??= field;
    }
    notifyListeners();
    if (first == null) return true;
    final target = first.focusNode;
    // Focus after the message renders so assistive technology reads the
    // field together with its error.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (target.context != null) target.requestFocus();
    });
    return false;
  }

  /// The errors shown now, by field, to put back later with [restore].
  Map<String, String> get shown => Map.unmodifiable(_messages);

  /// Shows again the errors [kept] (from [shown]): a sheet whose draft is
  /// discarded puts back the form's errors with its values.
  void restore(Map<String, String> kept) {
    if (mapEquals(kept, _messages)) return;
    _messages
      ..clear()
      ..addAll(kept);
    notifyListeners();
  }

  /// Re-checks [field] if it is currently showing an error.
  void recheck(ValidatedField field) {
    final current = _messages[field.id];
    if (current == null) return;
    final message = field.check();
    if (message == current) return;
    if (message == null) {
      _messages.remove(field.id);
    } else {
      _messages[field.id] = message;
    }
    notifyListeners();
  }

  /// Shows [message] for [id] without a full validation pass.
  void show(String id, String message) {
    _messages[id] = message;
    notifyListeners();
  }

  /// Shows a server validation error under the input that [inputs] maps its
  /// field (Error.error.field) to, and focuses that input. Returns false when
  /// the failure names no field this form shows; the caller then shows the
  /// message on its own. The field name itself is never displayed.
  bool showServer(Object problem, Map<String, ValidatedField> inputs) {
    if (problem is! TravelFailure) return false;
    final target = problem.field == null ? null : inputs[problem.field];
    if (target == null) return false;
    _messages[target.id] = problem.message;
    notifyListeners();
    final node = target.focusNode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (node.context != null) node.requestFocus();
    });
    return true;
  }

  void clear() {
    if (_messages.isEmpty) return;
    _messages.clear();
    notifyListeners();
  }
}
