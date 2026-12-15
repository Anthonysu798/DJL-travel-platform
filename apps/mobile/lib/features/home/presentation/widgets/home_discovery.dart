import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'dart:math' as math;
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/clock.dart';
import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../../../flights/presentation/widgets/destination.dart';
import '../../../flights/presentation/widgets/flight_kind_view.dart'
    show offerSegments;
import 'explore_boards.dart';
import 'home_card.dart';
import '../../../../core/app_services.dart';
import 'discovery_photo.dart';

const _yellow = TravelPalette.travelYellow;

/// A finite motion on each new selection or unread count. TravelIcon
/// renders SVG paths from the app's existing HugeIcons set.
class HomeMotion extends StatelessWidget {
  const HomeMotion({
    required this.child,
    required this.trigger,
    this.ring = false,
    super.key,
  });
  final Widget child;
  final Object trigger;
  final bool ring;
  @override
  Widget build(BuildContext context) {
    if (DjlMotion.reduced(context)) return child;
    return TweenAnimationBuilder<double>(
      key: ValueKey(trigger),
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: ring ? 620 : 360),
      child: child,
      builder: (context, t, child) {
        final impulse = math.sin(math.pi * t) * (1 - t);
        return Transform.rotate(
          alignment: ring ? Alignment.topCenter : Alignment.center,
          angle: ring
              ? math.sin(t * math.pi * 5) * .26 * (1 - t)
              : -.09 * impulse,
          child: Transform.scale(scale: 1 + .14 * impulse, child: child),
        );
      },
    );
  }
}

