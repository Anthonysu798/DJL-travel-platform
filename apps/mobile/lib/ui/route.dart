/// The route line: a dashed Control Border rule between two anchors with
/// the span on a capsule (nights, duration, days). One of the four marks of
/// "Ticket and Ledger".
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptText;
import 'tokens.dart';
import 'type.dart';

/// A dashed rule between two anchors, with an optional [middle] (a span tag,
/// the plane disc). Spans under [minDashWidth] (110 pt unless a layout
/// sets its own) show only their middle: two stray dashes read as noise.
/// The line is at least as tall as its middle, so a span tag at large text
/// is never cut.
///
/// With [drawIn] it draws from the left in 600 ms the first time it paints
/// (mobile.md 4.6): a card rising in from nothing starts drawing as it
/// shows, not while it is still invisible. Under a [RouteDrawScope] a line
/// with a [drawKey] draws only the first time that key paints in the
/// scope, so a card scrolled away and back, or rebuilt, never draws again
/// (PM decision 132 (14)). Under reduced motion it is already drawn.
///
/// A fare's route line carries one dot per stop ([stops], mobile.md 6.8),
/// spaced evenly between its ends: the web's amber stop dot with a halo of
/// the [ground] it sits on. The line is decorative; the leg's stops
/// sentence ("1 stop · MIA") says the same for screen readers. Its stop
/// dots and end rings grow with the reader's text, capped at 1.5x like the
/// glyphs (PM decision 97), and the line grows tall enough for them.
class RouteLine extends StatefulWidget {
  const RouteLine({
    this.middle,
    this.color,
    this.height = 28,
    this.endRings = true,
    this.drawIn = false,
    this.drawKey,
    this.stops = 0,
    this.ground = DjlColor.paper,
    this.minDashWidth = RouteDashPainter.minDashWidth,
    super.key,
  });

  final Widget? middle;
  final Color? color;
  final double height;
  final bool endRings;
  final bool drawIn;

  /// What this line is in its [RouteDrawScope] (a fare's leg, a skeleton):
  /// it draws in only the first time a line with this key paints there.
  final Object? drawKey;

  /// How many stops to mark on the line.
  final int stops;

  /// The surface under the line, drawn as a halo around each stop dot.
  final Color ground;

  /// Below this width only the middle shows.
  final double minDashWidth;

  @override
  State<RouteLine> createState() => _RouteLineState();
}

class _RouteLineState extends State<RouteLine> {
  /// Whether this line draws in: decided once, when it is first built, so
  /// a rebuild never restarts or cuts the draw.
  bool? _draws;

  /// Whether the draw has started (the line has painted once).
  bool _started = false;

  /// The scope's ledger, read when the line is first built.
  RouteDrawLedger? _ledger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_draws != null) return;
    final key = widget.drawKey;
    final ledger = _ledger = RouteDrawScope.maybeOf(context);
    _draws =
        widget.drawIn &&
        !DjlMotion.reduced(context) &&
        (key == null || ledger == null || !ledger.drawn(key));
  }

  /// The first paint: the draw starts with the next frame, and the scope
  /// keeps that this line has drawn.
  void _painted() {
    if (_started) return;
    _started = true;
    final key = widget.drawKey;
    if (key != null) _ledger?.claim(key);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color ?? DjlColor.control;
    final stops = widget.stops;
    // The markers' scale: the text's, capped at 1.5x.
    final scale = TravelIcons.glyphSize(context, 1);
    Widget line(double progress) => CustomPaint(
      painter: RouteDashPainter(
        color,
        endRings: widget.endRings,
        progress: progress,
        stops: stops,
        ground: widget.ground,
        scale: scale,
        minWidth: widget.minDashWidth,
      ),
    );
    final animate = (_draws ?? false) && !DjlMotion.reduced(context);
    final stopBox = stops > 0
        ? (RouteDashPainter.stopRadius + RouteDashPainter.stopHalo) * 2 * scale
        : 0.0;
    final rule = Positioned.fill(
      child: animate
          ? _FirstPaint(
              onPainted: _painted,
              // Held at its start until the line first paints, then drawn
              // to its end.
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: _started ? 1 : 0),
                duration: DjlMotion.routeDraw,
                curve: DjlMotion.ease,
                builder: (context, value, _) => line(value),
              ),
            )
          : line(1),
    );
    final least = math.max(widget.height, stopBox);
    final middle = widget.middle;
    // The line is at least as tall as its middle (a span tag grows with the
    // reader's text), so the middle is never clipped (PM decision 129 (8)).
    return ExcludeSemantics(
      child: middle == null
          ? SizedBox(
              height: least,
              width: double.infinity,
              child: Stack(children: [rule]),
            )
          : SizedBox(
              width: double.infinity,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: least),
                child: Stack(
                  alignment: Alignment.center,
                  clipBehavior: Clip.none,
                  children: [rule, middle],
                ),
              ),
            ),
    );
  }
}

