import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/travel_navigation.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n.dart';
import '../../../../core/offer_kind.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';

typedef HomeCollectionItem = ({
  String name,
  String? detail,
  Widget image,
  OfferKind kind,
});

/// Returns the selected plan's index, or null on Back, drag or dismissal.
Future<int?> showHomeCollection(
  BuildContext context, {
  required List<HomeCollectionItem> items,
}) {
  final navigator = travelNavigator(context);
  final labels = MaterialLocalizations.of(context);
  TravelFeedback.selectionClick();
  return navigator.push(
    DjlModalSheetRoute<int>(
      capturedThemes: InheritedTheme.capture(
        from: context,
        to: navigator.context,
      ),
      barrierLabel: labels.scrimLabel,
      barrierOnTapHint: labels.scrimOnTapHint(labels.bottomSheetLabel),
      isScrollControlled: true,
      useSafeArea: true,
      // The native handle supports swipe dismissal and an accessible handle
      // action. Let content determine height, even with a single plan.
      showDragHandle: true,
      clipBehavior: Clip.antiAlias,
      backgroundColor: DjlColor.paper,
      modalBarrierColor: DjlColor.ink.withValues(alpha: .35),
      sheetAnimationStyle: DjlMotion.reduced(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: DjlMotion.enter,
              reverseDuration: DjlMotion.status,
            ),
      builder: (_) => _PlanningSheet(items: items),
    ),
  );
}

class _PlanningSheet extends StatefulWidget {
  const _PlanningSheet({required this.items});
  final List<HomeCollectionItem> items;
  @override
  State<_PlanningSheet> createState() => _PlanningSheetState();
}

class _PlanningSheetState extends State<_PlanningSheet> {
  OfferKind? filter;
  List<HomeCollectionItem> get items => widget.items;

  Widget _filter(OfferKind? value, String label, TravelIconData? icon) {
    final chosen = filter == value;
    final color = chosen ? TravelPalette.surface : DjlColor.ink;
    return Pressable(
      selected: chosen,
      selectionClick: true,
      onTap: () {
        if (!chosen) setState(() => filter = value);
      },
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.state),
        curve: DjlMotion.ease,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: chosen ? DjlColor.ink : DjlColor.desk,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              TravelIcon(
                icon,
                size: 17,
                color: chosen ? TravelPalette.travelYellow : color,
              ),
              const SizedBox(width: 7),
            ],
            Text(
              trCopy(context, label),
              style: DjlType.of(context).geist(15, 610, color: color),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final type = DjlType.of(context);
    final narrow = MediaQuery.sizeOf(context).width < 360 || djlStacks(context);
    final photo = narrow ? const Size(62, 56) : const Size(84, 62);
    final rows = items.indexed
        .where((r) => filter == null || r.$2.kind == filter)
        .toList();
    final header = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(20, 0, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  namesRoute: true,
                  child: FitText.title(
                    trCopy(context, 'Continue planning'),
                    style: type.geist(26, 760, trackingEm: -.03, height: 1.12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const CircleAvatar(
                  radius: 16,
                  backgroundColor: DjlColor.desk,
                  child: TravelIcon(
                    TravelIcons.close,
                    size: 17,
                    color: DjlColor.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (items.map((i) => i.kind).toSet().length > 1)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _filter(null, 'All', null),
                  for (final (kind, label, icon) in [
                    (OfferKind.flight, 'Flights', TravelIcons.flight),
                    (OfferKind.hotel, 'Hotels', TravelIcons.hotel),
                    (OfferKind.car, 'Cars', TravelIcons.car),
                  ])
                    if (items.any((i) => i.kind == kind)) ...[
                      const SizedBox(width: 8),
                      _filter(kind, label, icon),
                    ],
                ],
              ),
            ),
          ),
      ],
    );
    // Keep Close in reach while long lists scroll. Very short displays and
    // large type can scroll the header too, so no plan is obscured.
    final pin = !djlUnpins(context) && MediaQuery.sizeOf(context).height > 440;
    final list = SingleChildScrollView(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewPaddingOf(context).bottom + 12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!pin) header,
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(20),
              child: Text(
                trCopy(context, 'No recent searches'),
                style: type.geist(16, 480, color: type.secondary),
              ),
            ),
          for (final (position, (i, item)) in rows.indexed) ...[
            if (position > 0)
              Divider(
                height: 1,
                indent: DjlSpace.gutter + photo.width + 14,
                endIndent: DjlSpace.gutter,
                color: djlHairline(context),
              ),
            _PlanRow(key: ValueKey(i), item: item, index: i, photo: photo),
          ],
        ],
      ),
    );
    return AnimatedSize(
      alignment: Alignment.bottomCenter,
      duration: DjlMotion.of(context, DjlMotion.state),
      curve: DjlMotion.ease,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .85,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (pin) header,
            Flexible(child: list),
          ],
        ),
      ),
    );
  }
}

class _PlanRow extends StatefulWidget {
  const _PlanRow({
    required this.item,
    required this.index,
    required this.photo,
    super.key,
  });
  final HomeCollectionItem item;
  final int index;
  final Size photo;

  @override
  State<_PlanRow> createState() => _PlanRowState();
}

class _PlanRowState extends State<_PlanRow> {
  bool _down = false;

  void _press(bool value) {
    if (_down != value) setState(() => _down = value);
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final name = trCopy(context, widget.item.name);
    final detail = trCopy(context, widget.item.detail);
    final delay = widget.index.clamp(0, 4) * 26;
    final duration = DjlMotion.of(context, DjlMotion.fast);
    return TweenAnimationBuilder<double>(
      duration: DjlMotion.of(context, Duration(milliseconds: 280 + delay)),
      tween: Tween(begin: 0, end: 1),
      curve: Interval(delay / (280 + delay), 1, curve: DjlMotion.ease),
      builder: (_, progress, child) => Opacity(
        opacity: progress,
        child: Transform.translate(
          offset: Offset(0, 8 * (1 - progress)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Listener(
          onPointerDown: (_) => _press(true),
          onPointerUp: (_) => _press(false),
          onPointerCancel: (_) => _press(false),
          child: Pressable(
            borderRadius: BorderRadius.circular(18),
            pressedScale: DjlMotion.cardPressScale,
            semanticLabel: detail == null ? name : '$name, $detail',
            onTap: () {
              if (ModalRoute.isCurrentOf(context) != true) return;
              TravelFeedback.lightImpact();
              Navigator.pop(context, widget.index);
            },
            child: AnimatedContainer(
              duration: duration,
              curve: DjlMotion.ease,
              decoration: BoxDecoration(
                color: _down ? DjlColor.desk : DjlColor.paper,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13),
                    child: SizedBox.fromSize(
                      size: widget.photo,
                      child: widget.item.image,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (name.contains(' → '))
                          RouteText(
                            keepUnitsTogether(name),
                            style: t.geist(18, 690, trackingEm: -.02),
                          )
                        else
                          Text(name, style: t.geist(18, 690, trackingEm: -.02)),
                        if (detail != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            detail,
                            style: t.geist(14, 470, color: t.secondary),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedSlide(
                    offset: _down && !DjlMotion.reduced(context)
                        ? const Offset(.09, 0)
                        : Offset.zero,
                    duration: duration,
                    curve: DjlMotion.ease,
                    child: const CircleAvatar(
                      radius: 16,
                      backgroundColor: TravelPalette.travelYellow,
                      child: TravelIcon(
                        TravelIcons.routeArrow,
                        color: DjlColor.ink,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
