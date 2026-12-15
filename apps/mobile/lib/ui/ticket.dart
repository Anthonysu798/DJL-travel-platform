/// The search form and its parts: ticket cells on full-width rows with
/// their seams, the Lemon "next" dot, Explore's vertical tabs, the segmented
/// switch, the results header's search stub, and the ticket geometry
/// (notches and perforation) the price stub uses.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptText, WordFit, keepUnitsTogether;
import 'glyph.dart';
import 'layout.dart';
import 'money.dart' show Hairline;
import 'motion.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'type.dart';

/// DJL's ticket geometry (DESIGN.md Ticket Card): a rounded shape with two
/// half-circle notches where a perforation crosses it. On mobile it is used
/// once, by the price stub, so the notch keeps meaning "this is your
/// ticket".
class TicketBorder extends ShapeBorder {
  const TicketBorder({
    this.radius = DjlRadius.priceStub,
    this.notchX,
    this.notchY,
    this.notchRadius = 7,
  });

  final double radius;

  /// A vertical perforation at this x: notches top and bottom.
  final double? notchX;

  /// A horizontal perforation at this y: notches left and right.
  final double? notchY;
  final double notchRadius;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.zero;

  Path _path(Rect rect) {
    final outer = Path()
      ..addRRect(RRect.fromRectAndRadius(rect, Radius.circular(radius)));
    final x = notchX;
    final y = notchY;
    if (x == null && y == null) return outer;
    final cut = Path();
    if (x != null) {
      cut
        ..addOval(
          Rect.fromCircle(
            center: Offset(rect.left + x, rect.top),
            radius: notchRadius,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: Offset(rect.left + x, rect.bottom),
            radius: notchRadius,
          ),
        );
    }
    if (y != null) {
      cut
        ..addOval(
          Rect.fromCircle(
            center: Offset(rect.left, rect.top + y),
            radius: notchRadius,
          ),
        )
        ..addOval(
          Rect.fromCircle(
            center: Offset(rect.right, rect.top + y),
            radius: notchRadius,
          ),
        );
    }
    return Path.combine(PathOperation.difference, outer, cut);
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => _path(rect);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {}

  @override
  ShapeBorder scale(double t) => TicketBorder(
    radius: radius * t,
    notchX: notchX == null ? null : notchX! * t,
    notchY: notchY == null ? null : notchY! * t,
    notchRadius: notchRadius * t,
  );

  @override
  bool operator ==(Object other) =>
      other is TicketBorder &&
      other.radius == radius &&
      other.notchX == notchX &&
      other.notchY == notchY &&
      other.notchRadius == notchRadius;

  @override
  int get hashCode => Object.hash(radius, notchX, notchY, notchRadius);
}

/// A dashed perforation, horizontal or vertical (decorative).
class Perforation extends StatelessWidget {
  const Perforation({
    this.vertical = false,
    this.color = DjlColor.onInkRule,
    this.thickness = 1.4,
    super.key,
  });

  final bool vertical;
  final Color color;
  final double thickness;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: vertical
          ? Size(thickness, double.infinity)
          : Size(double.infinity, thickness),
      painter: PerforationPainter(
        vertical: vertical,
        color: color,
        thickness: thickness,
      ),
    ),
  );
}

/// Paints a [Perforation]: 4 pt dashes every 8 pt.
class PerforationPainter extends CustomPainter {
  PerforationPainter({
    required this.vertical,
    required this.color,
    required this.thickness,
  });

