/// Sheet presenters for the shell (docs/design/mobile.md 3.3 and 3.4).
library;

import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async' show scheduleMicrotask;

import 'package:flutter/cupertino.dart' show CupertinoSheetRoute;
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show PredictiveBackEvent;

import '../../core/travel_icons.dart';
import '../layout.dart' show ContentSheetBody, sheetFooterKey;
import '../tokens.dart';
import '../type.dart';

/// How tall a task sheet opens (mobile.md 3.3, PM decision 87).
enum DjlSheetSize {
  /// The large detent: 94% of the screen, for pickers and the ticket.
  large,

  /// Sized to its content (at most the large detent), for short choices
  /// such as driver age and sort.
  medium,
}

/// Presents a self-contained task as a sheet over the current screen and
/// above the section bar, opened on the root navigator, so the tab bar never
/// sits over a sheet (mobile.md 3.1), and the screen under it stays visible
/// and in place. It has the platform's drag handle, room for the keyboard,
/// and [builder]'s content under an optional [title].
///
/// * [DjlSheetSize.large] (the default): 94% of the screen, a 48 pt Close at
///   the top end, and the content filling the rest (it scrolls itself).
/// * [DjlSheetSize.medium]: as tall as its content and no taller than the
///   large detent; the content must size itself (a `Column` with
///   `mainAxisSize: MainAxisSize.min`, no `Expanded` or `ListView`) and the
///   sheet scrolls it when it does not fit.
///
/// [title] ("Dates", "Dates and times", "Driver age") is the sheet's
/// landmark: one header that also names the route, so screen readers land
/// on it when the sheet rises. Without it the content's first heading is the
/// title (the ticket's landmark, mobile.md 3.5).
///
/// A medium picker's [footer] (the guests picker's and the driver age
/// picker's Done) is the shared picker scaffold: Done stays pinned in a
/// footer clear of the home indicator at every text size, and the content
/// scrolls above it when the sheet cannot hold both (PM decision 113,
/// [ContentSheetBody]). From 150% text such a picker opens at the large
/// detent (mobile.md 7.x "Sheets", PM decision 132 (3)), Done pinned at
/// its foot.
///
/// Swipe down, the scrim, Close, Escape and Back all dismiss it with no
/// result; Android's predictive Back previews the dismissal
/// ([DjlSheetBackPreview]). A sheet that is closing takes no taps, so a tap
/// just after it starts closing reaches the screen under it
/// ([DjlModalSheetRoute], PM decision 132 (18)).
Future<T?> showTaskSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
  String? title,
  DjlSheetSize size = DjlSheetSize.large,
  WidgetBuilder? footer,
}) {
  assert(
    footer == null || size == DjlSheetSize.medium,
    'A large sheet pins its own footer.',
  );
  return showDjlModalSheet<T>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    barrierColor: DjlColor.ink.withValues(alpha: .32),
    builder: (sheetContext) => size == DjlSheetSize.medium
        ? _MediumSheet(title: title, builder: builder, footer: footer)
        : _TaskSheet(title: title, builder: builder),
  );
}

/// The sheet's title: a header that names the route, in its own node. A
/// medium picker's title is a [PickerTitle] ([picker]).
class _SheetTitle extends StatelessWidget {
  const _SheetTitle(this.text, {this.picker = false});

  final String text;
  final bool picker;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    header: true,
    namesRoute: true,
    // Capped at 150% and fitted to its widest word (PM decision 109).
    child: picker
        ? PickerTitle(text)
        : FitText.title(
            trCopy(context, text),
            style: DjlType.of(context).title2,
          ),
  );
}

