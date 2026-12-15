/// Notices and states: the inline notice with Retry inside, the notice
/// docked at a page's bottom, the Retry-After wait line, skeletons, the transient success toast, the system states and
/// the account blocks.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/retry_gate.dart';
import '../core/travel_icons.dart';
import 'actions.dart';
import 'documents.dart';
import 'glyph.dart';
import 'layout.dart';
import 'money.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'type.dart';
import 'travel_welcome.dart';

/// The fixed spoken name of a Retry-After wait (the countdown is the node's
/// value, so the pause is announced once).
const retryPausedLabel = 'Retry paused';

/// A Retry-After countdown line ("Try again in 12 seconds."): tabular, with
/// a clock glyph, one node with the fixed label "Retry paused" and the
/// ticking text as its value. With [announce] it is a polite live region,
/// announced once when the wait starts.
///
/// Its figure and its unit ("12 seconds", "1 second", "2 minutes") stay on
/// one line at every text size, wherever it sits (PM decisions 93 and 128
/// (1)): drawn as written wherever that keeps them together, bound only
/// where a line would split them ([KeptText]), and read as the exact words
/// (decision 112).
///
/// It keeps one size for the whole countdown at every text size (PM
/// decision 132 (6)): from the first count it shows, the line keeps the
/// room of that starting count ([waitLineRoom]), so "Try again in / 19
/// seconds." on two lines at 200% stays two lines tall when "4 seconds"
/// would fit on one, and the notice, stub or sheet it sits in never jumps
/// on a tick. Inside [KeptWaitLines] it also keeps the room of the widest
/// countdown.
///
/// When the countdown has ended, [WaitLine.ended] keeps the line's room for
/// as long as the notice it sits in stays (PM decision 134 (1), FAB-2 and
/// FAM-4): empty, never announced or read, and no new sentence, so the
/// notice and the list under it never move as Retry comes back.
class WaitLine extends StatefulWidget {
  const WaitLine(
    this.message, {
    this.announce = true,
    this.color,
    this.keep = const [],
    super.key,
  }) : ended = false;

  /// The room of a countdown that has ended: [message] is the count the
  /// wait started at (and [keep] any longer one it showed), measured as
  /// the line measured them, drawn, read and announced as nothing.
  const WaitLine.ended(
    this.message, {
    this.color,
    this.keep = const [],
    super.key,
  }) : announce = false,
       ended = true;

  final String message;
  final bool announce;

  /// Earlier counts of the same wait whose room the line also keeps (a
  /// longer count shown before the line was built again in place).
  final List<String> keep;

  /// Whether the countdown has ended: the line keeps its room, empty.
  final bool ended;

  /// The text colour; Secondary by default, the tone inside a notice. A
  /// line in a price stub's footnote takes the stub's [WaitLineTone] for
  /// where it sits instead (the quiet tone on Ink under a stacked stub's
  /// action, Secondary on the page under a side-by-side stub).
  final Color? color;

  @override
  State<WaitLine> createState() => _WaitLineState();
}

/// The countdowns whose room a wait line showing [message] keeps for the
/// rest of its wait (PM decision 132 (6)). A countdown only counts down, and
/// with tabular figures every count of the same number of digits is as wide,
/// so one count per width it will pass through stands for all of them:
/// [message] itself, a one-digit count when it starts at two digits ("9
/// seconds"), the singular "1 second", and for a wait counted in minutes the
/// same again in minutes and then in seconds from "59 seconds". A narrower
/// count can still take more lines (at 200% "Try again in / 20 seconds."
/// is two lines, while "9 seconds" bound whole may need three), so the line
/// keeps the room of the tallest of them.
List<String> waitLineRoom(String message) {
  final match = _countdownFigure.firstMatch(message);
  if (match == null) return [message];
  String at(int count, String unit) => message.replaceRange(
    match.start,
    match.end,
    '$count ${count == 1 ? unit : '${unit}s'}',
  );
  List<String> counts(int from, String unit) => [
    at(from, unit),
    if (from >= 10) at(9, unit),
    if (from > 1) at(1, unit),
  ];
  final count = int.parse(match.group(1)!);
  if (!match.group(2)!.startsWith('minute')) return counts(count, 'second');
  return [...counts(count, 'minute'), ...counts(59, 'second')];
}

/// The seconds a countdown [message] stands for, or null when it shows no
/// count.
int? _waitSeconds(String message) {
  final match = _countdownFigure.firstMatch(message);
  if (match == null) return null;
  final count = int.parse(match.group(1)!);
  return match.group(2)!.startsWith('minute') ? count * 60 : count;
}

final _countdownFigure = RegExp(r'(\d+) (seconds?|minutes?)');