/// The route lines that have drawn in under a [RouteDrawScope], by their
/// [RouteLine.drawKey]: one per search on a results page.
class RouteDrawLedger {
  final _drawn = <Object>{};

  /// Whether a line with [key] has drawn here.
  bool drawn(Object key) => _drawn.contains(key);

  /// Keeps that a line with [key] has drawn here.
  void claim(Object key) => _drawn.add(key);
}

/// Where route lines remember that they have drawn ([RouteDrawLedger]):
/// a line with a [RouteLine.drawKey] draws in only the first time that key
/// paints under the scope.
class RouteDrawScope extends InheritedWidget {
  const RouteDrawScope({required this.ledger, required super.child, super.key});

  final RouteDrawLedger ledger;

  static RouteDrawLedger? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RouteDrawScope>()?.ledger;

  @override
  bool updateShouldNotify(RouteDrawScope oldWidget) =>
      !identical(ledger, oldWidget.ledger);
}

/// Calls [onPainted] the first time its child paints (a child under a zero
/// opacity does not).
class _FirstPaint extends SingleChildRenderObjectWidget {
  const _FirstPaint({required this.onPainted, required super.child});

  final VoidCallback onPainted;

  @override
  _RenderFirstPaint createRenderObject(BuildContext context) =>
      _RenderFirstPaint(onPainted);

  @override
  void updateRenderObject(BuildContext context, _RenderFirstPaint render) =>
      render.onPainted = onPainted;
}

class _RenderFirstPaint extends RenderProxyBox {
  _RenderFirstPaint(this.onPainted);

  VoidCallback onPainted;
  bool _painted = false;

  @override
  void paint(PaintingContext context, Offset offset) {
    if (!_painted) {
      _painted = true;
      onPainted();
    }
    super.paint(context, offset);
  }
}

/// Paints the route's dashes (and its end rings and stop dots), drawn up to
/// [progress] from the left.
class RouteDashPainter extends CustomPainter {
  RouteDashPainter(
    this.color, {
    this.endRings = true,
    this.progress = 1,
    this.stops = 0,
    this.ground = DjlColor.paper,
    this.scale = 1,
    this.minWidth = minDashWidth,
  });

  final Color color;
  final bool endRings;
  final double progress;
  final int stops;
  final Color ground;

  /// The markers' scale (the reader's text size, capped at 1.5x): stop dots
  /// and end rings grow with it; the dashes do not.
  final double scale;

  /// Below this width only the middle shows, unless a layout sets its own
  /// [minWidth].
  static const minDashWidth = 110.0;

  /// Below this width only the stop dots (and the middle) show.
  final double minWidth;

  /// A stop dot's radius and the halo of ground around it (the web's 8 px
  /// dot with a 3 px ring).
  static const stopRadius = 4.0;
  static const stopHalo = 3.0;

