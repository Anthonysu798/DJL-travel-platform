import 'dart:async';
import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import '../../../../core/feedback.dart';
import '../../../../core/app_config.dart' show staysEnabled;
import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/travel_palette.g.dart';
import '../../../../ui/ui.dart';

/// The three travel miniatures share one texture with the place planner.
class TripMiniature extends StatelessWidget {
  const TripMiniature(this.index, {required this.size, super.key});
  final int index;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRect(
      child: OverflowBox(
        minWidth: size * 3,
        maxWidth: size * 3,
        minHeight: size,
        maxHeight: size,
        alignment: Alignment(index - 1.0, 0),
        child: Image.asset(
          'assets/images/home/trip-actions.webp',
          fit: BoxFit.fill,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

/// The panorama is ornamental. Its scroll offset never changes the hit boxes
/// of the title, account actions or bookings.
class TripScene extends StatefulWidget {
  const TripScene({
    required this.child,
    required this.reveal,
    required this.displayed,
    super.key,
  });
  final Widget child;
  final double reveal;
  final bool displayed;
  @override
  State<TripScene> createState() => _TripSceneState();
}

class _TripSceneState extends State<TripScene> {
  final offset = ValueNotifier<double>(0);
  bool warmed = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (warmed) return;
    warmed = true;
    // The sheet should already have its miniatures when first opened.
    // The shell only mounts this scene on the first visit to My Trips.
    for (final name in ['trip-actions', 'journey-case']) {
      unawaited(
        precacheImage(AssetImage('assets/images/home/$name.webp'), context),
      );
    }
  }

  @override
  void dispose() {
    offset.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) {
    final top = MediaQuery.paddingOf(c).top;
    final motion = !DjlMotion.reduced(c);
    final tall = widget.reveal > 0;
    final height = top + (tall ? widget.reveal + 56 : 136);
    final soft = !tall || MediaQuery.textScalerOf(c).scale(16) > 21;
    final ground = tall ? DjlColor.paper : TravelPalette.mintSurface;
    final titlePainter = TextPainter(
      text: TextSpan(
        text: trCopy(c, 'My Trips'),
        style: DjlType.of(c).geist(42, 830, trackingEm: -.03),
      ),
      textDirection: Directionality.of(c),
      textScaler: MediaQuery.textScalerOf(c),
    )..layout();
    final showPlane =
        tall && titlePainter.width + 121 < MediaQuery.sizeOf(c).width * .78;
    titlePainter.dispose();
    final backdrop = Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: TravelPalette.skyPale),
        Image.asset(
          'assets/images/home/trips-riviera.webp',
          fit: BoxFit.cover,
          alignment: const Alignment(.14, 0),
          excludeFromSemantics: true,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: !soft ? const [0, .5, .72, 1] : const [0, .38, .66, 1],
              colors: [
                DjlColor.paper.withValues(alpha: !soft ? .18 : .4),
                DjlColor.paper.withValues(alpha: !soft ? 0 : .4),
                ground.withValues(alpha: !soft ? .12 : .84),
                ground,
              ],
            ),
          ),
        ),
        if (showPlane)
          Positioned(
            right: MediaQuery.sizeOf(c).width * .22,
            top: top - 6,
            child: TweenAnimationBuilder<double>(
              key: ValueKey(widget.displayed),
              tween: Tween(begin: motion && widget.displayed ? 0 : 1, end: 1),
              duration: motion
                  ? const Duration(milliseconds: 740)
                  : Duration.zero,
              curve: Curves.easeOutCubic,
              builder: (c, v, art) => Transform.translate(
                offset: Offset((v - 1) * 24, (1 - v) * 15),
                child: Transform.rotate(angle: (v - 1) * .17, child: art),
              ),
              child: const TripMiniature(0, size: 66),
            ),
          ),
      ],
    );
    return ColoredBox(
      color: ground,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: height,
            child: IgnorePointer(
              child: Flow(
                delegate: _Panorama(offset, motion: motion),
                children: [RepaintBoundary(child: backdrop)],
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: NotificationListener<ScrollNotification>(
              onNotification: (n) {
                if (n.depth == 0 && n.metrics.axis == Axis.vertical) {
                  offset.value = n.metrics.pixels.clamp(0.0, height * 1.2);
                }
                return false;
              },
              child: widget.child,
            ),
          ),
        ],
      ),
    );
  }
}