class _WaitLineState extends State<WaitLine> {
  /// The room kept since the line first showed: the starting count's and
  /// every count it will pass through ([waitLineRoom]); a longer wait that
  /// starts in place adds its own.
  final _room = <String>[];
  int _longest = 0;

  void _keep(String message) {
    final seconds = _waitSeconds(message);
    if (seconds != null) {
      if (seconds <= _longest) return;
      _longest = seconds;
    }
    for (final kept in waitLineRoom(message)) {
      if (!_room.contains(kept)) _room.add(kept);
    }
  }

  void _keepAll() {
    // The longest count first, so its room stands for every shorter one.
    final counts = [...widget.keep, widget.message]
      ..sort((a, b) => (_waitSeconds(b) ?? 0).compareTo(_waitSeconds(a) ?? 0));
    counts.forEach(_keep);
  }

  @override
  void initState() {
    super.initState();
    _keepAll();
  }

  @override
  void didUpdateWidget(WaitLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    _keepAll();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final message = widget.message;
    final color = WaitLineTone.maybeOf(context) ?? widget.color ?? t.secondary;
    final style = t.geist(14, 560, height: 1.35, color: color);
    final room = [
      // The room of the widest countdown, so a tick never resizes the
      // docked notice (PM decision 127 (1)).
      if (KeptWaitLines.on(context)) ...KeptWaitLines.widest,
      // The room of the starting count (decision 132 (6)).
      ..._room,
    ].where((kept) => kept != message).toSet();
    // Its figure and unit together at every size (PM decision 128 (1)),
    // beside Search and in every notice too.
    final shown = KeptText(
      trCopy(context, message),
      style: style,
      plainWhenSafe: true,
    );
    final glyph = LineGlyph(
      TravelIcons.time,
      size: 16,
      line: style,
      color: color,
      strokeWidth: 1.7,
    );
    if (widget.ended) {
      // The ended countdown's room (PM decision 134 (1)): the glyph's and
      // every kept count's, measured and never drawn, read or found, so the
      // line is empty and silent and nothing around it moves.
      return ExcludeSemantics(
        child: IgnorePointer(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _KeptRoom(children: [const SizedBox.shrink(), glyph]),
              const SizedBox(width: 6),
              Flexible(
                child: _KeptRoom(
                  children: [
                    const SizedBox.shrink(),
                    shown,
                    for (final kept in room)
                      KeptText(
                        trCopy(context, kept),
                        style: style,
                        plainWhenSafe: true,
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      container: true,
      liveRegion: widget.announce,
      label: trCopy(context, retryPausedLabel),
      value: trCopy(context, message),
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            glyph,
            const SizedBox(width: 6),
            Flexible(
              child: room.isEmpty
                  ? shown
                  : _KeptRoom(
                      children: [
                        shown,
                        for (final kept in room)
                          KeptText(
                            trCopy(context, kept),
                            style: style,
                            plainWhenSafe: true,
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The shown countdown (the first child) laid out over the room of the
/// counts it keeps (the rest): as large as the largest of them, it paints
/// and hit-tests only the shown line. The kept counts are measured, never
/// drawn, read or found: they are not on stage for finders, and the wait
/// line excludes its semantics.
class _KeptRoom extends MultiChildRenderObjectWidget {
  const _KeptRoom({required super.children});

  @override
  MultiChildRenderObjectElement createElement() => _KeptRoomElement(this);

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderKeptRoom();
}

class _KeptRoomElement extends MultiChildRenderObjectElement {
  _KeptRoomElement(super.widget);

  @override
  void debugVisitOnstageChildren(ElementVisitor visitor) {
    var shown = true;
    visitChildren((child) {
      if (shown) visitor(child);
      shown = false;
    });
  }
}

class _RenderKeptRoom extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, StackParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, StackParentData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! StackParentData) {
      child.parentData = StackParentData();
    }
  }

  double _most(double Function(RenderBox child) measure) {
    var most = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      most = math.max(most, measure(child));
    }
    return most;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _most((child) => child.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _most((child) => child.getMaxIntrinsicWidth(height));

  @override
  double computeMinIntrinsicHeight(double width) =>
      _most((child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _most((child) => child.getMaxIntrinsicHeight(width));

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      firstChild?.getDistanceToActualBaseline(baseline);

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final loose = constraints.loosen();
    var width = 0.0;
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      final size = child.getDryLayout(loose);
      width = math.max(width, size.width);
      height = math.max(height, size.height);
    }
    return constraints.constrain(Size(width, height));
  }

  @override
  void performLayout() {
    final loose = constraints.loosen();
    var width = 0.0;
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      child.layout(loose, parentUsesSize: true);
      width = math.max(width, child.size.width);
      height = math.max(height, child.size.height);
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final shown = firstChild;
    if (shown != null) context.paintChild(shown, offset);
  }

  @override
  void visitChildrenForSemantics(RenderObjectVisitor visitor) {
    final shown = firstChild;
    if (shown != null) visitor(shown);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    final shown = firstChild;
    return shown != null && shown.hitTest(result, position: position);
  }
}

/// The colour every [WaitLine] inside [child] takes: the price stub sets its
/// quiet tone on Ink under a stacked stub's action, and Secondary on the
/// page under a side-by-side stub's capsule (PM decision 93), whatever
/// colour the line was given.
class WaitLineTone extends InheritedWidget {
  const WaitLineTone({required this.color, required super.child, super.key});

  final Color color;

  static Color? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<WaitLineTone>()?.color;

  @override
  bool updateShouldNotify(WaitLineTone oldWidget) => color != oldWidget.color;
}

/// Keeps the room of the widest countdown ([widest]) for every [WaitLine]
/// inside [child], so a tick never resizes the line; like every wait line,
/// each keeps its number and unit together ("12 seconds", PM decisions 93
/// and 128 (1)) and reads as the exact words (decision 112). The docked
/// notice sets it around its countdown (decision 127 (1)).
class KeptWaitLines extends InheritedWidget {
  const KeptWaitLines({required super.child, super.key});

  /// The widest countdowns a wait line shows (tabular figures: every
  /// two-digit count is as wide as these), whose room the line keeps.
  static final widest = [retryWaitText(58), retryWaitText(58 * 60)];

  /// Whether the wait lines at [context] keep the widest countdown's room.
  static bool on(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<KeptWaitLines>() != null;

  @override
  bool updateShouldNotify(KeptWaitLines oldWidget) => false;
}

/// The outline Retry inside a notice. It is a [TextButton] (screens and
/// tests find Retry by that type) drawn as an outline pill, 48 pt tall.
/// While a Retry-After wait runs ([onPressed] null) it is visibly disabled:
/// 40% opacity and no ring, never a lighter grey that still reads as live.
///
/// After a touch Retry the keyboard focus returns to the page (PM decision
/// 134 (1), FAB-3): a control the retry gave focus to (the filter chip whose
/// re-search it repeats) does not keep it, so a later key event (the
/// hardware Back) never lights a focus ring on it. A text field keeps its
/// focus, and a keyboard Retry leaves focus where the retry put it.
class NoticeRetry extends StatelessWidget {
  const NoticeRetry({this.onPressed, this.label = 'Retry', super.key});

  final VoidCallback? onPressed;
  final String label;

  /// Runs [onPressed]; after a touch, gives the focus back to the page once
  /// the focus changes the retry asked for have applied.
  static void _retry(VoidCallback onPressed) {
    final touch =
        FocusManager.instance.highlightMode == FocusHighlightMode.touch;
    onPressed();
    if (!touch) return;
    // Focus requests apply in a microtask; this one runs after them.
    scheduleMicrotask(() {
      final focus = FocusManager.instance.primaryFocus;
      if (focus == null || focus is FocusScopeNode) return;
      final context = focus.context;
      if (context != null &&
          context.findAncestorWidgetOfExactType<EditableText>() != null) {
        return;
      }
      focus.unfocus();
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final onPressed = this.onPressed;
    final enabled = onPressed != null;
    return AnimatedOpacity(
      opacity: enabled ? 1 : .4,
      duration: DjlMotion.of(context, DjlMotion.fast),
      child: TextButton(
        onPressed: onPressed == null ? null : () => _retry(onPressed),
        style: ButtonStyle(
          minimumSize: const WidgetStatePropertyAll(
            Size(DjlSpace.targetAndroid, DjlSpace.targetAndroid),
          ),
          padding: const WidgetStatePropertyAll(
            EdgeInsets.symmetric(horizontal: 20),
          ),
          shape: const WidgetStatePropertyAll(StadiumBorder()),
          backgroundColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.pressed)
                ? DjlColor.desk
                : DjlColor.paper,
          ),
          foregroundColor: const WidgetStatePropertyAll(DjlColor.ink),
          textStyle: WidgetStatePropertyAll(t.button),
          side: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.focused)) {
              return const BorderSide(color: DjlColor.focus, width: 2);
            }
            if (states.contains(WidgetState.disabled)) return BorderSide.none;
            return BorderSide(color: djlHairline(context));
          }),
        ),
        child: Text(trCopy(context, label)),
      ),
    );
  }
}

/// A notice in the region it is about: an error, warning (offline, pending)
/// or neutral tone, the exact sentence, and Retry inside it on the trailing
/// side. Retry moves under the sentence from 130% text, and whenever it
/// would leave the sentence less than 60% of the notice or less than its
/// longest word ([FitRow]).
///
/// - [onRetry] set: Retry offered.
/// - [onRetry] null with [retryHeld]: Retry shown, visibly disabled (a
///   Retry-After wait; pass the countdown as [footer]).
/// - neither: no Retry (a refusal that retrying would not change).
///
/// The sentence is a polite live region when [live]; quiet copy is not.
class InlineNotice extends StatelessWidget {
  const InlineNotice(
    this.message, {
    this.tone = DjlTone.error,
    this.onRetry,
    this.retryHeld = false,
    this.retryLabel = 'Retry',
    this.footer,
    this.icon,
    this.live = true,
    super.key,
  });

  final String message;
  final DjlTone tone;
  final VoidCallback? onRetry;
  final bool retryHeld;
  final String retryLabel;

  /// Under the sentence: the Retry-After wait line.
  final Widget? footer;

  /// Overrides the tone's glyph (offline uses the wifi-off glyph).
  final TravelIconData? icon;
  final bool live;

  /// The least share of the notice's text column the sentence keeps beside
  /// Retry; below it Retry moves under the sentence.
  static const minSentenceShare = .6;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (bg, fg, glyph) = switch (tone) {
      DjlTone.error => (
        DjlColor.errorSurface,
        DjlColor.error,
        TravelIcons.error,
      ),
      DjlTone.warning => (
        DjlColor.warningSurface,
        DjlColor.warning,
        TravelIcons.warning,
      ),
      DjlTone.success => (
        DjlColor.successSurface,
        DjlColor.success,
        TravelIcons.included,
      ),
      // Neutral notices sit on the desk of task screens: Paper with a ring.
      DjlTone.neutral ||
      DjlTone.ink => (DjlColor.paper, DjlColor.ink, TravelIcons.info),
    };
    final neutral = tone == DjlTone.neutral || tone == DjlTone.ink;
    final showRetry = onRetry != null || retryHeld;
    final stacked = djlStacks(context);
    final style = t.geist(15, 600, height: 1.4, color: fg);
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          liveRegion: live,
          child: Text(trCopy(context, message), style: style),
        ),
        if (footer != null) ...[const SizedBox(height: 4), footer!],
      ],
    );
    final retry = NoticeRetry(onPressed: onRetry, label: retryLabel);
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 12, 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(DjlRadius.control),
        border: djlHighContrast(context) ? Border.all(color: fg) : null,
        boxShadow: neutral ? DjlShadow.ring() : null,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LineGlyph(
            icon ?? glyph,
            size: 18,
            line: style,
            color: fg,
            strokeWidth: 1.8,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: showRetry
                ? FitRow(
                    stacked: stacked,
                    stretchStacked: false,
                    centered: false,
                    gap: 10,
                    runGap: 10,
                    minLeadFraction: InlineNotice.minSentenceShare,
                    lead: text,
                    trailing: retry,
                  )
                : text,
          ),
        ],
      ),
    );
  }
}

/// A notice docked at the bottom of a page, over its scrolling content (PM
/// decision 127 (1)): a notice about the page as a whole, such as the
/// receipt's failed status refresh, that must never move what the reader is
/// reading (decision 120). [child] is the notice (an [InlineNotice], or a
/// widget that builds one); null takes it away.
///
/// The page lays it in a [Stack] over its scroll view, inset by its
/// document margins and [gap] above the home indicator or the navigation
/// bar, and keeps the room [onRoom] reports under its content (the
/// notice's height and [gap] while it shows, zero once it has gone), so the
/// last content can scroll clear of it.
///
/// It enters as a notice does: it rises [DjlMotion.rise] and fades in over
/// [DjlMotion.errorIn] on the state curve. It leaves with a softer fade
/// over [DjlMotion.exit] on the exit curve, drifting back down, taking no
/// touches and saying nothing to assistive technology meanwhile. Both are
/// cuts under reduced motion or Remove animations. Interruptible: a notice
/// that comes back while it leaves rises again from where it is.
///
/// It floats with the float shadow. At large text it takes at most [share]
/// of the screen's height, its content scrolling inside beyond that, so the
/// page always keeps a usable area; a countdown inside keeps the room of the
/// widest countdown ([KeptWaitLines]), its number and unit together as
/// every countdown's are.
///
/// Read once: TalkBack reads the notice's own polite live region; on iOS,
/// where VoiceOver does not read Flutter live regions (decision 46),
/// [announcement] is announced when the notice appears or its sentence
/// changes, never on a countdown's tick.
class DockedNotice extends StatefulWidget {
  const DockedNotice({this.child, this.announcement, this.onRoom, super.key});