  final bool vertical;
  final Color color;
  final double thickness;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = thickness
      ..strokeCap = StrokeCap.round;
    final length = vertical ? size.height : size.width;
    for (var t = 2.0; t < length - 2; t += 8) {
      final end = math.min(t + 4, length - 2);
      if (vertical) {
        canvas.drawLine(
          Offset(size.width / 2, t),
          Offset(size.width / 2, end),
          paint,
        );
      } else {
        canvas.drawLine(
          Offset(t, size.height / 2),
          Offset(end, size.height / 2),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(PerforationPainter old) =>
      old.vertical != vertical ||
      old.color != color ||
      old.thickness != thickness;
}

/// The Lemon dot of the next unanswered ticket row (the web search card's
/// dot). It sits beside the row's label, in the margin before it and
/// centred on the label's first line, so it never covers a glyph at any
/// text size; a 1 px Ink ring keeps the Lemon legible on Paper. It grows
/// with the text (capped at 1.25x, so it stays inside the ticket's margin),
/// appears with a scale from 0.25 and a fade, and moves as rows fill; under
/// reduced motion it appears at once.
class NextDot extends StatelessWidget {
  const NextDot({
    required this.child,
    this.show = true,
    this.lineHeight,
    super.key,
  });

  /// The label the dot marks.
  final Widget child;
  final bool show;

  /// The height of the label's first line; the dot centres on it. Null
  /// centres the dot on a one-line label at the reader's text size.
  final double? lineHeight;

  /// The dot's diameter at 100% text, and the space between it and the
  /// label.
  static const size = 9.0;
  static const gap = 4.0;

  /// The dot's diameter at the reader's text size.
  static double sizeOf(BuildContext context) =>
      math.min(TravelIcons.glyphSize(context, size), size * 1.25);

  /// How far the dot reaches before the label's start edge.
  static double reachOf(BuildContext context) => sizeOf(context) + gap;

  @override
  Widget build(BuildContext context) {
    final duration = DjlMotion.of(context, DjlMotion.state);
    final dot = sizeOf(context);
    final line =
        lineHeight ?? MediaQuery.textScalerOf(context).scale(12.5) * 1.2;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        child,
        PositionedDirectional(
          start: -(dot + gap),
          top: (line - dot) / 2,
          child: ExcludeSemantics(
            child: AnimatedOpacity(
              opacity: show ? 1 : 0,
              duration: duration,
              curve: DjlMotion.ease,
              child: AnimatedScale(
                scale: show ? 1 : .25,
                duration: duration,
                curve: DjlMotion.ease,
                child: Container(
                  width: dot,
                  height: dot,
                  decoration: BoxDecoration(
                    color: DjlColor.lemon,
                    shape: BoxShape.circle,
                    boxShadow: DjlShadow.ring(.16),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One cell of the search ticket: a label over a value (and an optional
/// detail), one button read as "label · value" (for example
/// "Check-in · Fri, Jan 8, 2027"), which opens its own picker.
///
/// States: filled; empty (the [placeholder], with the Lemon [NextDot] when
/// it is the [next] row to answer); invalid ([error]: an Error label and
/// ring, marked invalid with "Error: …" as its hint); locked (a search is
/// running, so [onTap] is null).
class TicketCell extends StatelessWidget {
  const TicketCell({
    required this.label,
    this.value,
    this.placeholder,
    this.detail,
    this.icon,
    this.onTap,
    this.next = false,
    this.error,
    this.end = false,
    this.valueStyle,
    this.spokenValue,
    this.focusNode,
    this.expand = true,
    this.valueScaler,
    super.key,
  });

  final String label;
  final String? value;
  final String? placeholder;
  final String? detail;
  final TravelIconData? icon;
  final VoidCallback? onTap;
  final bool next;
  final String? error;

  /// Aligns the cell to the trailing edge (the second anchor of a route).
  final bool end;

  /// Merged over the value's 20 / 720 style (the destination is 24).
  final TextStyle? valueStyle;

  /// The value as read aloud when it differs from what is drawn (a drawn
  /// "Fri, Jan 8" over "2027" reads "Fri, Jan 8, 2027").
  final String? spokenValue;
  final FocusNode? focusNode;

  /// Fills the width it is given (a full-width row of the ticket); false
  /// for an anchor that sizes to its text on a route line.
  final bool expand;

  /// The value's own text scaler, when a route line sets its two anchors a
  /// little smaller so both stay on one line (the hotel stay dates, PM
  /// decision 125); null follows the reader's size.
  final TextScaler? valueScaler;

  String get semanticLabel =>
      '$label · ${spokenValue ?? value ?? placeholder ?? ''}';

  /// The padding inside a cell's ring on each side of its words.
  static const margin = 6.0;

  /// The cell's ring (Error when invalid, clear otherwise).
  static const ring = 1.5;

  /// From a cell's edge to its words: its ring and its padding.
  static const edge = margin + ring;

  /// The room a cell's padding and ring take beside its words.
  static const inset = edge * 2;

  /// The width a cell with these words takes when none of its lines wraps
  /// at the reader's text size: its widest line (the label with its glyph,
  /// the value, the detail) and its [inset], rounded up.
  static double naturalWidth(
    BuildContext context, {
    required String label,
    required String value,
    String? detail,
    TextStyle? valueStyle,
    TravelIconData? icon,
    TextScaler? valueScaler,
  }) {
    final t = DjlType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double measure(String text, TextStyle style, [TextScaler? own]) {
      final painter = TextPainter(
        text: TextSpan(text: trCopy(context, text), style: style),
        textDirection: direction,
        textScaler: own ?? scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    final glyph = icon == null ? 0.0 : TravelIcons.glyphSize(context, 16) + 6;
    final widest = [
      glyph + measure(label, t.ticketLabel),
      measure(
        value,
        t.geist(20, 720, height: 1.2).merge(valueStyle),
        valueScaler,
      ),
      if (detail != null) measure(detail, t.caption),
    ].reduce(math.max);
    return (widest + inset).ceilToDouble() + 1;
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final invalid = error != null;
    final empty = value == null || value!.isEmpty;
    final labelColor = invalid ? DjlColor.error : t.secondary;
    final align = end ? CrossAxisAlignment.end : CrossAxisAlignment.start;
    // The glyph grows with the text (capped at 1.5x) and centres on the
    // label's first line, as the next dot does.
    final firstLine = math.max(
      LineGlyph.lineHeight(context, t.ticketLabel),
      icon == null ? 0.0 : TravelIcons.glyphSize(context, 16),
    );
    final labelRow = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (icon != null) ...[
          LineGlyph(
            icon!,
            size: 16,
            line: t.ticketLabel,
            color: labelColor,
            strokeWidth: TravelIcons.restStroke,
          ),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Padding(
            padding: EdgeInsets.only(
              top: math.max(
                0,
                (firstLine - LineGlyph.lineHeight(context, t.ticketLabel)) / 2,
              ),
            ),
            child: Text(
              trCopy(context, label),
              style: t.ticketLabel.copyWith(color: labelColor),
            ),
          ),
        ),
      ],
    );
    return Pressable(
      onTap: onTap,
      semanticLabel: trCopy(context, semanticLabel),
      semanticHint: trCopy(context, invalid ? 'Error: $error' : null),
      invalid: invalid,
      alignment: end
          ? AlignmentDirectional.centerEnd
          : AlignmentDirectional.centerStart,
      borderRadius: BorderRadius.circular(DjlRadius.control),
      focusNode: focusNode,
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.fast),
        width: expand ? double.infinity : null,
        padding: const EdgeInsets.all(margin),
        decoration: BoxDecoration(
          // Paper under the cell keeps the error ring outside it.
          color: invalid ? DjlColor.paper : null,
          borderRadius: BorderRadius.circular(DjlRadius.control),
          border: Border.all(
            color: invalid ? DjlColor.error : Colors.transparent,
            width: ring,
          ),
          boxShadow: invalid
              ? [
                  BoxShadow(
                    color: DjlColor.error.withValues(alpha: .14),
                    spreadRadius: 3,
                  ),
                ]
              : null,
        ),
        child: Column(
          crossAxisAlignment: align,
          mainAxisSize: MainAxisSize.min,
          children: [
            NextDot(
              show: next && empty && !invalid,
              lineHeight: firstLine,
              child: labelRow,
            ),
            const SizedBox(height: 4),
            // "Mon, Feb 8": drawn as written, its date bound and set
            // smaller only where a line would split it (PM decisions 93
            // and 124).
            KeptText(
              trCopy(context, empty ? (placeholder ?? '') : value!),
              textScaler: empty ? null : valueScaler,
              textAlign: end ? TextAlign.end : TextAlign.start,
              style: empty
                  ? t.geist(20, 560, height: 1.2, color: t.secondary)
                  : t.geist(20, 720, height: 1.2).merge(valueStyle),
              plainWhenSafe: true,
            ),
            if (detail != null && !empty) ...[
              const SizedBox(height: 2),
              Text(trCopy(context, detail!), style: t.caption),
            ],
          ],
        ),
      ),
    );
  }
}

/// The search form (Explore C, "the form is the page"): no card around it.
/// It opens with its landmark ("Find a stay", "Find a flight", "Rent a car")
/// unless its host sets the landmark above it ([TicketLandmarkAbove]:
/// Explore, on the cove's foot over the vertical tabs). Then the fields as
/// full-width rows on the page, each a small label over a large value,
/// separated by hairline seams ([TicketSeam]) and aligned to the gutter: the
/// [face], then the party (or driver age) [stubLead]; and one full-width Ink
/// [action] ends the form. The same form shows in the ticket sheet over the
/// results.
///
/// [error] is the one Error Surface line under the form that names what is
/// missing (the exact FieldRules sentence); Search is never disabled for it.
/// While [locked] a search runs: the rows ignore taps and the action shows
/// its progress.
class SearchTicket extends StatelessWidget {
  const SearchTicket({
    required this.landmark,
    required this.face,
    required this.stubLead,
    required this.action,
    this.error,
    this.locked = false,
    this.footer,
    this.namesRoute = false,
    super.key,
  });

  final String landmark;
  final List<Widget> face;

  /// The last row: the party, or the driver age.
  final Widget stubLead;

  /// The full-width Ink action that ends the form.
  final Widget action;
  final String? error;
  final bool locked;

  /// Shown under the action (the Retry-After countdown).
  final Widget? footer;

  /// Whether the landmark also names the route (one per screen).
  final bool namesRoute;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final error = this.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!TicketLandmarkAbove.of(context)) ...[
          Semantics(
            header: true,
            namesRoute: namesRoute ? true : null,
            // The landmark keeps the 1.5x title cap (PM decision 124).
            child: FitText.title(trCopy(context, landmark), style: t.section),
          ),
          const SizedBox(height: DjlSpace.xxs),
        ],
        IgnorePointer(
          ignoring: locked,
          child: TicketRows(
            children: [
              ...face,
              const TicketSeam(),
              stubLead,
              const TicketSeam(),
            ],
          ),
        ),
        const SizedBox(height: DjlSpace.md),
        // The action at the full width; the footer (the Retry-After wait)
        // under it, 4 pt clear of it only while it shows.
        FitRow(
          stacked: true,
          runGap: 0,
          footerGap: DjlSpace.xxs,
          lead: _ActionMark(
            probe: TicketLandmarkAbove.probeOf(context),
            child: action,
          ),
          trailing: const SizedBox.shrink(),
          footer: footer,
        ),
        SizeMotion(
          alignment: Alignment.topCenter,
          child: error == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: DjlSpace.sm),
                  child: _TicketError(error),
                ),
        ),
      ],
    );
  }
}

/// Tells the [SearchTicket]s under it that their host shows the landmark
/// above them (Explore sets it on the cove's foot, over the vertical tabs),
/// so they show none of their own. With an [actionProbe], the ticket under
/// it reports where its action is laid out, so the host can keep the
/// action on its first screen (Explore, R13 F-R13-01).
class TicketLandmarkAbove extends InheritedWidget {
  const TicketLandmarkAbove({
    required super.child,
    this.actionProbe,
    super.key,
  });

  final TicketActionProbe? actionProbe;

  /// Whether a host above [context] shows the ticket's landmark.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TicketLandmarkAbove>() != null;

  /// The probe the host above [context] reads the ticket's action from.
  static TicketActionProbe? probeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<TicketLandmarkAbove>()?.actionProbe;

  @override
  bool updateShouldNotify(TicketLandmarkAbove oldWidget) => false;
}

/// Where a [SearchTicket]'s full-width action is laid out, for the host
/// that set it in [TicketLandmarkAbove.actionProbe].
class TicketActionProbe {
  RenderBox? _box;

  /// The action's box while it is laid out; null otherwise.
  RenderBox? get box {
    final box = _box;
    return box != null && box.attached && box.hasSize ? box : null;
  }
}

/// Marks the ticket's action for its host's [TicketActionProbe].
class _ActionMark extends SingleChildRenderObjectWidget {
  const _ActionMark({required this.probe, required super.child});

  final TicketActionProbe? probe;

  @override
  _RenderActionMark createRenderObject(BuildContext context) =>
      _RenderActionMark(probe);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderActionMark renderObject,
  ) {
    renderObject.probe = probe;
  }
}

class _RenderActionMark extends RenderProxyBox {
  _RenderActionMark(this.probe);

  TicketActionProbe? probe;

  @override
  void performLayout() {
    super.performLayout();
    probe?._box = this;
  }

  @override
  void detach() {
    if (identical(probe?._box, this)) probe?._box = null;
    super.detach();
  }
}

/// The search form's rows, full width on the page. A [TicketCell] keeps its
/// ring and padding ([TicketCell.edge]) between its edge and its words; the
/// rows reach that far past each side of the form, so the cells' words, and
/// the [TicketSeam]s between them, sit on the page gutter.
class TicketRows extends StatelessWidget {
  const TicketRows({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth + 2 * TicketCell.edge;
      return OverflowBox(
        minWidth: width,
        maxWidth: width,
        fit: OverflowBoxFit.deferToChild,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    },
  );
}

/// The hairline seam between two rows of the search form, from gutter to
/// gutter inside [TicketRows].
class TicketSeam extends StatelessWidget {
  const TicketSeam({super.key});

  /// The space above and below the hairline; with a cell's own padding it
  /// keeps 12 pt between the seam and a row's words.
  static const space = 6.0;

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: TicketCell.edge, vertical: space),
    child: Hairline(),
  );
}

/// A refusal on the search ticket that, when it appears or names another
/// rule, is announced and scrolled into view above whatever floats over the
/// page's foot (the iOS tab capsule, through [MediaQuery.paddingOf]) once it
/// has grown in (PM decision 132 (10)): the ticket's error line, and the
/// rules a car rental's ends show under their dates ([TicketAlert]).
mixin _RevealsError<T extends StatefulWidget> on State<T> {
  /// The space kept between the refusal and what floats under it.
  static const clearance = DjlSpace.sm;

  /// Waits for the refusal to grow in before revealing it.
  Timer? _grown;

  @override
  void dispose() {
    _grown?.cancel();
    super.dispose();
  }

  /// After this frame: announces [message], and reveals this widget once it
  /// has grown in over [grow] (at once under reduced motion), so the page
  /// scrolls once, to the right place.
  void showError(String message, Duration grow) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _announce(message);
      final wait = DjlMotion.of(context, grow);
      _grown?.cancel();
      if (wait == Duration.zero) {
        _reveal();
      } else {
        _grown = Timer(wait, () {
          if (mounted) _reveal();
        });
      }
    });
  }

  /// A polite live region carries it on Android; VoiceOver does not read a
  /// live region that appears, so iOS also announces it.
  void _announce(String message) {
    if (Theme.of(context).platform != TargetPlatform.iOS ||
        !MediaQuery.supportsAnnounceOf(context)) {
      return;
    }
    SemanticsService.sendAnnouncement(
      View.of(context),
      trCopy(context, 'Error: $message'),
      Directionality.of(context),
    );
  }

  /// Scrolls the page holding the ticket just far enough for the whole
  /// refusal to sit [clearance] above the page's bottom padding (the
  /// floating tab bar), never further than the page scrolls.
  void _reveal() {
    final box = context.findRenderObject();
    final scrollable = Scrollable.maybeOf(context);
    if (box is! RenderBox || !box.hasSize || scrollable == null) return;
    final position = scrollable.position;
    if (position.axis != Axis.vertical) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    if (viewport == null) return;
    final floating = MediaQuery.paddingOf(context).bottom;
    // The offset that puts the refusal's foot at the viewport's foot, then
    // lifted clear of what floats over it.
    final foot = viewport.getOffsetToReveal(box, 1).offset;
    final target = math.min(
      foot + floating + clearance,
      position.maxScrollExtent,
    );
    if (target <= position.pixels) return;
    final duration = DjlMotion.of(context, DjlMotion.state);
    if (duration == Duration.zero) {
      position.jumpTo(target);
    } else {
      unawaited(
        position.animateTo(target, duration: duration, curve: DjlMotion.ease),
      );
    }
  }
}