/// A picker sheet's title (the guests, passengers, driver age and sort
/// sheets: "2 guests", "Driver age"), set in Title 2: capped at 150% like
/// every title and fitted to its widest word (PM decision 109), but never
/// drawn smaller than the row labels under it ([rowLabelSize], the
/// stepper's and the choice rows' labels), which follow the reader's text
/// size: past the cap (about 206% and up, AX5) it grows with them (PM
/// decisions 132 (19) and 134 (1)).
class PickerTitle extends StatelessWidget {
  const PickerTitle(this.text, {this.semanticsLabel, super.key});

  final String text;
  final String? semanticsLabel;

  /// The size of a picker's row labels at 100% text: a stepper's label
  /// ("Guests", "Passengers") and a choice row's ("Economy", "25–69").
  static const rowLabelSize = 16.0;

  /// The most a title in [heading] grows with [reader] so that it is never
  /// drawn smaller than a label of [labelSize]: the title cap, or past it
  /// the labels' own size.
  static double capFor(
    TextScaler reader,
    TextStyle heading, {
    double labelSize = rowLabelSize,
  }) {
    final size = heading.fontSize ?? 14;
    final capped = reader
        .clamp(maxScaleFactor: DjlType.titleScaleCap)
        .scale(size);
    final floor = reader.scale(labelSize);
    return capped >= floor ? DjlType.titleScaleCap : floor / size;
  }

  @override
  Widget build(BuildContext context) {
    final style = DjlType.of(context).title2;
    return FitText(
      trCopy(context, text),
      style: style,
      semanticsLabel: trCopy(context, semanticsLabel),
      cap: capFor(MediaQuery.textScalerOf(context), style),
    );
  }
}

class _TaskSheet extends StatelessWidget {
  const _TaskSheet({required this.builder, this.title});

  final WidgetBuilder builder;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final closeLabel = MaterialLocalizations.of(context).closeButtonTooltip;
    final close = IconButton(
      tooltip: trCopy(context, closeLabel),
      onPressed: () => Navigator.maybePop(context),
      icon: const TravelIcon(
        TravelIcons.close,
        size: 22,
        color: DjlColor.ink,
        strokeWidth: 2,
      ),
    );
    final title = this.title;
    return FractionallySizedBox(
      heightFactor: .94,
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title == null)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(end: DjlSpace.xs),
                  child: close,
                ),
              )
            else
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  DjlSpace.gutter,
                  0,
                  DjlSpace.xs,
                  DjlSpace.xs,
                ),
                child: Row(
                  children: [
                    Expanded(child: _SheetTitle(title)),
                    const SizedBox(width: DjlSpace.xs),
                    close,
                  ],
                ),
              ),
            Expanded(child: Builder(builder: builder)),
          ],
        ),
      ),
    );
  }
}

class _MediumSheet extends StatelessWidget {
  const _MediumSheet({required this.builder, this.title, this.footer});

  final WidgetBuilder builder;
  final String? title;
  final WidgetBuilder? footer;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final title = this.title;
    final footer = this.footer;
    if (footer != null && djlUnpins(context)) {
      // From 150% text a picker opens at the large detent, its Done pinned
      // at the foot (PM decision 132 (3)).
      return _LargePickerSheet(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              _SheetTitle(title, picker: true),
              const SizedBox(height: DjlSpace.md),
            ],
            Builder(builder: builder),
          ],
        ),
        footer: Builder(builder: footer),
      );
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          _SheetTitle(title, picker: true),
          const SizedBox(height: DjlSpace.md),
        ],
        Builder(builder: builder),
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: media.size.height * .94),
        child: footer == null
            ? SingleChildScrollView(
                // Above the home indicator or the gesture handle.
                padding: EdgeInsets.fromLTRB(
                  DjlSpace.gutter,
                  0,
                  DjlSpace.gutter,
                  DjlSpace.lg + media.viewPadding.bottom,
                ),
                child: content,
              )
            : ContentSheetBody(
                content: content,
                footer: Builder(builder: footer),
              ),
      ),
    );
  }
}

