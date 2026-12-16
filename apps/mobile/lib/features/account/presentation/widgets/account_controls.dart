/// Small account controls: the native destructive confirmation, the dashed
/// slot outline, the system error card, the sign-in mode switch and the
/// password length meter.
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../ui/documents.dart';
import '../../../../ui/layout.dart';
import '../../../../ui/pressable.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/tokens.dart';
import '../../../../ui/type.dart';

/// Asks before a destructive step (mobile.md 3.4: Sign out and Remove saved
/// details only): an iOS action sheet with the destructive [action] and
/// Cancel, or an Android Material dialog titled [title] with Cancel and
/// [action]. Resolves true only when the traveler chose [action].
Future<bool> confirmDestructive(
  BuildContext context, {
  required String title,
  required String action,
}) async {
  final t = DjlType.of(context);
  final cancel = MaterialLocalizations.of(context).cancelButtonLabel;
  if (djlCupertino(context)) {
    final chosen = await showCupertinoModalPopup<bool>(
      context: context,
      useRootNavigator: false,
      builder: (sheet) => CupertinoActionSheet(
        title: Text(
          trCopy(context, title),
          style: t.geist(13, 600, color: t.secondary),
        ),
        actions: [
          CupertinoActionSheetAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(sheet, true),
            child: Text(
              trCopy(context, action),
              style: t.geist(19, 560, color: DjlColor.error),
            ),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheet, false),
          child: Text(trCopy(context, cancel), style: t.geist(19, 650)),
        ),
      ),
    );
    return chosen ?? false;
  }
  final chosen = await showDialog<bool>(
    context: context,
    useRootNavigator: false,
    builder: (dialog) => AlertDialog(
      title: Text(trCopy(context, title)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: Text(trCopy(context, cancel)),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialog, true),
          style: TextButton.styleFrom(foregroundColor: DjlColor.error),
          child: Text(trCopy(context, action)),
        ),
      ],
    ),
  );
  return chosen ?? false;
}

/// A dashed outline for an empty slot ("Add traveler details", the test
/// travelers): Control Border dashes on the slot's radius.
class DashedOutline extends StatelessWidget {
  const DashedOutline({
    required this.child,
    this.radius = DjlRadius.inner,
    super.key,
  });

  final Widget child;
  final double radius;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: DashedOutlinePainter(
      color: DjlColor.control,
      radius: radius,
    ),
    child: child,
  );
}

/// Paints a dashed rounded rectangle just inside its box.
class DashedOutlinePainter extends CustomPainter {
  const DashedOutlinePainter({required this.color, required this.radius});

  final Color color;
  final double radius;