  final Widget? child;

  /// The notice's sentence, announced on iOS.
  final String? announcement;

  /// Receives the room the page keeps under its content, after layout.
  final ValueChanged<double>? onRoom;

  /// The space between the notice and the bottom safe inset, and between
  /// the page's last content room and the notice.
  static const gap = DjlSpace.sm;

  /// The most of the screen's height the notice takes.
  static const share = .4;

  @override
  State<DockedNotice> createState() => _DockedNoticeState();
}

class _DockedNoticeState extends State<DockedNotice>
    with SingleTickerProviderStateMixin {
  late final _presence = AnimationController(
    vsync: this,
    duration: DjlMotion.errorIn,
    reverseDuration: DjlMotion.exit,
  );
  late final _curve = CurvedAnimation(
    parent: _presence,
    curve: DjlMotion.ease,
    reverseCurve: DjlMotion.exitEase,
  );

  /// The notice on screen: [DockedNotice.child], kept while it leaves.
  Widget? _shown;

  /// The sentence last announced while the notice shows.
  String? _announced;

  /// The room last reported to the page.
  double _room = 0;

  bool _started = false;

  @override
  void initState() {
    super.initState();
    _shown = widget.child;
    _presence.addListener(() {
      // Gone once its exit has run.
      if (_presence.value == 0 && widget.child == null && _shown != null) {
        setState(() => _shown = null);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.child != null) _enter();
  }

  @override
  void didUpdateWidget(DockedNotice oldWidget) {
    super.didUpdateWidget(oldWidget);
    final child = widget.child;
    if (child != null) {
      _shown = child;
      if (oldWidget.child == null) {
        _enter();
      } else {
        _announce();
      }
    } else if (oldWidget.child != null) {
      _announced = null;
      if (DjlMotion.reduced(context)) {
        _shown = null;
        _presence.value = 0;
      } else {
        _presence.reverse();
      }
    }
  }

  @override
  void dispose() {
    _curve.dispose();
    _presence.dispose();
    super.dispose();
  }

  void _enter() {
    if (DjlMotion.reduced(context)) {
      _presence.value = 1;
    } else {
      _presence.forward();
    }
    _announce();
  }

  /// VoiceOver hears the sentence once as an announcement; TalkBack reads
  /// the notice's live region, where an announcement would say it twice.
  void _announce() {
    final message = widget.announcement;
    if (message == null || message == _announced) return;
    _announced = message;
    if (Theme.of(context).platform != TargetPlatform.iOS) return;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        message,
        Directionality.of(context),
      ),
    );
  }

  /// Tells the page its room, after layout, once per change.
  void _report(double room) {
    if (!mounted || room == _room) return;
    _room = room;
    widget.onRoom?.call(room);
  }

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    if (shown == null) {
      if (_room != 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (_shown == null) _report(0);
        });
      }
      return const SizedBox.shrink();
    }
    final leaving = widget.child == null;
    final radius = BorderRadius.circular(DjlRadius.control);
    return _HeightReport(
      onHeight: (height) {
        if (_shown != null) _report(height + DockedNotice.gap);
      },
      child: AnimatedBuilder(
        animation: _curve,
        builder: (context, child) => Transform.translate(
          offset: Offset(0, DjlMotion.rise * (1 - _curve.value)),
          child: child,
        ),
        child: FadeTransition(
          opacity: _curve,
          child: IgnorePointer(
            ignoring: leaving,
            child: ExcludeSemantics(
              excluding: leaving,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight:
                      MediaQuery.sizeOf(context).height * DockedNotice.share,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    boxShadow: DjlShadow.float,
                  ),
                  child: ClipRRect(
                    borderRadius: radius,
                    child: SingleChildScrollView(
                      primary: false,
                      child: KeptWaitLines(child: shown),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports its child's height after layout, once per change.
class _HeightReport extends SingleChildRenderObjectWidget {
  const _HeightReport({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderHeightReport(onHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderHeightReport renderObject,
  ) => renderObject.onHeight = onHeight;
}

class _RenderHeightReport extends RenderProxyBox {
  _RenderHeightReport(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final height = size.height;
    if (_last == height) return;
    _last = height;
    WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(height));
  }
}

/// One placeholder block of a skeleton: a shape with the final element's
/// radius, in its [Skeleton]'s block tone (Desk on Paper, Hairline on the
/// Desk), so it shows on the ground it sits on.
class SkeletonBlock extends StatelessWidget {
  const SkeletonBlock({
    this.width,
    this.height = 14,
    this.radius = 7,
    super.key,
  });

  final double? width;
  final double height;
  final double radius;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: _SkeletonTone.of(context),
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// The tone a [Skeleton] gives its [SkeletonBlock]s.
class _SkeletonTone extends InheritedWidget {
  const _SkeletonTone({required this.tone, required super.child});

  final Color tone;

  /// The blocks' tone under [context]: Desk outside any [Skeleton].
  static Color of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_SkeletonTone>()?.tone ??
      DjlColor.desk;

  @override
  bool updateShouldNotify(_SkeletonTone oldWidget) => tone != oldWidget.tone;
}

/// A skeleton shaped like the final card or row: its [child] is built from
/// [SkeletonBlock]s, and a soft highlight sweeps across it (1.2 s a pass,
/// a few passes, then it rests); static under reduced motion. It is one
/// polite status node read as [label] ("Searching hotels").
///
/// [ground] is the colour the skeleton sits on: its blocks are Desk on
/// Paper (and on the white documents), and a step darker, Hairline, on the
/// Desk itself (My Trips), so the same skeleton shows on either ground.
class Skeleton extends StatelessWidget {
  const Skeleton({
    required this.child,
    this.label,
    this.ground = DjlColor.paper,
    super.key,
  });

  final Widget child;
  final String? label;
  final Color ground;

  /// The blocks' tone on [ground].
  static Color blockTone(Color ground) =>
      ground == DjlColor.desk ? DjlColor.hairline : DjlColor.desk;

  /// Passes before the sweep rests, so a long wait is not a strobe.
  static const passes = 5;

  @override
  Widget build(BuildContext context) {
    if (DjlMotion.reduced(context)) return _paint(context, null);
    final clock = context.dependOnInheritedWidgetOfExactType<_SweepClock>();
    if (clock != null) return _paint(context, clock.progress);
    return SkeletonGroup(
      child: Builder(
        builder: (c) => _paint(
          c,
          c.dependOnInheritedWidgetOfExactType<_SweepClock>()?.progress,
        ),
      ),
    );
  }

  Widget _paint(BuildContext context, Animation<double>? sweep) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tone = dark ? DjlColor.inkRaised : Skeleton.blockTone(ground);
    final highlight = dark
        ? Color.lerp(tone, DjlColor.paper, .09)!
        : Color.lerp(tone, DjlColor.paper, .75)!;
    final body = sweep == null
        ? child
        : AnimatedBuilder(
            animation: sweep,
            child: child,
            builder: (context, child) {
              if (sweep.isCompleted || sweep.isDismissed) return child!;
              final x = -1.5 + ((sweep.value * passes) % 1) * 3;
              return ShaderMask(
                blendMode: BlendMode.srcATop,
                shaderCallback: (rect) => LinearGradient(
                  begin: Alignment(x - .6, 0),
                  end: Alignment(x + .6, 0),
                  colors: [tone, highlight, tone],
                ).createShader(rect),
                child: child,
              );
            },
          );
    return Semantics(
      container: true,
      liveRegion: label != null,
      label: trCopy(context, label),
      excludeSemantics: true,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: _SkeletonTone(tone: tone, child: body),
        ),
      ),
    );
  }
}

/// One finite ticker per loading region. Separate masks keep the gaps,
/// card backgrounds and dividers outside the moving highlight.
class SkeletonGroup extends StatefulWidget {
  const SkeletonGroup({required this.child, super.key});
  final Widget child;
  @override
  State<SkeletonGroup> createState() => _SkeletonGroupState();
}

class _SkeletonGroupState extends State<SkeletonGroup>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200 * Skeleton.passes),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DjlMotion.reduced(context)) {
      controller.stop();
    } else if (!controller.isAnimating && !controller.isCompleted) {
      controller.forward();
    }
  }

  @override
  Widget build(BuildContext context) =>
      _SweepClock(progress: controller, child: widget.child);

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }
}