/// A picker at the large detent (from 150% text): its content scrolls in
/// the sheet's height above its pinned footer, which keeps clear of the
/// home indicator or the gesture handle; a hairline tops the footer while
/// the content runs under it (as [ContentSheetBody] draws it).
class _LargePickerSheet extends StatefulWidget {
  const _LargePickerSheet({required this.content, required this.footer});

  final Widget content;
  final Widget footer;

  @override
  State<_LargePickerSheet> createState() => _LargePickerSheetState();
}

class _LargePickerSheetState extends State<_LargePickerSheet> {
  bool _overflows = false;

  bool _measure(ScrollMetricsNotification notification) {
    final overflows = notification.metrics.maxScrollExtent > 0;
    if (overflows != _overflows) setState(() => _overflows = overflows);
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return FractionallySizedBox(
      heightFactor: .94,
      child: Padding(
        padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: _measure,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: DjlSpace.gutter,
                  ),
                  child: widget.content,
                ),
              ),
            ),
            DecoratedBox(
              key: sheetFooterKey,
              decoration: BoxDecoration(
                color: DjlColor.paper,
                border: _overflows
                    ? Border(top: BorderSide(color: djlHairline(context)))
                    : null,
              ),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  DjlSpace.gutter,
                  DjlSpace.sm,
                  DjlSpace.gutter,
                  DjlSpace.lg + media.viewPadding.bottom,
                ),
                child: widget.footer,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows a modal bottom sheet as Flutter's `showModalBottomSheet` does, as a
/// [DjlModalSheetRoute], so Android's predictive Back previews its
/// dismissal (PM decision 105). Every sheet of the app opens through it or
/// through that route.
Future<T?> showDjlModalSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool useRootNavigator = false,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  bool? showDragHandle,
  Color? backgroundColor,
  Color? barrierColor,
}) {
  final navigator = useRootNavigator
      ? travelNavigator(context)
      : Navigator.of(context);
  final localizations = MaterialLocalizations.of(context);
  return navigator.push(
    DjlModalSheetRoute<T>(
      builder: builder,
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      isScrollControlled: isScrollControlled,
      barrierLabel: trCopy(context, localizations.scrimLabel),
      barrierOnTapHint: localizations.scrimOnTapHint(
        localizations.bottomSheetLabel,
      ),
      backgroundColor: backgroundColor,
      modalBarrierColor:
          barrierColor ?? Theme.of(context).bottomSheetTheme.modalBarrierColor,
      showDragHandle: showDragHandle,
      useSafeArea: useSafeArea,
    ),
  );
}

/// A Material modal bottom sheet whose page previews Android's predictive
/// Back ([DjlSheetBackPreview]): the whole sheet, its handle and its content
/// shrink and drop together while the gesture is held.
///
/// Once it starts closing (a choice, Done, Close, the scrim, swipe-down or
/// Back) it takes no more taps, and a tap that follows at once reaches the
/// screen under it (PM decision 132 (18)). Flutter's navigator absorbs every
/// pointer until its next frame after a route is popped between frames, and
/// the scrim and the sheet only learn they are closing when that frame
/// rebuilds them; on a slow frame (a choice that re-sorts the results under
/// the sheet) the first tap on the screen under it, "Filters" just after a
/// Sort choice, was swallowed. So the scrim and the sheet stop taking taps
/// the moment the closing starts ([_PassWhileClosing]), and the navigator's
/// pointer absorber is released right after the pop: the screen under a
/// closing sheet keeps the layout it had, so nothing stale is hit.
class DjlModalSheetRoute<T> extends ModalBottomSheetRoute<T> {
  DjlModalSheetRoute({
    required super.builder,
    required super.isScrollControlled,
    super.capturedThemes,
    super.barrierLabel,
    super.barrierOnTapHint,
    super.backgroundColor,
    super.elevation,
    super.shape,
    super.clipBehavior,
    super.constraints,
    super.modalBarrierColor,
    super.showDragHandle,
    super.useSafeArea,
    super.sheetAnimationStyle,
    super.settings,
  });

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => _PassWhileClosing(
    route: this,
    child: DjlSheetBackPreview(
      child: super.buildPage(context, animation, secondaryAnimation),
    ),
  );