  /// The x of each stop dot on a line [width] wide: evenly spaced between
  /// the ends.
  static List<double> stopOffsets(int stops, double width) => [
    for (var i = 1; i <= stops; i++) width * i / (stops + 1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final y = size.height / 2;
    // A narrow span keeps its stop dots but drops the dashes.
    if (size.width < minWidth) {
      _stops(canvas, size, y, size.width * progress);
      return;
    }
    // The end rings stay wherever the dashes are drawn: a trip stub's line
    // at My Trips' 100% widths keeps them (PM decision 129 (8)).
    final rings = endRings;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final ring = 3.0 * scale;
    final start = rings ? ring * 2 + 1 : 0.0;
    final end = size.width - start;
    final reach = start + (end - start) * progress;
    for (var x = start + 2; x < reach - 2; x += 8) {
      canvas.drawLine(
        Offset(x, y),
        Offset((x + 4).clamp(0, reach - 2), y),
        paint,
      );
    }
    if (rings) {
      final stroke = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      canvas.drawCircle(Offset(ring + .5, y), ring, stroke);
      if (progress >= 1) {
        canvas.drawCircle(Offset(size.width - ring - .5, y), ring, stroke);
      }
    }
    _stops(canvas, size, y, reach);
  }

  /// The stop dots the line has reached, each on a halo of its ground.
  void _stops(Canvas canvas, Size size, double y, double reach) {
    final halo = Paint()..color = ground;
    final dot = Paint()..color = DjlColor.warning;
    for (final x in stopOffsets(stops, size.width)) {
      if (x > reach) break;
      canvas
        ..drawCircle(Offset(x, y), (stopRadius + stopHalo) * scale, halo)
        ..drawCircle(Offset(x, y), stopRadius * scale, dot);
    }
  }

  @override
  bool shouldRepaint(RouteDashPainter old) =>
      old.color != color ||
      old.endRings != endRings ||
      old.progress != progress ||
      old.stops != stops ||
      old.ground != ground ||
      old.scale != scale ||
      old.minWidth != minWidth;
}

/// The capsule on a route line ("2 nights", "4 h 55 min", "3 days").
/// [muted] sets its words in Secondary ink, for the route of a cancelled
/// booking (mobile.md 6.11 to 6.13), which is muted as a whole.
class RouteTag extends StatelessWidget {
  const RouteTag(
    this.text, {
    this.onInk = false,
    this.muted = false,
    super.key,
  });

  final String text;
  final bool onInk;

  /// A cancelled booking's route: the words in Secondary ink. Ignored on
  /// Ink, where nothing is muted.
  final bool muted;

  /// The capsule's padding around its words.
  static const padding = EdgeInsets.symmetric(horizontal: 10, vertical: 5);

  /// The capsule's words, before their colour.
  static TextStyle textStyle(DjlType t) => t.geist(12.5, 620, height: 1.15);

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final ink = onInk ? DjlColor.onInk : (muted ? t.secondary : DjlColor.ink);
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: onInk ? DjlColor.inkRaised : DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        boxShadow: onInk ? null : DjlShadow.ring(.10),
      ),
      // A count stays with its noun ("2 stops", "15 min") when the words
      // wrap at large text (PM decisions 93, 124 and 129 (8)).
      child: KeptText(
        trCopy(context, text),
        style: textStyle(t).copyWith(color: ink),
        plainWhenSafe: true,
      ),
    );
  }
}

/// The Lemon plane disc of the fare ticket: Lemon means "next".
class PlaneDisc extends StatelessWidget {
  const PlaneDisc({this.size = 28, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        color: DjlColor.lemon,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: TravelIcon(
        TravelIcons.flight,
        size: size * .55,
        color: DjlColor.onLemon,
        strokeWidth: 1.8,
      ),
    ),
  );
}

/// One end of a dated route: its [label] ("Check-in"), its large [value]
/// (a time, or the date when no time is known) and the [detail] under it
/// (the date under a time).
///
/// [sentence] is the exact sentence the end stands for when its drawn parts
/// leave something out ("Sat, Feb 6, 2027 · 15:00" behind a large "15:00"
/// over "Sat, Feb 6"). The route reads it in place of the drawn parts, in
/// its one spoken sentence ([spoken]); the end also carries it as its own
/// label in the widget tree, inside the route's excluded semantics, so it
/// is never read twice.
@immutable
class RouteAnchor {
  const RouteAnchor({
    required this.label,
    required this.value,
    this.detail,
    this.sentence,
  });

  final String label;
  final String value;
  final String? detail;
  final String? sentence;

  /// "Check-in Fri, Jan 8 15:00": the label, then the date, then the time;
  /// or the label and the [sentence] ("Check-in Sat, Feb 6, 2027 15:00",
  /// the middle dot dropped as screen readers drop it).
  String get spoken {
    final sentence = this.sentence;
    if (sentence != null) return '$label ${sentence.replaceAll(' · ', ' ')}';
    return [label, ?detail, value].where((part) => part.isNotEmpty).join(' ');
  }
}

/// Two anchors joined by the route line with the [span] on it, read as one
/// sentence ("Check-in Fri, Jan 8 15:00, Check-out Sun, Jan 10 11:00,
/// 2 nights") because the span capsule can drop at large sizes. The anchors
/// stack, with the span between them on a short rule, from 130% text (unless
/// [stackAtLargeText] is off) and whenever the two ends, with a route line
/// between them long enough for the whole span capsule, do not fit side by
/// side in the width given, so an anchor never wraps or overflows and the
/// span is never cut.
///
/// [struck] shows a cancelled booking's route (mobile.md 6.11, 6.13): the
/// values struck and the whole route in Secondary ink.
class DatedRoute extends StatelessWidget {
  const DatedRoute({
    required this.from,
    required this.to,
    required this.span,
    this.onInk = false,
    this.valueStyle,
    this.struck = false,
    this.stackAtLargeText = true,
    super.key,
  });