/// A rule a ticket field shows under itself ([child], the field's error
/// message, for [message]): when [message] appears or changes it is
/// announced and scrolled clear of the floating tab bar once it has grown
/// in over [grow], as the ticket's error line is (PM decision 132 (10)).
/// The car rental's ends use it for the rules Done or Search shows (PM
/// decisions 118 and 132 (11)).
class TicketAlert extends StatefulWidget {
  const TicketAlert({
    required this.message,
    required this.child,
    this.grow = DjlMotion.errorIn,
    super.key,
  });

  final String? message;
  final Widget child;

  /// How long [child] takes to grow in.
  final Duration grow;

  @override
  State<TicketAlert> createState() => _TicketAlertState();
}

class _TicketAlertState extends State<TicketAlert> with _RevealsError {
  @override
  void initState() {
    super.initState();
    if (widget.message case final message?) showError(message, widget.grow);
  }

  @override
  void didUpdateWidget(TicketAlert oldWidget) {
    super.didUpdateWidget(oldWidget);
    final message = widget.message;
    if (message != null && message != oldWidget.message) {
      showError(message, widget.grow);
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The ticket's error line. When it appears, or names another field, it
/// is scrolled into view above whatever floats over the page's foot (the
/// iOS tab capsule, through [MediaQuery.paddingOf]) once it has grown in,
/// and announced (PM decision 132 (10)): a polite live region, and on iOS
/// an announcement as well, since VoiceOver does not read a live region
/// that appears.
class _TicketError extends StatefulWidget {
  const _TicketError(this.message);

  final String message;

  @override
  State<_TicketError> createState() => _TicketErrorState();
}

class _TicketErrorState extends State<_TicketError> with _RevealsError {
  @override
  void initState() {
    super.initState();
    showError(widget.message, DjlMotion.status);
  }

  @override
  void didUpdateWidget(_TicketError oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.message != widget.message) {
      showError(widget.message, DjlMotion.status);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(14.5, 600, height: 1.35, color: DjlColor.error);
    final message = widget.message;
    return Semantics(
      container: true,
      liveRegion: true,
      label: trCopy(context, 'Error: $message'),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: DjlColor.errorSurface,
          borderRadius: BorderRadius.circular(DjlRadius.control),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              TravelIcons.error,
              size: 18,
              line: style,
              color: DjlColor.error,
              strokeWidth: 1.8,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(trCopy(context, message), style: style)),
          ],
        ),
      ),
    );
  }
}

