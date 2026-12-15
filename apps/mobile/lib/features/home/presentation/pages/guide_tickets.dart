part of 'explore_page.dart';

class _FareCollection extends StatelessWidget {
  const _FareCollection(this.owner, this.pool, this.prices);
  final _ExplorePageState owner;
  final List<GuidePlace> pool;
  final Map<String, GuideFare> prices;
  Future<void> _preview(BuildContext c, GuidePlace p) async {
    final sample = prices[p.airport]!;
    final from = owner.filter.origin;
    TravelFeedback.selectionClick();
    final search = await _sheet<bool>(c, _FarePreview(owner, p, from, sample));
    if (search != true || !owner.mounted) return;
    final current = owner.fares(owner.filter)[p.airport];
    if (owner.filter.origin != from ||
        current?.date != sample.date ||
        current?.minor != sample.minor ||
        current?.currency != sample.currency) {
      owner.refused(owner.context);
      unawaited(owner.searches.fares.load(force: true));
      return;
    }
    TravelFeedback.lightImpact();
    owner.fly(owner.context, from, p.airport, sample.date);
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final rows = pool
        .where((p) => !p.gateway && prices.containsKey(p.airport))
        .toList();
    final source = owner.searches.fares;
    if (rows.isEmpty &&
        source.phase != BoardsPhase.loading &&
        source.phase != BoardsPhase.failed) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 32, 16, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: _collectionTitle(c, 'Sample flights')),
              const SizedBox(width: 10),
              const TravelIcon(
                TravelIcons.takeoff,
                size: 28,
                strokeWidth: 1.8,
                color: DjlColor.ink,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            trCopy(c, 'Test fares only. One way, one traveler in economy.'),
            style: t.geist(17, 480, height: 1.4, color: t.secondary),
          ),
          const SizedBox(height: 17),
          if (source.phase == BoardsPhase.loading && rows.isEmpty)
            Skeleton(
              label: 'Loading fares',
              child: Column(
                children: [
                  for (int i = 0; i < 2; i++)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: SkeletonBlock(height: 86, radius: 14),
                    ),
                ],
              ),
            ),
          if (source.phase == BoardsPhase.failed)
            TextButton(
              onPressed: () => source.load(force: true),
              child: Text(trCopy(c, 'Retry fares')),
            ),
          if (rows.isNotEmpty)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: ColoredBox(
                color: DjlColor.desk,
                child: Column(
                  children: [
                    for (final (i, p) in rows.indexed) ...[
                      if (i > 0)
                        const SizedBox(
                          height: 12,
                          width: double.infinity,
                          child: CustomPaint(painter: _Perforation()),
                        ),
                      _ticket(c, p),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ticket(BuildContext c, GuidePlace p) {
    final fare = prices[p.airport]!;
    final t = DjlType.of(c);
    final route = '${owner.filter.origin} → ${p.airport}';
    final stacked =
        MediaQuery.textScalerOf(c).scale(16) > 19 ||
        MediaQuery.sizeOf(c).width < 350;
    final price = Text(
      trCopy(c, _price(fare)),
      style: t.geist(20, 730, tabular: true, trackingEm: -.02),
    );
    final city = Text(
      trCopy(c, p.name),
      style: t.geist(23, 750, trackingEm: -.02),
    );
    final meta = t.geist(16, 530, color: t.secondary);
    return Pressable.card(
      key: ValueKey('fare-${p.airport}'),
      onTap: () => _preview(c, p),
      semanticHint: 'Preview flight',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(17, 14, 12, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (stacked) ...[
                    city,
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      children: [
                        RouteText(keepUnitsTogether(route), style: meta),
                        Text(_date(c, fare.date), style: meta),
                      ],
                    ),
                    const SizedBox(height: 6),
                    price,
                  ] else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Expanded(child: city),
                        const SizedBox(width: 8),
                        price,
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: RouteText(
                            keepUnitsTogether(route),
                            style: meta,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(_date(c, fare.date), style: meta),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 10),
            const TravelIcon(TravelIcons.next, size: 18, strokeWidth: 2),
          ],
        ),
      ),
    );
  }
}

class _Perforation extends CustomPainter {
  const _Perforation();
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paint = Paint()..color = DjlColor.paper;
    for (final x in [0.0, w]) {
      canvas.drawCircle(Offset(x, 6), 6, paint);
    }
    paint.color = DjlColor.control.withValues(alpha: .67);
    for (double x = 15; x < w - 16; x += 8) {
      canvas.drawLine(Offset(x, 6), Offset(x + 4, 6), paint);
    }
  }

  @override
  bool shouldRepaint(_Perforation old) => false;
}

class _FarePreview extends StatelessWidget {
  const _FarePreview(this.owner, this.place, this.from, this.fare);
  final _ExplorePageState owner;
  final GuidePlace place;
  final String from;
  final GuideFare fare;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: SizedBox(
              height: (MediaQuery.sizeOf(c).height * .23).clamp(126, 215),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _Photo(place),
                  Positioned(
                    left: 8,
                    top: 8,
                    child: IconButton.filled(
                      style: IconButton.styleFrom(
                        backgroundColor: DjlColor.paper,
                        foregroundColor: DjlColor.ink,
                      ),
                      tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                      onPressed: () => Navigator.pop(c),
                      icon: const TravelIcon(TravelIcons.close),
                    ),
                  ),
                  Positioned(right: 6, top: 4, child: _Save(owner, place)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            _date(c, fare.date),
            style: t.geist(15, 540, color: DjlColor.secondary),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _airport(c, from, gateways[from]!)),
              const CircleAvatar(
                radius: 20,
                backgroundColor: DjlColor.lemon,
                child: TravelIcon(
                  TravelIcons.flight,
                  color: DjlColor.ink,
                  size: 22,
                ),
              ),
              Expanded(
                child: _airport(c, place.airport, place.name, end: true),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const SizedBox(
            height: 12,
            child: CustomPaint(painter: _Perforation()),
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            children: [
              Text(trCopy(c, 'Test fare'), style: t.geist(16, 550)),
              Text(
                trCopy(c, _price(fare)),
                style: t.geist(22, 720, tabular: true),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            trCopy(c, 'Test fares only. One way, one traveler in economy.'),
            style: t.geist(14, 480, color: DjlColor.secondary),
          ),
          const SizedBox(height: 18),
          DjlPill(
            trCopy(c, 'Check flights'),
            key: const ValueKey('guide-fare-search'),
            expand: true,
            trailingIcon: TravelIcons.routeArrow,
            onPressed: () => Navigator.pop(c, true),
          ),
        ],
      ),
    );
  }

  Widget _airport(
    BuildContext c,
    String code,
    String city, {
    bool end = false,
  }) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          code,
          style: DjlType.of(c).geist(31, 790, trackingEm: -.03),
        ),
      ),
      Text(
        trCopy(c, city),
        textAlign: end ? TextAlign.end : TextAlign.start,
        style: DjlType.of(c).geist(14, 520),
      ),
    ],
  );
}