  static const dash = 6.0;
  static const gap = 4.0;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    final outline = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.6),
          Radius.circular(radius),
        ),
      );
    for (final metric in outline.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        canvas.drawPath(metric.extractPath(distance, distance + dash), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedOutlinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.radius != radius;
}

/// A system state that blocks one job and offers no retry (mobile.md 6.1):
/// a white card, at most 520 wide and centred, with a 48 pt Error Surface
/// disc and the exact sentence, which is a polite live region.
class SystemErrorCard extends StatelessWidget {
  const SystemErrorCard(this.message, {super.key});

  final String message;

  static const maxWidth = 520.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: maxWidth),
        child: DjlDocument(
          radius: DjlRadius.card,
          padding: const EdgeInsets.all(DjlSpace.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: DjlColor.errorSurface,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const TravelIcon(
                  TravelIcons.error,
                  size: 22,
                  color: DjlColor.error,
                  strokeWidth: 1.8,
                ),
              ),
              const SizedBox(height: DjlSpace.md),
              Semantics(
                container: true,
                liveRegion: true,
                child: Text(
                  trCopy(context, message),
                  style: t.geist(17, 600, height: 1.4),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Two segments of a white pill that slides in a Desk tray (mobile.md 6.2):
/// "Sign in" and "Create account". Each segment is a button announced with
/// its selected state; the pill slides in 220 ms (instant under reduced
/// motion). Once a label would wrap in its half at large text (from 130%),
/// the two stack
/// as full-width 14 radius rows, the selected one white, so no pill turns
/// into a disc and no word breaks (PM decision 109).
class SegmentSwitch extends StatelessWidget {
  const SegmentSwitch({
    required this.labels,
    required this.selected,
    required this.onSelected,
    super.key,
  }) : assert(labels.length == 2, 'Two segments.');

  final List<String> labels;
  final int selected;

  /// Null while the form is busy: the segments are disabled.
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final duration = DjlMotion.of(context, DjlMotion.state);
    final contrast = djlHighContrast(context);
    Widget segment(int index) {
      final on = index == selected;
      final weight = t.weightFor(on ? 680 : 560);
      return Pressable(
        onTap: onSelected == null
            ? null
            : () {
                if (!on) onSelected!(index);
              },
        semanticLabel: trCopy(context, labels[index]),
        selected: on,
        selectionClick: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          child: AnimatedDefaultTextStyle(
            duration: duration,
            curve: DjlMotion.ease,
            style: t
                .geist(15.5, 560, height: 1.2)
                .copyWith(
                  color: on ? DjlColor.ink : t.secondary,
                  fontVariations: [FontVariation('wght', weight)],
                  fontWeight: DjlType.nearestWeight(weight),
                ),
            child: Text(
              trCopy(context, labels[index]),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final pillShadow = [
      ...DjlShadow.ring(.06),
      BoxShadow(
        color: DjlColor.ink.withValues(alpha: .08),
        offset: const Offset(0, 2),
        blurRadius: 6,
        spreadRadius: -2,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final half = (constraints.maxWidth - DjlSpace.xxs * 2) / 2;
        if (constraints.hasBoundedWidth &&
            djlStacks(context) &&
            segmentLabelsWrap(
              context,
              labels,
              t.geist(15.5, 680, height: 1.2),
              half,
              padding: 10,
            )) {
          return StackedSegments<int>(
            segments: [
              for (var i = 0; i < labels.length; i++) Segment(i, labels[i]),
            ],
            value: selected,
            onChanged: onSelected,
            selectedColor: DjlColor.paper,
            selectedShadow: pillShadow,
          );
        }
        return _sideBySide(contrast, duration, segment);
      },
    );
  }

  Widget _sideBySide(
    bool contrast,
    Duration duration,
    Widget Function(int index) segment,
  ) {
    return Container(
      padding: const EdgeInsets.all(DjlSpace.xxs),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.pill),
        border: contrast ? Border.all(color: DjlColor.control) : null,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              duration: duration,
              curve: DjlMotion.ease,
              alignment: selected == 0
                  ? AlignmentDirectional.centerStart
                  : AlignmentDirectional.centerEnd,
              child: FractionallySizedBox(
                widthFactor: .5,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: DjlColor.paper,
                    borderRadius: BorderRadius.circular(DjlRadius.pill),
                    border: contrast
                        ? Border.all(color: DjlColor.control)
                        : null,
                    boxShadow: [
                      ...DjlShadow.ring(.06),
                      BoxShadow(
                        color: DjlColor.ink.withValues(alpha: .08),
                        offset: const Offset(0, 2),
                        blurRadius: 6,
                        spreadRadius: -2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              Expanded(child: segment(0)),
              Expanded(child: segment(1)),
            ],
          ),
        ],
      ),
    );
  }
}

/// The create-account password meter (mobile.md 6.2): [segments] hairline
/// segments, one filled for each character typed, up to the minimum. It is
/// visual only (the sentence "Use at least 15 characters: N more to go." is
/// what assistive technology hears), and static under reduced motion.
class PasswordLengthMeter extends StatelessWidget {
  const PasswordLengthMeter({
    required this.length,
    required this.segments,
    super.key,
  });

  final int length;
  final int segments;

  @override
  Widget build(BuildContext context) {
    final duration = DjlMotion.of(context, DjlMotion.fast);
    final rest = djlHairline(context);
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < segments; i++) ...[
            if (i > 0) const SizedBox(width: 3),
            Expanded(
              child: AnimatedContainer(
                key: ValueKey('meter-$i'),
                duration: duration,
                curve: DjlMotion.ease,
                height: 3,
                decoration: BoxDecoration(
                  color: i < length ? DjlColor.ink : rest,
                  borderRadius: BorderRadius.circular(DjlRadius.pill),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
