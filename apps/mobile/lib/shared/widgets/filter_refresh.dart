import 'package:djl_travel/core/i18n.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../core/retry_gate.dart';
import '../../core/travel_api.dart';
import '../../core/travel_icons.dart';
import '../../ui/money.dart' show DjlTone;
import '../../ui/notices.dart';
import '../../ui/tokens.dart';
import '../../ui/type.dart';
import 'retry_wait.dart';

/// What a results page reads while a filter chip searches again (PM decision
/// 30), for screen readers and tests alike.
const updatingResultsLabel = 'Updating results';

/// Tells VoiceOver what a filter re-search just did (PM decision 46):
/// "Updating results" when it starts, then the new count or the failure.
///
/// iOS does not read Flutter live regions, so the count heading, the
/// "Updating results" label and the failure Notice, which Android's TalkBack
/// reads as live regions, are announced there instead. Android is never
/// sent the announcement, so TalkBack does not hear the same state twice.
///
/// [message] is read after the frame that shows the new state, so what is
/// heard matches the screen; it returns null when that state has already
/// been replaced (a newer search, a cleared failure), and nothing is said.
/// Nothing is said either for a page the traveler has left (another product
/// or tab, or a screen opened above it): it is out of the semantics tree,
/// so TalkBack reads none of its live regions there.
void announceFilterState(BuildContext context, String? Function() message) {
  if (defaultTargetPlatform != TargetPlatform.iOS) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted || !MediaQuery.supportsAnnounceOf(context)) return;
    if (!Visibility.of(context) || ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    final text = message();
    if (text == null) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        text,
        Directionality.of(context),
      ),
    );
  });
}

/// What VoiceOver hears when a filter re-search fails: the failure, and the
/// Retry-After countdown when [wait] holds Retry (the countdown's own live
/// region is not read on iOS either).
String filterFailureAnnouncement(String message, RetryGate wait) {
  final countdown = wait.waitMessage;
  return countdown == null ? message : '$message $countdown';
}

/// Whether a failed filter re-search was refused by the server (a 4xx field
/// or request error, PM decision 30c): the same request would be refused
/// again, so the chip goes back and no Retry is offered. A timeout, a lost
/// connection, a 5xx, a 408 or a 429 can pass on a later try and offers
/// Retry instead (decision 30b).
bool refusesFilterSearch(Object problem) {
  if (problem is! TravelFailure) return false;
  final status = problem.status;
  if (problem.uncertain || status == null) return false;
  return status >= 400 && status < 500 && status != 408 && status != 429;
}

/// The results kept on screen while a filter re-search runs (PM decision 30):
/// the same list, dimmed to 60% (80% under Increase Contrast) and not
/// tappable, under a 2 pt Ink progress line, with a polite "Updating
/// results" label, so neither focus nor the scroll position jumps. It
/// settles with a 150 ms crossfade (none under reduced motion). The widget
/// tree is the same whether [updating] or not, so nothing below is rebuilt
/// from scratch when the answer arrives.
///
/// A page that places the line in the reserved slot under its chips
/// ([UpdatingLine]) and the visible caption beside its count
/// ([UpdatingCaption], mobile.md 6.6) passes `indicator: false`: the list
/// then only dims, and the caption is the one node that says "Updating
/// results".
class UpdatingResults extends StatelessWidget {
  const UpdatingResults({
    required this.updating,
    required this.child,
    this.indicator = true,
    super.key,
  });

  final bool updating;
  final Widget child;

  /// Draws the progress line over the list's top and carries the "Updating
  /// results" label itself.
  final bool indicator;

