part of 'explore_page.dart';

class _TripActions extends StatelessWidget {
  const _TripActions({required this.detail});
  final _DetailState detail;
  @override
  Widget build(BuildContext c) {
    final owner = detail.owner;
    final services = owner.widget.services;
    final p = detail.p;
    final origin = owner.filter.origin;
    final canFly =
        origin != p.airport &&
        [
          origin,
          p.airport,
        ].every((code) => services.flights.airports.any((a) => a.code == code));
    final canDrive = providerSandbox
        ? rentalLocation(p.airport) != null
        : services.cars.counters.any((a) => a.code == p.airport);
    const stays = staysEnabled;
    final t = DjlType.of(c);
    final large =
        MediaQuery.textScalerOf(c).scale(16) > 20 ||
        (MediaQuery.textScalerOf(c).scale(16) > 17 &&
            trCopy(c, 'Stays').length > 9);
    final actions = [
      if (canFly)
        _TripAction(
          key: const ValueKey('place-flight'),
          index: 0,
          title: trCopy(c, 'Flights'),
          detail: '$origin → ${p.airport}',
          onTap: () => owner.fly(c, origin, p.airport, detail.start),
          large: large,
        ),
      if (stays)
        _TripAction(
          key: const ValueKey('place-stay'),
          index: 1,
          title: trCopy(c, 'Stays'),
          detail: _length(c, detail.nights),
          onTap: () => owner.stay(c, p.name, detail.start, detail.end, 1),
          large: large,
        ),
      if (canDrive)
        _TripAction(
          key: const ValueKey('place-car'),
          index: 2,
          title: trCopy(c, 'Cars'),
          detail: p.airport,
          onTap: () => owner.drive(c, p.airport, detail.start, detail.end),
          large: large,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (large || actions.length == 1)
          Column(children: actions)
        else
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [for (final action in actions) Expanded(child: action)],
          ),
        const SizedBox(height: 15),
        if (canFly)
          ListenableBuilder(
            listenable: owner.searches.fares,
            builder: (c, _) {
              final fare = detail.fare;
              return Text(
                [
                  trCopy(c, 'One way · 1 traveler'),
                  if (fare != null && fare.date == detail.start)
                    '${trCopy(c, "Test fare")} · ${_price(fare)}',
                ].join('   '),
                textAlign: TextAlign.center,
                style: t.geist(13, 550, color: DjlColor.secondary),
              );
            },
          ),
        if (canFly && p.gateway)
          Padding(
            padding: const EdgeInsets.only(top: 7),
            child: Text(
              trCopy(c, 'Airport transfer or onward travel required.'),
              textAlign: TextAlign.center,
              style: t.geist(14, 500),
            ),
          ),
        if (!canFly && origin != p.airport)
          Text(trCopy(c, 'Flight search unavailable for this route.')),
        if (!stays)
          Text(trCopy(c, 'Stay search is unavailable in this build.')),
        const SizedBox(height: 12),
        Text(
          trCopy(
            c,
            'Test inventory only. Prices and availability are checked when you search.',
          ),
          textAlign: TextAlign.center,
          style: t.geist(13, 470, height: 1.38, color: DjlColor.secondary),
        ),
      ],
    );
  }
}

class _TripAction extends StatelessWidget {
  const _TripAction({
    required this.index,
    required this.title,
    required this.detail,
    required this.onTap,
    required this.large,
    super.key,
  });
  final int index;
  final String title, detail;
  final bool large;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final art = TweenAnimationBuilder<double>(
      duration: DjlMotion.of(c, Duration(milliseconds: 330 + index * 65)),
      curve: DjlMotion.ease,
      tween: Tween(begin: DjlMotion.reduced(c) ? 1.0 : 0.0, end: 1),
      builder: (_, v, child) => Transform.translate(
        offset: Offset((index - 1) * 14 * (1 - v), 12 * (1 - v)),
        child: Transform.scale(scale: .86 + .14 * v, child: child),
      ),
      child: SizedBox.square(
        dimension: 64,
        child: ClipRect(
          child: OverflowBox(
            minWidth: 192,
            maxWidth: 192,
            maxHeight: 64,
            minHeight: 64,
            alignment: Alignment(index - 1.0, 0),
            child: Image.asset(
              'assets/images/home/trip-actions.webp',
              fit: BoxFit.fill,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
    final labels = Column(
      crossAxisAlignment: large
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.center,
      children: [
        if (large)
          Text(title, style: t.geist(16, 680, trackingEm: -.02))
        else
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: t.geist(16, 680, trackingEm: -.02)),
                const SizedBox(width: 3),
                const TravelIcon(
                  TravelIcons.next,
                  size: 13,
                  color: DjlColor.secondary,
                ),
              ],
            ),
          ),
        const SizedBox(height: 3),
        if (index == 0)
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  detail.split(' → ').first,
                  style: t.geist(13, 510, color: DjlColor.secondary),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4),
                  child: TravelIcon(
                    TravelIcons.routeArrow,
                    color: DjlColor.secondary,
                    size: 14,
                  ),
                ),
                Text(
                  detail.split(' → ').last,
                  style: t.geist(13, 510, color: DjlColor.secondary),
                ),
              ],
            ),
          )
        else
          Text(detail, style: t.geist(13, 510, color: DjlColor.secondary)),
      ],
    );
    return Pressable(
      semanticLabel: '$title, $detail',
      onTap: () {
        TravelFeedback.lightImpact();
        onTap();
      },
      borderRadius: BorderRadius.circular(14),
      child: large
          ? Row(
              children: [
                art,
                const SizedBox(width: 14),
                Expanded(child: labels),
                const TravelIcon(TravelIcons.next),
              ],
            )
          : Column(children: [art, const SizedBox(height: 3), labels]),
    );
  }
}