  final RouteAnchor from;
  final RouteAnchor to;
  final String span;
  final bool onInk;

  /// Whether the anchors stack from 130% text even when they fit side by
  /// side. Off for a route that stays side by side while it fits (the stay
  /// panel, mobile.md 6.7) and stacks only when it does not.
  final bool stackAtLargeText;

  /// The anchors' value style; defaults to [DjlType.figL] (times).
  final TextStyle? valueStyle;

  /// A cancelled booking: struck values, muted ink.
  final bool struck;

  String get semanticLabel => '${from.spoken}, ${to.spoken}, $span';

  /// The space either side of the route line.
  static const _linePadding = 10.0;

  /// The shortest route line worth drawing between the ends.
  static const _minLine = 56.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final muted = struck && !onInk;
    final fg = onInk ? DjlColor.onInk : (muted ? t.secondary : DjlColor.ink);
    final quiet = onInk ? DjlColor.onInkQuiet : t.secondary;
    final rule = onInk ? DjlColor.onInkRule : DjlColor.control;
    final strike = struck ? TextDecoration.lineThrough : null;
    final value = (valueStyle ?? t.figL).copyWith(
      color: fg,
      decoration: strike,
      decorationColor: fg,
    );
    final labelStyle = t.ticketLabel.copyWith(color: quiet);
    final detailStyle = t
        .geist(14, 600, height: 1.25, color: fg)
        .copyWith(decoration: strike, decorationColor: fg);
    Widget anchor(RouteAnchor a, CrossAxisAlignment align) {
      final end = Column(
        crossAxisAlignment: align,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trCopy(context, a.label), style: labelStyle),
          const SizedBox(height: 4),
          Text(trCopy(context, a.value), style: value),
          if (a.detail != null) ...[
            const SizedBox(height: 4),
            Text(trCopy(context, a.detail!), style: detailStyle),
          ],
        ],
      );
      // The end carries its exact sentence as its label; the route around
      // it excludes the ends' semantics and reads them as one sentence, so
      // the sentence is heard once, in the route's label.
      final sentence = a.sentence;
      return sentence == null
          ? end
          : Semantics(label: trCopy(context, sentence), child: end);
    }

    return Semantics(
      label: trCopy(context, semanticLabel),
      excludeSemantics: true,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final scaler = MediaQuery.textScalerOf(context);
          final direction = Directionality.of(context);
          double width(String? text, TextStyle style) {
            if (text == null) return 0;
            final painter = TextPainter(
              text: TextSpan(text: trCopy(context, text), style: style),
              textDirection: direction,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            final measured = painter.width;
            painter.dispose();
            return measured;
          }

          double end(RouteAnchor a) => math.max(
            width(a.label, labelStyle),
            math.max(width(a.value, value), width(a.detail, detailStyle)),
          );
          // The span capsule on the line, whole: its words and its padding
          // (RouteTag). A line too short for dashes shows the capsule alone.
          final tag =
              width(span, RouteTag.textStyle(t)) + RouteTag.padding.horizontal;
          // The two ends, with a route line between them long enough for
          // the whole capsule (and never shorter than a line worth drawing).
          final needed =
              end(from) + end(to) + _linePadding * 2 + math.max(_minLine, tag);
          final stacked =
              (stackAtLargeText && djlStacks(context)) ||
              (constraints.hasBoundedWidth && needed > constraints.maxWidth);
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                anchor(from, CrossAxisAlignment.start),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 12,
                        child: Center(
                          child: Container(width: 1.4, height: 28, color: rule),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: RouteTag(span, onInk: onInk, muted: muted),
                      ),
                    ],
                  ),
                ),
                anchor(to, CrossAxisAlignment.start),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              anchor(from, CrossAxisAlignment.start),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: _linePadding),
                  child: RouteLine(
                    color: rule,
                    middle: RouteTag(span, onInk: onInk, muted: muted),
                  ),
                ),
              ),
              anchor(to, CrossAxisAlignment.end),
            ],
          );
        },
      ),
    );
  }
}