  @override
  Widget build(BuildContext context) {
    final reduce = DjlMotion.reduced(context);
    final list = AnimatedOpacity(
      opacity: updating ? (djlHighContrast(context) ? .8 : .6) : 1,
      duration: reduce ? Duration.zero : DjlMotion.fast,
      child: IgnorePointer(ignoring: updating, child: child),
    );
    if (!indicator) return list;
    return Semantics(
      container: true,
      liveRegion: updating,
      label: trCopy(context, updating ? updatingResultsLabel : null),
      // The progress bar lies over the top of the list instead of above it,
      // so the list does not move down when the re-search starts.
      child: Stack(
        children: [
          list,
          if (updating)
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              // The label above already says the results are updating.
              child: ExcludeSemantics(child: UpdatingLine(updating: true)),
            ),
        ],
      ),
    );
  }
}

/// The reserved 2 pt slot under a results page's chips (mobile.md 4.6):
/// empty at rest, a 2 pt Ink progress line on a Hairline track while a
/// filter re-search runs, so nothing moves when it starts or ends. It says
/// nothing to screen readers; [UpdatingCaption] does.
class UpdatingLine extends StatelessWidget {
  const UpdatingLine({required this.updating, super.key});

  final bool updating;

  /// The slot's height.
  static const height = 2.0;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: updating
          ? LinearProgressIndicator(
              minHeight: height,
              color: DjlColor.ink,
              backgroundColor: djlHairline(context),
              // Still under reduced motion: a third of the track.
              value: DjlMotion.reduced(context) ? 1 / 3 : null,
            )
          : null,
    ),
  );
}

/// The visible "Updating results" beside a results count while a filter
/// re-search runs: Secondary caption text, one polite live region that is
/// the page's only "Updating results" node. It keeps its room at rest
/// (invisible, out of the semantics tree), so the count line never reflows
/// when it appears.
///
/// The live region exists only while [updating]: at rest the caption is a
/// different, transparent and unannounced widget of the same size, so no
/// semantics node is left behind on the hidden caption once a re-search
/// ends (a page needs no key to rebuild it).
class UpdatingCaption extends StatelessWidget {
  const UpdatingCaption({required this.updating, super.key});

  final bool updating;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final text = Text(
      trCopy(context, updatingResultsLabel),
      style: t.geist(15, 450, height: 1.3, color: t.secondary),
    );
    if (updating) {
      return Semantics(container: true, liveRegion: true, child: text);
    }
    // The room, kept at rest: drawn transparent, out of the semantics tree.
    return ExcludeSemantics(child: Opacity(opacity: 0, child: text));
  }
}

/// A failed filter re-search, shown under the filter row while the previous
/// results stay listed (PM decisions 30b/c and 46). [onRetry] is null when
/// the server refused the filter, so retrying would not help.
///
/// Pages place it after the filter row, never above it: the chip the
/// traveler just tapped keeps its place on screen before the tap, while the
/// re-search runs, after it fails and after Retry (decision 46).
///
/// Every page honours Retry-After (decision 47): while [wait] runs, Retry
/// stays listed but visibly disabled, and the countdown is shown in the
/// notice under the sentence.
///
/// A lost connection is a Warning notice with the wifi-off glyph (mobile.md
/// 6.15); any other failure an Error one. [offline] says which; by default
/// it is read from the message (the exact offline sentence).
class FilterSearchFailure extends StatelessWidget {
  const FilterSearchFailure({
    required this.message,
    required this.wait,
    this.onRetry,
    this.offline,
    super.key,
  });

  final String message;
  final VoidCallback? onRetry;
  final RetryGate wait;

  /// Whether the re-search failed for a lost connection; null reads it from
  /// [message].
  final bool? offline;

  /// The sentence a lost connection shows (travel_failure.dart, exact).
  static final offlineMessage = TravelFailure.messageForCode('offline');

  @override
  Widget build(BuildContext context) {
    final lost = offline ?? message == offlineMessage;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ListenableBuilder(
        listenable: wait,
        builder: (context, _) => InlineNotice(
          message,
          tone: lost ? DjlTone.warning : DjlTone.error,
          icon: lost ? TravelIcons.offline : null,
          onRetry: wait.waiting ? null : onRetry,
          retryHeld: onRetry != null,
          footer: RetryWait(wait),
        ),
      ),
    );
  }
}