  @override
  Widget buildModalBarrier() =>
      _PassWhileClosing(route: this, child: super.buildModalBarrier());

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    _releasePointers();
    return popped;
  }

  /// Undoes the navigator's one-frame pointer absorb that follows a pop
  /// between frames (see the class notes), once the pop has finished.
  void _releasePointers() {
    final overlay = navigator?.overlay;
    if (overlay == null ||
        SchedulerBinding.instance.schedulerPhase != SchedulerPhase.idle) {
      return;
    }
    scheduleMicrotask(() {
      if (!overlay.mounted) return;
      final absorber = overlay.context
          .findAncestorRenderObjectOfType<RenderAbsorbPointer>();
      if (absorber != null && absorber.absorbing) absorber.absorbing = false;
    });
  }
}

/// Lets taps through [child] (the sheet or its scrim) from the moment
/// [route] starts closing, read at the tap itself rather than at the next
/// build.
class _PassWhileClosing extends SingleChildRenderObjectWidget {
  const _PassWhileClosing({required this.route, super.child});

  final ModalRoute<Object?> route;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderPassWhileClosing(route);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPassWhileClosing renderObject,
  ) => renderObject.route = route;
}

class _RenderPassWhileClosing extends RenderProxyBox {
  _RenderPassWhileClosing(this.route);

  ModalRoute<Object?> route;

  bool get _closing {
    final animation = route.animation;
    return !route.isActive ||
        (animation != null && !animation.isForwardOrCompleted);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !_closing && super.hitTest(result, position: position);
}

/// Android's predictive Back on a modal sheet (PM decision 105, mobile.md
/// 4.6): while the Back gesture is held the sheet shrinks toward [minScale]
/// about its bottom edge and drops by up to [drop] of its height, following
/// the finger; a cancelled gesture springs it back and a committed one
/// dismisses it. Under reduced motion it only drops, with no scale, and a
/// cancelled gesture puts it back at once.
///
/// It takes the gesture only while its sheet is the screen on top and may
/// close (a sheet that holds Back, such as a cancellation being confirmed,
/// keeps it). Platforms without the gesture never send it.
class DjlSheetBackPreview extends StatefulWidget {
  const DjlSheetBackPreview({required this.child, super.key});

  final Widget child;

  /// The scale the sheet reaches at the end of the gesture.
  static const minScale = .9;

  /// The share of its height the sheet drops at the end of the gesture.
  static const drop = .08;

  @override
  State<DjlSheetBackPreview> createState() => _DjlSheetBackPreviewState();
}

class _DjlSheetBackPreviewState extends State<DjlSheetBackPreview>
    with WidgetsBindingObserver, SingleTickerProviderStateMixin {
  /// How far the gesture has gone, 0 to 1.
  late final _progress = AnimationController(vsync: this);

  /// Whether this sheet took the gesture under way.
  bool _held = false;

  /// The sheet's height when the gesture started.
  double _height = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _progress.dispose();
    super.dispose();
  }