class _SweepClock extends InheritedWidget {
  const _SweepClock({required this.progress, required super.child});
  final Animation<double> progress;
  @override
  bool updateShouldNotify(_SweepClock oldWidget) =>
      progress != oldWidget.progress;
}

/// Shows a transient success ("Traveler details saved."): an Ink capsule
/// toast above the tab bar on iOS, a SnackBar on Android, for 4 seconds.
/// Success only: never an error or a money outcome. The text is announced
/// politely.
void showDjlToast(BuildContext context, String message) {
  final platform = Theme.of(context).platform;
  if (platform != TargetPlatform.iOS && platform != TargetPlatform.macOS) {
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(trCopy(context, message)),
          duration: DjlToast.duration,
        ),
      );
    return;
  }
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) => DjlToast(
      message: message,
      onDone: () {
        if (entry.mounted) entry.remove();
      },
    ),
  );
  overlay.insert(entry);
}

/// The iOS toast: an Ink capsule that fades and rises in, stays for
/// [duration], and fades out (fade only under reduced motion).
///
/// It sits in the root overlay, above every page's Material, so it carries
/// its own transparent [Material]: its words inherit the Geist theme text
/// style there, never the app's debug fallback with its yellow double
/// underline (PM decision 111).
class DjlToast extends StatefulWidget {
  const DjlToast({
    required this.message,
    required this.onDone,
    this.bottom,
    this.hold = duration,
    super.key,
  });