class HomeFares extends StatelessWidget {
  const HomeFares({required this.source, required this.onSelect, super.key});
  final HomeFaresSource source;
  final void Function(String, String) onSelect;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: source,
    builder: (context, _) {
      final t = DjlType.of(context);
      final locale = Localizations.localeOf(context).toString();
      final width = MediaQuery.sizeOf(context).width;
      final cardHeight =
          234 + 100 * (djlTextScale(context).clamp(1.0, 2.5) - 1);
      final cardWidth = math.min(width * .77, 330.0);
      final routes = <({String from, String to, Offer offer})>[];
      for (final fare in source.fares) {
        final legs = offerSegments(fare.details).toList();
        if (legs.isEmpty) continue;
        final from = legs.first['origin'], to = legs.last['destination'];
        if (from is String && to is String) {
          routes.add((from: from, to: to, offer: fare));
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 4,
            children: [
              Semantics(
                header: true,
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: DjlType.titleScaleCap,
                  child: KeptText(
                    trCopy(context, 'Fly from Canada'),
                    plainWhenSafe: true,
                    style: t.geist(23, 760, trackingEm: -.025),
                  ),
                ),
              ),
              Text(trCopy(context, 'Test mode'), style: t.caption),
            ],
          ),
          const SizedBox(height: 6),
          if (routes.isNotEmpty)
            Text(
              trCopy(context, source.basis),
              style: t.geist(14, 460, color: t.secondary, height: 1.38),
            ),
          const SizedBox(height: 15),
          if (routes.isNotEmpty)
            SizedBox(
              height: cardHeight,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                primary: false,
                itemCount: routes.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) {
                  final r = routes[i];
                  final city = source.discovery == null
                      ? destinationName(r.to) ?? r.to
                      : source.discovery!.cityFor(r.to) ?? r.to;
                  final when = DateTime.tryParse(
                    '${r.offer.details['startDate']}',
                  );
                  final amount = money(r.offer.totalMinor, r.offer.currency);
                  return SizedBox(
                    width: cardWidth,
                    child: HomeCard(
                      photo: true,
                      onTap: () => onSelect(r.from, r.to),
                      semanticLabel: '$city, ${r.from} – ${r.to}, $amount',
                      child: DestinationPhoto(
                        code: r.to,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment:
                                          AlignmentDirectional.centerStart,
                                      child: when == null
                                          ? null
                                          : DecoratedBox(
                                              decoration: BoxDecoration(
                                                color: TravelPalette.surface,
                                                borderRadius:
                                                    BorderRadius.circular(24),
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 11,
                                                      vertical: 6,
                                                    ),
                                                child: Text(
                                                  DateFormat.MMMd(
                                                    locale,
                                                  ).format(when),
                                                  textAlign: TextAlign.center,
                                                  style: t.geist(13, 630),
                                                ),
                                              ),
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const CircleAvatar(
                                    radius: 17,
                                    backgroundColor: _yellow,
                                    child: TravelIcon(
                                      TravelIcons.open,
                                      color: TravelPalette.black,
                                      size: 19,
                                    ),
                                  ),
                                ],
                              ),
                              const Spacer(),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  trCopy(context, city),
                                  style: t.geist(
                                    30,
                                    750,
                                    color: TravelPalette.surface,
                                    trackingEm: -.03,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Expanded(
                                    child: FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: RouteText(
                                        keepUnitsTogether(
                                          '${r.from} → ${r.to}',
                                        ),
                                        style: t.geist(
                                          15,
                                          560,
                                          color: TravelPalette.surface,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    flex: 2,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerRight,
                                      child: Text(
                                        amount,
                                        style: t.geist(
                                          19,
                                          720,
                                          color: TravelPalette.surface,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            )
          else if (source.phase == BoardsPhase.loading)
            Skeleton(
              label: 'Loading fares',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FractionallySizedBox(
                    widthFactor: .89,
                    child: SkeletonBlock(height: 13),
                  ),
                  const SizedBox(height: 7),
                  const FractionallySizedBox(
                    widthFactor: .45,
                    child: SkeletonBlock(height: 13),
                  ),
                  const SizedBox(height: 6),
                  LayoutBuilder(
                    builder: (c, box) => Row(
                      children: [
                        SkeletonBlock(
                          width: math.min(cardWidth, box.maxWidth),
                          height: cardHeight,
                          radius: HomeCard.radius,
                        ),
                        if (box.maxWidth > cardWidth + 12) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: SkeletonBlock(
                              height: cardHeight,
                              radius: HomeCard.radius,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (source.phase == BoardsPhase.failed)
              TextButton.icon(
                onPressed: () => source.load(force: true),
                icon: const TravelIcon(TravelIcons.refresh),
                label: Text(trCopy(context, 'Retry')),
              ),
            FlightIdeas(onPick: (r) => onSelect(r.from, r.to)),
          ],
        ],
      );
    },
  );
}

class WeekendDrives extends StatefulWidget {
  const WeekendDrives({required this.today, required this.onChoose, super.key});
  final DateTime today;
  final void Function(String code, DateTime start, DateTime end) onChoose;
  @override
  State<WeekendDrives> createState() => _WeekendDrivesState();
}

class _WeekendDrivesState extends State<WeekendDrives> {
  int selected = 0;
  static const legacyDrives = [
    ('Calgary', 'Banff', 'YYC', 'banff'),
    ('Vancouver', 'Whistler', 'YVR', 'whistler'),
    ('Toronto', 'Muskoka', 'YYZ', 'muskoka'),
  ];
  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final api = AppScope.maybeOf(context)?.discovery;
    final remote = api?.home;
    if (api != null &&
        (remote == null ||
            remote.drives.isEmpty ||
            remote.defaults.weekends.isEmpty)) {
      return const SizedBox.shrink();
    }
    final drives = remote == null
        ? legacyDrives
        : [
            for (final d in remote.drives)
              (d.city, d.place, d.code, d.image.url),
          ];
    final first = addDays(
      widget.today,
      1 + (DateTime.friday - widget.today.weekday - 1) % 7,
    );
    final locale = Localizations.localeOf(context).toString();
    final weekends = remote == null
        ? [
            for (var i = 0; i < 4; i++)
              (addDays(first, i * 7), addDays(first, i * 7 + 2)),
          ]
        : [
            for (final w in remote.defaults.weekends)
              (DateTime.parse(w.start), DateTime.parse(w.end)),
          ];
    final active = selected.clamp(0, weekends.length - 1);
    final (start, end) = weekends[active];
    final scale = (MediaQuery.sizeOf(context).width / 426).clamp(.79, 1.14);
    final big = djlStacks(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: FitText.title(
                        'Weekend drives',
                        style: t.geist(23, 760, trackingEm: -.025),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  HomeMotion(
                    trigger: selected,
                    child: const TravelIcon(
                      TravelIcons.transmission,
                      size: 26,
                      color: DjlColor.ink,
                      strokeWidth: 1.65,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                trCopy(
                  context,
                  'Pick a weekend and a route to plan your rental.',
                ),
                style: t.geist(14.5, 460, color: t.secondary, height: 1.36),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, box) {
            final columns = big || box.maxWidth < 310 ? 2 : 4;
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (int i = 0; i < weekends.length; i++)
                  SizedBox(
                    width: (box.maxWidth - 8 * (columns - 1)) / columns,
                    child: _WeekendButton(
                      start: weekends[i].$1,
                      end: weekends[i].$2,
                      locale: locale,
                      selected: active == i,
                      onTap: () {
                        if (i == active) return;
                        TravelFeedback.selectionClick();
                        setState(() => selected = i);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        for (final (index, (city, place, code, photo)) in drives.indexed) ...[
          if (index > 0) SizedBox(height: HomeCard.gap * scale),
          HomeCard(
            semanticLabel:
                '${trCopy(context, city)} → ${trCopy(context, place)}, ${trCopy(context, "Pick-up and return")} $code, ${DateFormat.MMMd(locale).format(start)} – ${DateFormat.MMMd(locale).format(end)}',
            onTap: () => widget.onChoose(code, start, end),
            child: Padding(
              padding: EdgeInsets.all(HomeCard.inset * scale),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(13 * scale),
                    child: remote != null
                        ? SizedBox(
                            width: HomeCard.imageWidth * scale,
                            height: HomeCard.imageHeight * scale,
                            child: DiscoveryPhoto(
                              image: remote.drives[index].image,
                              small: true,
                            ),
                          )
                        : Image.asset(
                            'assets/images/destinations/$photo-160.webp',
                            width: HomeCard.imageWidth * scale,
                            height: HomeCard.imageHeight * scale,
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                          ),
                  ),
                  SizedBox(width: 16 * scale),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          runSpacing: 1,
                          children: [
                            Text(
                              trCopy(context, city),
                              style: t.geist(17.5, 690, trackingEm: -.02),
                            ),
                            const TravelIcon(
                              TravelIcons.routeArrow,
                              size: 16,
                              color: DjlColor.ink,
                              strokeWidth: 2,
                            ),
                            Text(
                              trCopy(context, place),
                              style: t.geist(17.5, 690, trackingEm: -.02),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            TravelIcon(
                              TravelIcons.car,
                              size: 17,
                              color: t.secondary,
                            ),
                            const SizedBox(width: 5),
                            Flexible(
                              child: KeptText(
                                '${trCopy(context, 'Pick-up and return')} · $code',
                                plainWhenSafe: true,
                                style: t.geist(
                                  13,
                                  480,
                                  color: t.secondary,
                                  height: 1.32,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (!big) ...[
                    const SizedBox(width: 6),
                    const CircleAvatar(
                      radius: 15,
                      backgroundColor: _yellow,
                      child: TravelIcon(
                        TravelIcons.open,
                        size: 17,
                        strokeWidth: 2,
                        color: DjlColor.ink,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _WeekendButton extends StatelessWidget {
  const _WeekendButton({
    required this.start,
    required this.end,
    required this.locale,
    required this.selected,
    required this.onTap,
  });
  final DateTime start, end;
  final String locale;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);

    final month = DateFormat.MMM(locale);
    final full = DateFormat.yMMMd(locale);
    final name = start.month == end.month
        ? month.format(start)
        : '${month.format(start)} / ${month.format(end)}';
    final radius = BorderRadius.circular(14);
    return Pressable(
      semanticLabel: '${full.format(start)} – ${full.format(end)}',
      selected: selected,
      borderRadius: radius,
      onTap: onTap,
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.state),
        curve: DjlMotion.ease,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: radius,
          color: selected ? DjlColor.ink : TravelPalette.surface,
          border: Border.all(
            color: selected ? DjlColor.ink : TravelPalette.mintBorder,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    const TravelIcon(
                      TravelIcons.calendar,
                      size: 14,
                      color: _yellow,
                    ),
                    const SizedBox(width: 5),
                  ],
                  Text(
                    name,
                    style: t.geist(
                      13,
                      580,
                      color: selected ? _yellow : t.secondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '${start.day} – ${end.day}',
                style: t.geist(
                  18,
                  700,
                  color: selected ? TravelPalette.surface : DjlColor.ink,
                  trackingEm: -.02,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
