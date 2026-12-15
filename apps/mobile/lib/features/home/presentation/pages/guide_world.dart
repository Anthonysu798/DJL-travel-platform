part of 'explore_page.dart';

bool _compactFeature(BuildContext c) {
  final size = MediaQuery.sizeOf(c);
  return size.height >= size.width && (size.width <= 375 || size.height <= 740);
}

double _featureHeight(BuildContext c) {
  final media = MediaQuery.of(c);
  if (_compactFeature(c)) {
    // A wide crop on small phones, with space for the ticket, title and
    // the full pager targets when the system text size increases.
    final photo = ((media.size.width - 32) * .49).clamp(152.0, 190.0);
    final extra = math.max(0.0, media.textScaler.scale(16) - 16);
    return math.max(photo, 152 + extra * 3.5);
  }
  final portrait = media.size.height >= media.size.width;
  final base = math.min(
    media.size.width * .78,
    media.size.height * (media.size.height < 720 ? .36 : .39),
  );
  return base.clamp(
    media.textScaler.scale(16) > 20
        ? 270.0
        : portrait
        ? 228.0
        : 212.0,
    408.0,
  );
}

double _weekendHeight(double width) => (width * .56).clamp(158.0, 296.0);

class _GuideLoading extends StatelessWidget {
  const _GuideLoading();

  @override
  Widget build(BuildContext c) {
    final compact = _compactFeature(c);
    final large = MediaQuery.textScalerOf(c).scale(16) > 20;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SkeletonGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              key: const ValueKey('guide-loading'),
              height: _featureHeight(c),
              padding: EdgeInsets.fromLTRB(
                17,
                compact ? 8 : 14,
                17,
                compact ? 14 : 22,
              ),
              decoration: BoxDecoration(
                color: DjlColor.desk,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Skeleton(
                label: 'Loading destinations',
                ground: DjlColor.desk,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        if (!large)
                          const SkeletonBlock(
                            width: 140,
                            height: 41,
                            radius: 9,
                          ),
                        const Spacer(),
                        const SkeletonBlock(width: 42, height: 42, radius: 21),
                      ],
                    ),
                    const Spacer(),
                    FractionallySizedBox(
                      widthFactor: .56,
                      child: SkeletonBlock(height: compact ? 29 : 38),
                    ),
                    if (!large) ...[
                      const SizedBox(height: 10),
                      const SkeletonBlock(width: 136, height: 15),
                    ],
                    const SizedBox(height: 22),
                    const SkeletonBlock(height: 4),
                  ],
                ),
              ),
            ),
            Skeleton(
              child: Padding(
                padding: const EdgeInsets.only(top: 13),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (large) ...[
                      const SkeletonBlock(width: 190, height: 50, radius: 10),
                      const SizedBox(height: 14),
                      const SkeletonBlock(width: 175, height: 22),
                      const SizedBox(height: 10),
                    ],
                    for (final factor in [.93, .44])
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: FractionallySizedBox(
                          widthFactor: factor,
                          child: SkeletonBlock(
                            height: MediaQuery.textScalerOf(c).scale(15),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CollectionLoading extends StatelessWidget {
  const _CollectionLoading();
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, _compactFeature(context) ? 16 : 23, 16, 0),
    child: Skeleton(
      child: LayoutBuilder(
        builder: (c, box) {
          final height = _weekendHeight(box.maxWidth);
          return Column(
            children: [
              const SizedBox(
                height: 48,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SkeletonBlock(width: 156, height: 21),
                    SkeletonBlock(width: 40, height: 40, radius: 20),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  SkeletonBlock(
                    width: box.maxWidth * .79 - 12,
                    height: height,
                    radius: 19,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: SkeletonBlock(height: height * .94, radius: 19),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    ),
  );
}

List<Widget> _worldSlivers(
  _ExplorePageState owner,
  BuildContext c,
  List<GuidePlace> items,
) {
  final t = DjlType.of(c);
  final narrow = MediaQuery.textScalerOf(c).scale(16) > 20;
  final sections = <String, List<GuidePlace>>{};
  for (final p in items) {
    (sections[p.region] ??= []).add(p);
  }
  return [
    for (final entry in sections.entries) ...[
      const SliverToBoxAdapter(
        child: Divider(
          indent: 16,
          endIndent: 16,
          height: 16,
          color: DjlColor.hairline,
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 20, 16, 16),
          child: _collectionTitle(c, entry.key),
        ),
      ),
      SliverList.builder(
        itemCount: entry.value.length,
        itemBuilder: (context, i) {
          final p = entry.value[i];
          final tag = 'world-${p.id}';
          final full = i == 0 || narrow;
          final photo = ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              height: full
                  ? (MediaQuery.sizeOf(c).width * .50).clamp(163.0, 300.0)
                  : 96,
              width: full ? double.infinity : 112,
              child: _Photo(p, tag: tag, small: !full),
            ),
          );
          final story = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                trCopy(c, p.name),
                style: t.geist(full ? 27 : 23, 730, trackingEm: -.025),
              ),
              const SizedBox(height: 4),
              if (full)
                Text(
                  '${trCopy(c, p.country)} · ${_length(c, p.nights)}',
                  style: t.geist(16, 520, color: t.secondary),
                )
              else
                _LocationInfo(p),
              if (full) ...[
                const SizedBox(height: 6),
                Text(trCopy(c, p.idea), style: t.geist(18, 470, height: 1.4)),
              ],
            ],
          );
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Stack(
              children: [
                Pressable.card(
                  semanticHint: 'See trip idea',
                  onTap: () => owner.open(p, tag),
                  child: full
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [photo, const SizedBox(height: 9), story],
                        )
                      : Row(
                          children: [
                            photo,
                            const SizedBox(width: 12),
                            Expanded(child: story),
                            const SizedBox(width: 48),
                          ],
                        ),
                ),
                Positioned(
                  right: full ? 6 : 0,
                  top: full ? 6 : 25,
                  child: _Save(owner, p),
                ),
              ],
            ),
          );
        },
      ),
    ],
  ];
}

class _GuideCredits extends StatelessWidget {
  const _GuideCredits(this.place);
  final GuidePlace place;
  @override
  Widget build(BuildContext c) {
    final e = place.entry;
    if (e == null || e.source.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: ExpansionTile(
        title: Text(trCopy(c, 'About this guide'), style: DjlType.of(c).title2),
        children: [
          SelectableText(
            [
              trCopy(c, 'Editorial guide'),
              '${trCopy(c, e.region)} · ${e.updated}',
              e.credit,
              e.source,
              '${e.license} · WebP',
              if (e.terms.isNotEmpty) e.terms,
            ].join('\n'),
            style: DjlType.of(c).caption,
          ),
        ],
      ),
    );
  }
}