  final String message;
  final VoidCallback onDone;

  /// The distance from the bottom of the overlay; by default the toast
  /// clears the home indicator and the floating tab capsule.
  final double? bottom;

  /// How long the toast stays before it leaves; [duration] in the app.
  final Duration hold;

  static const duration = Duration(seconds: 4);

  /// Space kept above the bottom edge for the floating tab capsule.
  static const clearance = 96.0;

  @override
  State<DjlToast> createState() => _DjlToastState();
}

class _DjlToastState extends State<DjlToast> {
  bool _shown = false;
  Timer? _hold;
  Timer? _leave;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _shown = true);
      final view = View.of(context);
      unawaited(
        SemanticsService.sendAnnouncement(
          view,
          widget.message,
          Directionality.of(context),
        ),
      );
    });
    _hold = Timer(widget.hold, () {
      if (!mounted) return;
      setState(() => _shown = false);
      _leave = Timer(DjlMotion.exit, widget.onDone);
    });
  }

  @override
  void dispose() {
    _hold?.cancel();
    _leave?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final reduce = DjlMotion.reduced(context);
    final bottom =
        widget.bottom ??
        MediaQuery.viewPaddingOf(context).bottom + DjlToast.clearance;
    return Positioned(
      left: DjlSpace.gutter,
      right: DjlSpace.gutter,
      bottom: bottom,
      child: Material(
        type: MaterialType.transparency,
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: _shown ? 1 : 0,
            duration: _shown ? DjlMotion.state : DjlMotion.exit,
            curve: _shown ? DjlMotion.ease : DjlMotion.exitEase,
            child: AnimatedSlide(
              offset: _shown || reduce ? Offset.zero : const Offset(0, .2),
              duration: reduce ? Duration.zero : DjlMotion.state,
              curve: DjlMotion.ease,
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: DjlColor.ink,
                    borderRadius: BorderRadius.circular(DjlRadius.pill),
                    boxShadow: DjlShadow.float,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const TravelIcon(
                        TravelIcons.included,
                        size: 18,
                        color: DjlColor.onInk,
                        strokeWidth: 1.8,
                        scaleWithText: true,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          trCopy(context, widget.message),
                          style: t.geist(
                            15,
                            560,
                            height: 1.3,
                            color: DjlColor.onInk,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A neutral notice for an offer or trip whose kind this build cannot show
/// (fail closed: nothing to pay or cancel). Pass the exact
/// `unsupportedKindMessage`.
class UnsupportedKindNotice extends StatelessWidget {
  const UnsupportedKindNotice(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) =>
      InlineNotice(message, tone: DjlTone.neutral, live: false);
}

/// The body of the Unavailable page (an unknown route, or a path whose
/// arguments do not match it): one neutral notice and no other action; Back
/// is the way out.
class UnavailableState extends StatelessWidget {
  const UnavailableState({
    this.message = 'This screen is unavailable. Go back and try again.',
    super.key,
  });

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      DjlSpace.gutter,
      DjlSpace.md,
      DjlSpace.gutter,
      DjlSpace.xxl,
    ),
    child: InlineNotice(message, tone: DjlTone.neutral),
  );
}

/// The signed-out block on My Trips, Account and checkout: the lead line,
/// an Ink "Sign in" pill (key `sign-in-open`) and a "Create account" text
/// action, each opening the sign-in sheet in its mode.
class InvitationBlock extends StatelessWidget {
  const InvitationBlock({
    required this.lead,
    required this.onSignIn,
    required this.onCreateAccount,
    this.surface,
    this.displayed = true,
    this.signInLabel = 'Sign in',
    this.createLabel = 'Create account',
    super.key,
  });

  final String lead;
  final VoidCallback? onSignIn;
  final VoidCallback? onCreateAccount;
  final WelcomeSurface? surface;
  final bool displayed;
  final String signInLabel;
  final String createLabel;

  static const signInKey = ValueKey('sign-in-open');

  @override
  Widget build(BuildContext context) {
    if (surface case final page?) {
      return TravelWelcome(
        surface: page,
        displayed: displayed,
        lead: lead,
        actions: WelcomeActions(
          ticket: page == WelcomeSurface.trips,
          signInKey: signInKey,
          signInLabel: signInLabel,
          createLabel: createLabel,
          onSignIn: onSignIn,
          onCreate: onCreateAccount,
        ),
      );
    }
    final t = DjlType.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(DjlSpace.lg),
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.card),
        boxShadow: DjlShadow.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(trCopy(context, lead), style: t.body),
          const SizedBox(height: DjlSpace.md),
          Wrap(
            spacing: DjlSpace.md,
            runSpacing: DjlSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DjlPill(signInLabel, buttonKey: signInKey, onPressed: onSignIn),
              TextAction(
                trCopy(context, createLabel),
                onPressed: onCreateAccount,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// One row of an [InsetGroup]: a title, an optional value under it (text
/// values sit under their label), a chevron when it opens something; Error
/// text for a destructive row ("Sign out").
///
/// The leading glyph centres on the title's first line and, like the
/// chevron, grows with the text (capped at 1.5x, PM decision 66). A row that
/// is an action ([button], and every [destructive] row) stays a button when
/// [onTap] is null, announced as disabled (the busy "Sign out"); a row with
/// nothing behind it ("Version") is plain text.
class InsetRow extends StatelessWidget {
  const InsetRow({
    required this.title,
    this.value,
    this.icon,
    this.onTap,
    this.destructive = false,
    this.button = false,
    this.trailing,
    this.textBelowIcons = false,
    super.key,
  });

  final String title;
  final String? value;
  final TravelIconData? icon;
  final VoidCallback? onTap;
  final bool destructive;

  /// The row is an action even while [onTap] is null.
  final bool button;

  /// Replaces the chevron (a busy indicator while signing out).
  final Widget? trailing;

  /// Leave long reading text the full row width at accessibility sizes.
  final bool textBelowIcons;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final color = destructive ? DjlColor.error : DjlColor.ink;
    final titleStyle = t.geist(16, 560, height: 1.3, color: color);
    final leading = icon == null
        ? null
        : LineGlyph(
            icon!,
            size: 20,
            line: titleStyle,
            color: color,
            strokeWidth: TravelIcons.restStroke,
          );
    final end =
        trailing ??
        (onTap != null && !destructive
            ? TravelIcon(
                TravelIcons.next,
                size: 18,
                color: t.secondary,
                strokeWidth: 1.8,
                scaleWithText: true,
              )
            : null);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(trCopy(context, title), style: titleStyle),
        if (value != null) Text(trCopy(context, value!), style: t.caption),
      ],
    );
    final row = Container(
      constraints: BoxConstraints(minHeight: DjlSpace.target(context) + 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: textBelowIcons
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [?leading, const Spacer(), ?end]),
                const SizedBox(height: DjlSpace.xxs),
                words,
              ],
            )
          : Row(
              children: [
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (leading != null) ...[
                        leading,
                        const SizedBox(width: 12),
                      ],
                      Expanded(child: words),
                    ],
                  ),
                ),
                ?end,
              ],
            ),
    );
    if (onTap == null && !button && !destructive) {
      return MergeSemantics(child: row);
    }
    return Pressable(
      onTap: onTap,
      pressedScale: DjlMotion.cardPressScale,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      child: row,
    );
  }
}

