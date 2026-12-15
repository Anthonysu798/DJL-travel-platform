// Masks every booking reference a golden shows (PM decision 128 (2), the
// AGENTS.md evidence rule), even though every value here is synthetic.
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart';
import 'package:djl_travel/ui/tokens.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A booking reference as the fixtures write one: "SYN-7Q4K-28MX",
/// "DJL-7Q4M2K", or a trip's UUID.
final bookingReferencePattern = RegExp(
  r'^(?:(?:SYN|DJL)-[A-Z0-9]+(?:-[A-Z0-9]+)*'
  r'|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$',
);

/// [span] drawn Ink on an Ink ground: the same runs, laid out the same,
/// read as solid Ink bars.
InlineSpan _inked(InlineSpan span) {
  if (span is! TextSpan) return span;
  final style = span.style ?? const TextStyle();
  return TextSpan(
    text: span.text,
    style: style.foreground == null
        ? style.copyWith(color: DjlColor.ink, backgroundColor: DjlColor.ink)
        : style.copyWith(
            foreground: Paint()..color = DjlColor.ink,
            backgroundColor: DjlColor.ink,
          ),
    children: span.children?.map(_inked).toList(),
    semanticsLabel: span.semanticsLabel,
  );
}

/// Whether [span] is drawn Ink on Ink: masked by [maskBookingReferences].
bool isInked(InlineSpan span) {
  var inked = true;
  span.visitChildren((child) {
    if (child is TextSpan && (child.text ?? '').trim().isNotEmpty) {
      final style = child.style;
      inked =
          inked &&
          style != null &&
          style.backgroundColor == DjlColor.ink &&
          (style.color == DjlColor.ink ||
              style.foreground?.color == DjlColor.ink);
    }
    return true;
  });
  return inked;
}

/// Whether [element] draws a booking reference: the text of a receipt's
/// [ReferenceBlock] (one line, or each of its wrapped groups), or any text
/// that is one ([bookingReferencePattern]: Booking help's ledger row, a
/// receipt document's reference).
bool _isReference(Element element, String text) {
  if (bookingReferencePattern.hasMatch(text.trim())) return true;
  if (RegExp(
    r'^ID\s*[·:]|\btraveler_[a-zA-Z0-9]+|@example\.',
    caseSensitive: false,
  ).hasMatch(text.trim())) {
    return true;
  }
  var inBlock = false;
  element.visitAncestorElements((ancestor) {
    if (ancestor.widget.key == ReferenceBlock.textKey) {
      inBlock = true;
      return false;
    }
    return ancestor.widget is! ReferenceBlock;
  });
  return inBlock;
}

/// Masks every booking reference on screen where it is drawn: its text is
/// set Ink on an Ink ground, so each line of it reads as a solid Ink bar,
/// laid out exactly as before. Being painted where the text is painted, the
/// mask is clipped as the text is and stays under whatever is drawn above
/// it (a docked notice, a sheet, the navigation bar): it never hides a
/// notice or anything else on the page. The label ("Booking reference")
/// and Copy stay in view.
///
/// Call it last, right before the golden is compared: a rebuild of the
/// text draws the words again.
Future<void> maskBookingReferences(WidgetTester tester) async {
  var masked = false;
  for (final element in find.byType(RichText).evaluate()) {
    final paragraph = element.renderObject;
    if (paragraph is! RenderParagraph) continue;
    if (!_isReference(element, paragraph.text.toPlainText())) continue;
    if (isInked(paragraph.text)) continue;
    paragraph.text = _inked(paragraph.text);
    masked = true;
  }
  for (final element in find.byType(EditableText).evaluate()) {
    final editable = (element as StatefulElement).state as EditableTextState;
    final render = editable.renderEditable;
    final text = render.text;
    if (text == null || !_isReference(element, text.toPlainText())) continue;
    if (isInked(text)) continue;
    render.text = _inked(text) as TextSpan;
    masked = true;
  }
  if (masked) await tester.pump();
}