  /// The sheet's own height (its [BottomSheet]), or the page's.
  double _sheetHeight() {
    double? height;
    void visit(Element element) {
      if (height != null) return;
      final box = element.renderObject;
      if (element.widget is BottomSheet && box is RenderBox && box.hasSize) {
        height = box.size.height;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return height ?? (context.size?.height ?? 0);
  }

  @override
  bool handleStartBackGesture(PredictiveBackEvent backEvent) {
    final route = ModalRoute.of(context);
    if (backEvent.isButtonEvent ||
        route == null ||
        !route.isCurrent ||
        route.popDisposition == RoutePopDisposition.doNotPop) {
      return false;
    }
    _held = true;
    _height = _sheetHeight();
    _progress.value = backEvent.progress;
    return true;
  }

  @override
  void handleUpdateBackGestureProgress(PredictiveBackEvent backEvent) {
    if (_held) _progress.value = backEvent.progress;
  }

  @override
  void handleCancelBackGesture() {
    if (!_held) return;
    _held = false;
    _settle();
  }

  @override
  void handleCommitBackGesture() {
    if (!_held) return;
    _held = false;
    // The sheet leaves from where the gesture left it. A sheet that started
    // holding Back meanwhile stays, and settles back.
    final route = ModalRoute.of(context);
    Navigator.of(context).maybePop().then((_) {
      if (mounted && (route?.isCurrent ?? false)) _settle();
    });
  }

  /// Back to rest: a spring on the state curve, or at once under reduced
  /// motion.
  void _settle() {
    if (DjlMotion.reduced(context)) {
      _progress.value = 0;
    } else {
      _progress.animateTo(0, duration: DjlMotion.state, curve: DjlMotion.ease);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scales = !DjlMotion.reduced(context);
    return AnimatedBuilder(
      animation: _progress,
      builder: (context, child) {
        final progress = _progress.value;
        return Transform.translate(
          offset: Offset(0, DjlSheetBackPreview.drop * _height * progress),
          child: Transform.scale(
            scale: scales
                ? 1 - (1 - DjlSheetBackPreview.minScale) * progress
                : 1,
            alignment: Alignment.bottomCenter,
            child: child,
          ),
        );
      },
      child: widget.child,
    );
  }
}

/// A closing iOS sheet always finishes closing (finish review NF1).
///
/// Flutter's [CupertinoSheetRoute] lets its whole sheet be dragged, and the
/// drag writes the route's animation directly. A drag that starts on a
/// sheet that is already closing (Cancel, or a choice, then a swipe on the
/// sheet before it has gone) stops the closing animation, and when the
/// finger lifts nothing restarts it: the sheet stays on screen, popped but
/// never removed, ignoring Cancel, while the next choice on it popped the
/// screen under it and left the app on a frozen sheet over black. So:
///
/// * only the sheet on top can be dragged, so a closing sheet takes no new
///   drag;
/// * once no gesture holds the navigator, a popped sheet whose closing was
///   stopped (a drag already under way when it was popped) runs its closing
///   on to the end, so the route is always removed and the screen under it
///   answers again.
mixin DjlSheetCloseGuard<T> on CupertinoSheetRoute<T> {
  ValueListenable<bool>? _gestures;
  bool _watchingStatus = false;

  /// Only the sheet on top can be dragged down; a closing sheet cannot be
  /// dragged back up.
  @override
  bool get enableDrag => super.enableDrag && isCurrent;

  @override
  bool didPop(T? result) {
    final popped = super.didPop(result);
    final gestures = navigator?.userGestureInProgressNotifier;
    if (gestures != null && _gestures == null) {
      _gestures = gestures..addListener(_finishClosing);
    }
    if (!_watchingStatus) {
      _watchingStatus = true;
      animation?.addStatusListener(_closed);
    }
    _finishClosing();
    return popped;
  }

  /// Runs a popped sheet's stopped closing on to the end.
  void _finishClosing() {
    final navigator = this.navigator;
    final controller = this.controller;
    if (isActive || navigator == null || controller == null) return;
    if (navigator.userGestureInProgress) return;
    if (controller.isAnimating || controller.isDismissed) return;
    controller.reverse();
  }

  void _closed(AnimationStatus status) {
    if (status.isDismissed && !isActive) _stopWatching();
  }

  void _stopWatching() {
    _gestures?.removeListener(_finishClosing);
    _gestures = null;
    if (_watchingStatus) {
      _watchingStatus = false;
      animation?.removeStatusListener(_closed);
    }
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }
}