/// The results header's capsule: the search in one line ("Toronto" over
/// "Fri, Jan 8 – Sun, Jan 10 · 1 guest") with an edit glyph. Tapping it
/// opens the same ticket as a sheet, prefilled. It reads as "Edit search:
/// …"; pass [semanticLabel] to word the dates for listening ("Fri, Jan 8 to
/// Sun, Jan 10"). Its lines keep their units together and break at their
/// " · " separators (PM decision 93, [keepUnitsTogether]): "1 guest" and
/// "Sat, Feb 6" never split, even at 200% text.
class SearchStub extends StatelessWidget {
  const SearchStub({
    required this.title,
    required this.subtitle,
    this.onTap,
    this.semanticLabel,
    super.key,
  });

  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final String? semanticLabel;

  /// The capsule's side paddings and the gaps beside its two glyphs.
  static const _start = 16.0;
  static const _end = 14.0;
  static const _gaps = 12.0 + 10.0;

  /// Whether the capsule keeps its pill shape: while its two lines stay two
  /// lines. Once the search wraps further it takes the control radius (14),
  /// so a tall capsule never turns into a disc that clips its words (PM
  /// decision 109).
  static bool pillShaped(
    BuildContext context, {
    required String title,
    required String subtitle,
    required double width,
  }) {
    final t = DjlType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final room =
        width - _start - _end - _gaps - TravelIcons.glyphSize(context, 20) * 2;
    // Each line as drawn: bound and fitted as [_line] sets it.
    int lines(String text, TextStyle style) {
      final resolved = WordFit.resolve(context, style);
      if (text.contains('\u2192')) {
        final kept = keepUnitsTogether(text);
        return RouteText.lineCount(
          kept,
          style,
          room,
          scaler: RouteText.scalerFor(kept, resolved, room, scaler: scaler),
        );
      }
      final fitted = KeptText.fit(text, resolved, room, scaler: scaler);
      return RouteText.lineCount(
        fitted.text,
        style,
        room,
        scaler: fitted.scaler,
      );
    }

    return lines(title, _titleStyle(t)) + lines(subtitle, _subtitleStyle(t)) <=
        2;
  }