/// An inset grouped list (settings-shaped content): a white 20 radius group
/// holding 12 radius rows at an 8 inset, with indented hairlines.
class InsetGroup extends StatelessWidget {
  const InsetGroup({required this.children, this.header, super.key});

  final List<Widget> children;
  final String? header;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The header starts where the rows' text does: the group's 8 pt
        // inset plus the row's 14.
        if (header != null)
          Padding(
            padding: const EdgeInsetsDirectional.only(
              start: DjlSpace.xs + 14,
              bottom: 8,
            ),
            child: Semantics(
              header: true,
              child: Text(
                trCopy(context, header!),
                style: t.geist(14, 600, color: t.secondary),
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(DjlSpace.xs),
          decoration: BoxDecoration(
            color: DjlColor.paper,
            borderRadius: BorderRadius.circular(DjlRadius.inner),
            boxShadow: DjlShadow.rest,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) Hairline(indent: 14),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// The account's identity row: an Ink disc with the user glyph and the
/// account label exactly as the session gives it. The 48 pt disc is fixed:
/// its glyph keeps its size at every text size.
class IdentityRow extends StatelessWidget {
  const IdentityRow({required this.label, super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return MergeSemantics(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: DjlColor.ink,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const TravelIcon(
              TravelIcons.account,
              size: 22,
              color: DjlColor.onInk,
              strokeWidth: 1.8,
            ),
          ),
          const SizedBox(width: DjlSpace.md),
          Expanded(child: Text(trCopy(context, label), style: t.headline)),
        ],
      ),
    );
  }
}
