/// The cancellation timeline on detail and receipts.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/travel_icons.dart';
import 'documents.dart' show KeptBinding, KeptText, plainText;
import 'glyph.dart';
import 'money.dart';
import 'tokens.dart';
import 'type.dart';

/// One step of a [CancellationTimeline]: when ("When you book", "Cancelling
/// now", "Check-in · Fri, Jan 8 15:00") and what it costs, in the server's
/// exact words.
@immutable
class TimelineStep {
  const TimelineStep({
    required this.when,
    required this.what,
    this.tier,
    this.current = false,
    this.ended = false,
  });

  final String when;
  final String what;

  /// The tier this step's line is toned in; neutral when null.
  final TierTone? tier;

  /// The tier in force now: the Lemon dot with an Ink ring.
  final bool current;

  /// A step whose time has passed.
  final bool ended;
}

/// Dated, place-labelled steps joined by a hairline rail. Only the steps the
/// offer carries are shown. The tier in force carries the Lemon dot with an
/// Ink ring and its line in the tier tone. The dots grow with the reader's
/// text size, capped at 1.5x like the glyphs (PM decision 97), and each sits
/// level with the first line of its step. A closing place such as "(Toronto
/// time)" is kept whole on a line, and read as the exact sentence (PM
/// decision 95). The whole timeline is one polite
/// live region, so a deadline passing while the page is open is announced in
/// place, with no movement. Inside a section that is itself the live region
/// (the detail's "Cancellation", with its terms sentence) pass [live] false,
/// so the change is announced once.
class CancellationTimeline extends StatelessWidget {
  const CancellationTimeline({
    required this.steps,
    this.live = true,
    super.key,
  });

  final List<TimelineStep> steps;

  /// Whether the timeline is its own polite live region.
  final bool live;

  /// The dots' sizes at 100% text: the tier in force, and every other step.
  static const currentDot = 18.0;
  static const stepDot = 14.0;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    Color tone(TimelineStep step) => switch (step.tier) {
      TierTone.free => DjlColor.success,
      TierTone.fee || TierTone.late || TierTone.ended => DjlColor.warning,
      TierTone.none || null => step.current ? DjlColor.ink : t.secondary,
    };
    TextStyle whenStyle(TimelineStep step) => t.geist(
      14,
      640,
      height: 1.3,
      color: step.ended ? t.secondary : DjlColor.ink,
    );
    // The rail is as wide as the largest dot, which grows with the text.
    final largest = TravelIcons.glyphSize(context, currentDot);
    final rail = math.max(22.0, largest + 4);
    return Semantics(
      container: true,
      liveRegion: live,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < steps.length; i++)
            Builder(
              builder: (context) {
                final step = steps[i];
                final dot = TravelIcons.glyphSize(
                  context,
                  step.current ? currentDot : stepDot,
                );
                // The dot centres on the first line of "when"; a dot taller
                // than that line moves the words down instead.
                final line = LineGlyph.lineHeight(context, whenStyle(step));
                final what = step.what;
                return MergeSemantics(
                  child: IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: rail,
                          child: Column(
                            children: [
                              SizedBox(height: math.max(0, (line - dot) / 2)),
                              _Dot(
                                current: step.current,
                                ended: step.ended,
                                size: dot,
                              ),
                              if (i < steps.length - 1)
                                Expanded(
                                  child: Container(
                                    width: 1.5,
                                    margin: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    color: djlHairline(context),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              top: math.max(0, (dot - line) / 2),
                              bottom: i < steps.length - 1 ? 18 : 0,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  trCopy(context, step.when),
                                  style: whenStyle(step),
                                ),
                                const SizedBox(height: 3),
                                KeptText(
                                  trCopy(context, what),
                                  semanticsLabel: trCopy(
                                    context,
                                    plainText(what),
                                  ),
                                  style: t.geist(
                                    15,
                                    step.current ? 600 : 450,
                                    height: 1.4,
                                    color: tone(step),
                                  ),
                                  binding: KeptBinding.sentence,
                                  plainWhenSafe: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.current, required this.ended, required this.size});

  final bool current;
  final bool ended;

  /// The dot's diameter at the reader's text size.
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: current ? DjlColor.lemon : DjlColor.paper,
      border: Border.all(
        color: current
            ? DjlColor.ink
            : ended
            ? djlHairline(context)
            : DjlColor.control,
        width: current ? 2 : 1.5,
      ),
    ),
  );
}