// Retrying a pending purchase can remove the whole retry panel while the
// viewport is correcting its dimensions. Scroll notifications also arrive
// during that layout pass. The ornament needs paint only, never a rebuild.
class _Panorama extends FlowDelegate {
  _Panorama(this.offset, {required this.motion}) : super(repaint: offset);

  final ValueListenable<double> offset;
  final bool motion;

  @override
  void paintChildren(FlowPaintingContext context) {
    context.paintChild(
      0,
      transform: Matrix4.translationValues(
        0,
        -offset.value * (motion ? .85 : 1),
        0,
      ),
    );
  }

  @override
  bool shouldRepaint(_Panorama oldDelegate) =>
      oldDelegate.motion != motion || oldDelegate.offset != offset;
}

/// A tactile illustration reacts on pointer-down, before switching tabs.
class _Product extends StatefulWidget {
  const _Product(
    this.index,
    this.label,
    this.pick, {
    required this.row,
    required this.compact,
  });
  final int index;
  final String label;
  final ValueChanged<int> pick;
  final bool row, compact;
  @override
  State<_Product> createState() => _ProductState();
}

class _ProductState extends State<_Product> {
  bool held = false;
  void press(bool value) {
    if (mounted && held != value) {
      setState(() => held = value);
    }
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final row = widget.row;
    final label = trCopy(c, widget.label);
    final title = Text(
      label,
      textAlign: row ? TextAlign.start : TextAlign.center,
      style: t.geist(row ? 18 : 15, 660, height: 1.22, trackingEm: -.015),
    );
    final duration = DjlMotion.of(c, DjlMotion.press);
    final lift = held && !DjlMotion.reduced(c);
    final art = AnimatedSlide(
      offset: lift
          ? [
              const Offset(.09, -.12),
              const Offset(0, -.08),
              const Offset(-.1, 0),
            ][widget.index]
          : Offset.zero,
      duration: duration,
      curve: DjlMotion.ease,
      child: AnimatedScale(
        scale: lift ? 1.09 : 1,
        duration: duration,
        curve: DjlMotion.ease,
        child: TripMiniature(
          widget.index,
          size: row
              ? 57
              : widget.compact
              ? 56
              : 67,
        ),
      ),
    );
    return Listener(
      onPointerDown: (_) => press(true),
      onPointerCancel: (_) => press(false),
      onPointerUp: (_) => press(false),
      child: Pressable(
        key: ValueKey('trip-product-${widget.index}'),
        minSize: 48,
        borderRadius: BorderRadius.circular(17),
        semanticLabel: widget.label,
        onTap: () {
          TravelFeedback.selectionClick();
          widget.pick(widget.index);
        },
        child: AnimatedContainer(
          width: double.infinity,
          constraints: BoxConstraints(
            minHeight: row
                ? 64
                : widget.compact
                ? 92
                : 106,
          ),
          duration: duration,
          curve: DjlMotion.ease,
          padding: EdgeInsets.fromLTRB(
            row ? 12 : 4,
            5,
            row ? 12 : 4,
            row ? 5 : 12,
          ),
          decoration: BoxDecoration(
            color: held ? TravelPalette.lemonLight : DjlColor.desk,
            borderRadius: BorderRadius.circular(17),
          ),
          child: row
              ? Row(
                  children: [
                    art,
                    const SizedBox(width: 14),
                    Expanded(child: title),
                    const SizedBox(width: 8),
                    const TravelIcon(TravelIcons.next, size: 19),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [art, const SizedBox(height: 3), title],
                ),
        ),
      ),
    );
  }
}

class TripShortcuts extends StatelessWidget {
  const TripShortcuts({this.onProduct, this.onExplore, super.key});
  final ValueChanged<int>? onProduct;
  final VoidCallback? onExplore;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final compact = MediaQuery.sizeOf(c).height <= 700;
    const actions = [
      (0, 'Find a flight'),
      if (staysEnabled) (1, 'Find a stay'),
      (2, 'Rent a car'),
    ];
    final pick = onProduct;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pick != null) ...[
          Semantics(
            header: true,
            child: Text(
              trCopy(c, 'Plan a trip'),
              style: t.geist(28, 780, height: 1.2, trackingEm: -.025),
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (c, box) {
              final rows =
                  MediaQuery.textScalerOf(c).scale(16) > 19 ||
                  box.maxWidth < 278;
              void choose(int artIndex) => pick(const [1, 0, 2][artIndex]);
              if (rows) {
                return Column(
                  children: [
                    for (final (i, label) in actions)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _Product(
                          i,
                          label,
                          choose,
                          row: true,
                          compact: compact,
                        ),
                      ),
                  ],
                );
              }
              return IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, label) in actions) ...[
                      if (i > 0) const SizedBox(width: 9),
                      Expanded(
                        child: _Product(
                          i,
                          label,
                          choose,
                          row: false,
                          compact: compact,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
        if (onExplore != null) ...[
          SizedBox(height: compact ? 12 : 18),
          Pressable.card(
            key: const ValueKey('trips-explore'),
            semanticLabel: 'Explore destinations',
            onTap: () {
              TravelFeedback.lightImpact();
              onExplore!();
            },
            child: ClipRRect(
              borderRadius: BorderRadius.circular(17),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    child: Image.asset(
                      'assets/images/destinations/banff.webp',
                      fit: BoxFit.cover,
                      alignment: const Alignment(0, .12),
                      excludeFromSemantics: true,
                    ),
                  ),
                  const Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            TravelPalette.tripShortcutStart,
                            TravelPalette.tripShortcutMiddle,
                            TravelPalette.tripShortcutEnd,
                          ],
                          stops: [0, .66, 1],
                        ),
                      ),
                    ),
                  ),
                  ConstrainedBox(
                    constraints: BoxConstraints(minHeight: compact ? 62 : 84),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 15,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              trCopy(c, 'Explore destinations'),
                              style: t.geist(
                                21,
                                710,
                                height: 1.18,
                                color: DjlColor.paper,
                                trackingEm: -.02,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          const CircleAvatar(
                            radius: 19,
                            backgroundColor: TravelPalette.travelYellow,
                            child: TravelIcon(
                              TravelIcons.routeArrow,
                              size: 22,
                              strokeWidth: 2,
                              color: DjlColor.ink,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class TripKindPicker extends StatelessWidget {
  const TripKindPicker({required this.selected, super.key});
  final String selected;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                namesRoute: true,
                child: Text(trCopy(c, 'Booking type'), style: t.title1),
              ),
            ),
            IconButton(
              tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
              onPressed: () => Navigator.pop(c),
              icon: const TravelIcon(TravelIcons.close),
            ),
          ],
        ),
        const SizedBox(height: 12),
        for (final (kind, label, index) in [
          ('All', 'All', -1),
          ('flight', 'Flights', 0),
          ('hotel', 'Hotels', 1),
          ('car', 'Cars', 2),
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 9),
            child: Pressable(
              selected: selected == kind,
              borderRadius: BorderRadius.circular(16),
              onTap: () {
                TravelFeedback.selectionClick();
                Navigator.pop(c, kind);
              },
              child: Container(
                padding: const EdgeInsets.fromLTRB(12, 5, 15, 5),
                decoration: BoxDecoration(
                  color: selected == kind
                      ? TravelPalette.lemonLight
                      : DjlColor.desk,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    if (index < 0)
                      Image.asset(
                        'assets/images/home/journey-case.webp',
                        width: 54,
                        height: 54,
                        excludeFromSemantics: true,
                      )
                    else
                      TripMiniature(index, size: 54),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Text(trCopy(c, label), style: t.geist(18, 650)),
                    ),
                    if (selected == kind)
                      const TravelIcon(
                        TravelIcons.check,
                        size: 22,
                        strokeWidth: 2.1,
                      ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}