  /// Whether the capsule scrolls with its results list rather than sitting
  /// in the bar beside Back (PM decision 124): from the unpin size
  /// ([djlUnpins], where the price stubs unpin into their pages), so at
  /// large text it never floats over the first card. Back stays in the bar.
  static bool scrolls(BuildContext context) => djlUnpins(context);

  /// The capsule as its results list's first row ([scrolls]), at the full
  /// width of the list, with the gap under it.
  Widget inList() => Padding(
    padding: const EdgeInsets.only(bottom: DjlSpace.md),
    child: this,
  );

  static TextStyle _titleStyle(DjlType t) => t.geist(16, 680, height: 1.2);
  static TextStyle _subtitleStyle(DjlType t) =>
      t.caption.copyWith(height: 1.25);

  /// A line of the capsule: its route arrows drawn as the glyph (PM
  /// decision 107), its units kept together, never clipped or split: a line
  /// whose code or date is wider than the capsule is set just small enough
  /// to fit (PM decision 124).
  static Widget _line(String text, TextStyle style) => text.contains('\u2192')
      ? RouteText(keepUnitsTogether(text), style: style)
      : KeptText(text, style: style);

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable(
      onTap: onTap,
      semanticLabel: trCopy(
        context,
        semanticLabel ?? 'Edit search: $title, $subtitle',
      ),
      pressedScale: DjlMotion.cardPressScale,
      // The capsule takes the full width it is given, never its content's
      // (PM decision 109).
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bounded = constraints.hasBoundedWidth;
          final pill =
              !bounded ||
              pillShaped(
                context,
                title: title,
                subtitle: subtitle,
                width: constraints.maxWidth,
              );
          return Container(
            width: bounded ? constraints.maxWidth : null,
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsetsDirectional.fromSTEB(_start, 8, _end, 8),
            decoration: BoxDecoration(
              color: DjlColor.paper,
              borderRadius: BorderRadius.circular(
                pill ? DjlRadius.pill : DjlRadius.control,
              ),
              boxShadow: DjlShadow.float,
              border: djlHighContrast(context)
                  ? Border.all(color: DjlColor.control)
                  : null,
            ),
            child: Row(
              children: [
                const TravelIcon(
                  TravelIcons.search,
                  size: 20,
                  color: DjlColor.ink,
                  strokeWidth: 1.8,
                  scaleWithText: true,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _line(title, _titleStyle(t)),
                      _line(subtitle, _subtitleStyle(t)),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                const TravelIcon(
                  TravelIcons.edit,
                  size: 20,
                  color: DjlColor.ink,
                  strokeWidth: 1.7,
                  scaleWithText: true,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// One choice of the [VerticalSwitch].
@immutable
class VerticalChoice {
  const VerticalChoice(this.label, this.icon);

  final String label;
  final TravelIconData icon;
}

/// A segmented switch: a sliding Lemon pill on a frosted capsule, or on a
/// Desk tray (the flight ticket's One way · Round trip). Each segment is
/// announced with its selected state.
///
/// The three segments share the width in thirds at every text size up to
/// 175%, with their glyphs: beside the label while both fit, above it when
/// only that fits. From 175% the glyphs drop. At 200% (or whenever a label
/// does not fit its third) the switch scrolls sideways, each segment at
/// least a third wide, keeping the selected segment in view by scrolling
/// itself alone, never the page: after the first frame, on every change
/// of selection and whenever its width or its labels' widths change (PM
/// decision 109). Labels never truncate. The pill slides in 220 ms
/// (instant under reduced motion).
class VerticalSwitch extends StatefulWidget {
  const VerticalSwitch({
    required this.choices,
    required this.selected,
    required this.onSelected,
    this.frosted = true,
    super.key,
  });

  final List<VerticalChoice> choices;
  final int selected;
  final ValueChanged<int>? onSelected;

  /// Over a photograph (the cove): frosted white; otherwise a Desk tray.
  final bool frosted;

  /// From this text size the glyphs drop.
  static const glyphsUntil = 1.75;

  /// From this text size the switch scrolls sideways.
  static const scrollsFrom = 2.0;

  @override
  State<VerticalSwitch> createState() => _VerticalSwitchState();
}

/// How the segments are laid out at the current width and text size.
enum _SwitchFit { inline, stacked, labels, scroll }

class _VerticalSwitchState extends State<VerticalSwitch> {
  final _keys = <int, GlobalKey>{};
  final _rail = ScrollController();

  GlobalKey _key(int index) => _keys.putIfAbsent(index, GlobalKey.new);

  /// The selection, width and widest label the scrolling switch last
  /// revealed its selection for.
  (int, double, double)? _revealed;

  /// Reveals the selection once per layout that could have moved it out of
  /// view: the first scrolling frame, a new selection (animated), a new
  /// width or new label widths (fonts, text size).
  void _revealFor(double width, double widest) {
    final key = (widget.selected, width, widest);
    final last = _revealed;
    if (last == key) return;
    _revealed = key;
    _reveal(animate: last != null && last.$1 != widget.selected);
  }

  @override
  void dispose() {
    _rail.dispose();
    super.dispose();
  }

  /// Keeps the selected segment in view when the switch scrolls; the page
  /// around it never moves.
  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _keys[widget.selected]?.currentContext;
      if (!mounted || target == null) return;
      revealInOwnScroll(
        _rail,
        target,
        duration: animate
            ? DjlMotion.of(context, DjlMotion.state)
            : Duration.zero,
        curve: DjlMotion.ease,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final contrast = djlHighContrast(context);
    final duration = DjlMotion.of(context, DjlMotion.state);
    final labelStyle = t.geist(16, 650, height: 1.2);
    final background = contrast
        ? DjlColor.paper
        : widget.frosted
        ? DjlColor.frost
        : DjlColor.desk;
    TextStyle styleFor(bool on) => labelStyle.copyWith(
      color: on ? DjlColor.ink : t.secondary,
      fontVariations: [FontVariation('wght', t.weightFor(on ? 700 : 560))],
      fontWeight: DjlType.nearestWeight(t.weightFor(on ? 700 : 560)),
    );
    Widget segment(
      int index, {
      required bool fill,
      required _SwitchFit fit,
      required double padding,
    }) {
      final choice = widget.choices[index];
      final on = index == widget.selected;
      final fg = on ? DjlColor.onLemon : t.secondary;
      final glyph = TravelIcon(
        choice.icon,
        size: 20,
        color: fg,
        strokeWidth: on ? TravelIcons.selectedStroke : TravelIcons.restStroke,
        scaleWithText: true,
      );
      final label = Text(
        trCopy(context, choice.label),
        softWrap: false,
        textAlign: TextAlign.center,
        style: styleFor(on),
      );
      final Widget content = switch (fit) {
        _SwitchFit.inline => Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [glyph, const SizedBox(width: 8), label],
        ),
        _SwitchFit.stacked => Column(
          mainAxisSize: MainAxisSize.min,
          children: [glyph, const SizedBox(height: 2), label],
        ),
        _SwitchFit.labels || _SwitchFit.scroll => label,
      };
      return Pressable(
        key: _key(index),
        onTap: widget.onSelected == null
            ? null
            : () {
                if (index != widget.selected) widget.onSelected!(index);
              },
        semanticLabel: trCopy(context, choice.label),
        selected: on,
        selectionClick: true,
        child: AnimatedContainer(
          duration: duration,
          curve: DjlMotion.ease,
          constraints: const BoxConstraints(minHeight: 44),
          padding: EdgeInsets.symmetric(
            horizontal: padding,
            vertical: fit == _SwitchFit.stacked ? 6 : 0,
          ),
          alignment: Alignment.center,
          decoration: fill
              ? BoxDecoration(
                  color: on ? DjlColor.lemon : Colors.transparent,
                  borderRadius: BorderRadius.circular(DjlRadius.pill),
                )
              : null,
          child: content,
        ),
      );
    }

    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        boxShadow: widget.frosted ? DjlShadow.float : null,
        border: contrast ? Border.all(color: DjlColor.control) : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        child: BackdropFilter(
          enabled: widget.frosted && !contrast,
          filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: ColoredBox(
            color: background,
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final count = widget.choices.length;
                  final third = constraints.maxWidth / count;
                  final scaler = MediaQuery.textScalerOf(context);
                  // The widest label, set in the selected weight so a
                  // segment fits whichever is selected.
                  var widest = 0.0;
                  for (final choice in widget.choices) {
                    final painter = TextPainter(
                      text: TextSpan(
                        text: trCopy(context, choice.label),
                        style: styleFor(true),
                      ),
                      textDirection: TextDirection.ltr,
                      textScaler: scaler,
                      maxLines: 1,
                    )..layout();
                    if (painter.width > widest) widest = painter.width;
                    painter.dispose();
                  }
                  final glyph = TravelIcons.glyphSize(context, 20);
                  final glyphs =
                      djlTextScale(context) < VerticalSwitch.glyphsUntil;
                  // The roomiest padding (16, then 10, then 6 a side) at
                  // which [width] fits a third; null when none does.
                  double? fitting(double width) {
                    for (final padding in const [16.0, 10.0, 6.0]) {
                      if (width + padding * 2 <= third) return padding;
                    }
                    return null;
                  }

                  _SwitchFit fit;
                  double? padding;
                  if (djlTextScale(context) >= VerticalSwitch.scrollsFrom) {
                    fit = _SwitchFit.scroll;
                  } else if (glyphs &&
                      (padding = fitting(widest + glyph + 8)) != null) {
                    fit = _SwitchFit.inline;
                  } else if (glyphs &&
                      (padding = fitting(math.max(widest, glyph))) != null) {
                    fit = _SwitchFit.stacked;
                  } else if ((padding = fitting(widest)) != null) {
                    fit = _SwitchFit.labels;
                  } else {
                    fit = _SwitchFit.scroll;
                  }
                  final pad = padding ?? 16;
                  if (fit == _SwitchFit.scroll) {
                    // 200% text, or too long for thirds: scroll sideways,
                    // each segment its own width but at least a third, the
                    // selection painted on its own pill and kept in view.
                    _revealFor(constraints.maxWidth, widest);
                    return SingleChildScrollView(
                      controller: _rail,
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (var i = 0; i < count; i++)
                            ConstrainedBox(
                              constraints: BoxConstraints(minWidth: third),
                              child: segment(
                                i,
                                fill: true,
                                fit: fit,
                                padding: pad,
                              ),
                            ),
                        ],
                      ),
                    );
                  }
                  _revealed = null;
                  return Stack(
                    children: [
                      AnimatedPositionedDirectional(
                        duration: duration,
                        curve: DjlMotion.ease,
                        start: third * widget.selected,
                        top: 0,
                        bottom: 0,
                        width: third,
                        child: const DecoratedBox(
                          decoration: BoxDecoration(
                            color: DjlColor.lemon,
                            borderRadius: BorderRadius.all(
                              Radius.circular(DjlRadius.pill),
                            ),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (var i = 0; i < count; i++)
                            Expanded(
                              child: segment(
                                i,
                                fill: false,
                                fit: fit,
                                padding: pad,
                              ),
                            ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Hotels · Flights · Cars under Explore's landmark (Explore C): a text tab
/// row, the labels without glyphs, the selected one in Ink at 700 over a
/// 3 dp Ink underline, the others Secondary, a hairline under the whole
/// row. Each vertical keeps its own search; each tab is announced as a
/// button with its selected state, takes keyboard focus with the focus
/// ring, and is at least the platform's target (48 dp, 44 pt) tall and
/// wide.
///
/// The tabs keep the width of their selected weight, so nothing shifts as
/// the selection moves; the underline fades across in 220 ms (at once
/// under reduced motion). They sit 28 pt apart, 16 when that does not fit,
/// and closer still, down to 8, when even that does not fit. All three are
/// always in view and the row never scrolls (R13 capture F-R13-iOS-2):
/// when the labels do not fit side by side even 8 apart (AX5 on a phone),
/// the tabs share the row evenly and the labels are set just small enough
/// for the widest to fit its share ([WordFit.scalerFor], never below the
/// body size at 100%), all three at that one size, rather than split
/// inside the word, scroll or be cut. Labels never truncate.
class VerticalTabs extends StatelessWidget {
  const VerticalTabs({
    required this.labels,
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final List<String> labels;
  final int selected;
  final ValueChanged<int>? onSelected;

  /// The selected tab's underline.
  static const underline = 3.0;

  /// The space between two tabs, the tighter space when that does not fit,
  /// and the least they keep before they share the row.
  static const gap = 28.0;
  static const tightGap = DjlSpace.md;
  static const leastGap = DjlSpace.xs;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final duration = DjlMotion.of(context, DjlMotion.state);
    final target = DjlSpace.target(context);
    TextStyle styleFor(bool on) {
      final weight = t.weightFor(on ? 700 : 600);
      return t
          .geist(16, 650, height: 1.2)
          .copyWith(
            color: on ? DjlColor.ink : t.secondary,
            fontVariations: [FontVariation('wght', weight)],
            fontWeight: DjlType.nearestWeight(weight),
          );
    }

    final reader = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    // Each label at the selected weight and [scaler]: the width its tab
    // keeps.
    List<double> widthsAt(TextScaler scaler) => [
      for (final label in labels)
        () {
          final painter = TextPainter(
            text: TextSpan(text: trCopy(context, label), style: styleFor(true)),
            textDirection: direction,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          final width = painter.width.ceilToDouble();
          painter.dispose();
          return width;
        }(),
    ];

    Widget tab(
      int index, {
      required double width,
      required TextScaler scaler,
      double? share,
    }) {
      final on = index == selected;
      final onSelected = this.onSelected;
      final body = ConstrainedBox(
        constraints: BoxConstraints(minHeight: target, minWidth: target),
        child: Stack(
          alignment: AlignmentDirectional.centerStart,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: DjlSpace.xs),
              child: SizedBox(
                width: width,
                child: Text(
                  trCopy(context, labels[index]),
                  textScaler: scaler,
                  // Side by side a label keeps its one line; sharing the
                  // row, it fits its share and may wrap there rather than be
                  // cut (it only would below the body size at 100%).
                  softWrap: share != null,
                  style: styleFor(on),
                ),
              ),
            ),
            PositionedDirectional(
              start: 0,
              bottom: 0,
              width: width,
              child: AnimatedOpacity(
                opacity: on ? 1 : 0,
                duration: duration,
                curve: DjlMotion.ease,
                child: Container(
                  key: ValueKey('vertical-tab-underline-$index'),
                  height: VerticalTabs.underline,
                  decoration: const BoxDecoration(
                    color: DjlColor.ink,
                    borderRadius: BorderRadius.all(
                      Radius.circular(DjlRadius.pill),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
      return Pressable(
        onTap: onSelected == null
            ? null
            : () {
                if (index != selected) onSelected(index);
              },
        semanticLabel: trCopy(context, labels[index]),
        selected: on,
        selectionClick: true,
        alignment: AlignmentDirectional.centerStart,
        borderRadius: BorderRadius.circular(DjlRadius.control),
        child: share == null ? body : SizedBox(width: share, child: body),
      );
    }

    return Stack(
      children: [
        const PositionedDirectional(
          start: 0,
          end: 0,
          bottom: 0,
          child: Hairline(),
        ),
        LayoutBuilder(
          builder: (context, constraints) {
            final count = labels.length;
            final room = constraints.maxWidth;
            // The first Android frame can precede window metrics. Wait for
            // room for the gaps and at least one logical pixel per label.
            if (room < VerticalTabs.leastGap * (count - 1) + count) {
              return const SizedBox.shrink();
            }
            final widths = widthsAt(reader);
            var tabs = 0.0;
            for (final width in widths) {
              tabs += math.max(width, target);
            }
            Widget row(List<Widget> children, double gap) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < count; i++) ...[
                  if (i > 0) SizedBox(width: gap),
                  children[i],
                ],
              ],
            );
            final gaps = math.max(1, count - 1);
            final widest = (room - tabs) / gaps;
            if (count < 2 || widest >= VerticalTabs.leastGap) {
              // Side by side at the reader's size: 28 apart, else 16, else
              // as far apart as the row allows, down to 8.
              final gap = widest >= VerticalTabs.gap
                  ? VerticalTabs.gap
                  : widest >= VerticalTabs.tightGap
                  ? VerticalTabs.tightGap
                  : widest.floorToDouble();
              return Align(
                alignment: AlignmentDirectional.centerStart,
                child: row([
                  for (var i = 0; i < count; i++)
                    tab(i, width: widths[i], scaler: reader),
                ], gap),
              );
            }
            // The tabs share the row evenly, 8 apart; every label at the
            // one size at which the widest fits its share.
            final share = ((room - VerticalTabs.leastGap * (count - 1)) / count)
                .floorToDouble();
            var scaler = reader;
            for (final label in labels) {
              final fitted = WordFit.scalerFor(
                label,
                styleFor(true),
                share,
                scaler: reader,
                textDirection: direction,
              );
              if (fitted.scale(16) < scaler.scale(16)) scaler = fitted;
            }
            final fitted = widthsAt(scaler);
            return Align(
              alignment: AlignmentDirectional.centerStart,
              child: row([
                for (var i = 0; i < count; i++)
                  tab(
                    i,
                    width: math.min(fitted[i], share),
                    scaler: scaler,
                    share: share,
                  ),
              ], VerticalTabs.leastGap),
            );
          },
        ),
      ],
    );
  }
}
