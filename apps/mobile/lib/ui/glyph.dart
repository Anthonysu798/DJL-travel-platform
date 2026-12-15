/// Glyphs inline with text (PM decision 66): they grow with the reader's
/// text size, capped at 1.5x their base size, while fixed chrome (the tab
/// bar, the navigation bar, 44 pt circles) keeps its size.
library;

import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../core/travel_icons.dart';

/// A glyph leading a line of text (a notice, a tier line, a stamp row, a
/// wait line): it scales with the text, capped at 1.5x, and centres on the
/// text's first line at any text size, so a wrapping sentence keeps its
/// glyph beside its first line.
///
/// Put it first in a `Row(crossAxisAlignment: CrossAxisAlignment.start)`
/// beside the text set in [line].
class LineGlyph extends StatelessWidget {
  const LineGlyph(
    this.icon, {
    required this.size,
    required this.line,
    this.color,
    this.strokeWidth,
    this.iconKey,
    super.key,
  });

  final TravelIconData icon;

  /// The glyph's size at 100% text.
  final double size;

  /// The style of the text beside it: its size and height give the first
  /// line the glyph centres on.
  final TextStyle line;
  final Color? color;
  final double? strokeWidth;

  /// A key for the inner [TravelIcon], for tests that find the glyph.
  final Key? iconKey;

  /// The height of the first line of text set in [style] at the reader's
  /// text size.
  static double lineHeight(BuildContext context, TextStyle style) =>
      MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14) *
      (style.height ?? 1.2);

  @override
  Widget build(BuildContext context) {
    final glyph = TravelIcons.glyphSize(context, size);
    return SizedBox(
      width: glyph,
      height: math.max(glyph, lineHeight(context, line)),
      child: Center(
        child: TravelIcon(
          icon,
          key: iconKey,
          size: glyph,
          color: color,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}
