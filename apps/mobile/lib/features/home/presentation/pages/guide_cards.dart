part of 'explore_page.dart';

String _length(BuildContext c, int nights) =>
    trCopy(c, '{n} nights').replaceFirst('{n}', '$nights');
String _price(GuideFare fare) =>
    '${fare.currency} ${(fare.minor / 100).toStringAsFixed(2)}';
String _date(BuildContext c, DateTime day) =>
    MaterialLocalizations.of(c).formatMediumDate(day);

class _Photo extends StatelessWidget {
  const _Photo(this.place, {this.tag, this.small = false});
  final bool small;
  final GuidePlace place;
  final String? tag;
  @override
  Widget build(BuildContext c) {
    final url = small ? place.thumb : place.url;
    // Reuse stable decoded sizes across a collection, even while a card
    // expands. Preserve the full source for tall cover crops and panoramas.
    final full = tag?.startsWith('feature-') == true || place.id == 'montreal';
    final image = Image(
      image: url == null
          ? ResizeImage.resizeIfNeeded(
              small
                  ? 320
                  : full
                  ? null
                  : 960,
              null,
              AssetImage(place.photo),
            )
          : ResizeImage(NetworkImage(url), width: small ? 320 : 960),
      filterQuality: FilterQuality.low,
      fit: BoxFit.cover,
      width: double.infinity,
      height: double.infinity,
      excludeFromSemantics: true,
      errorBuilder: (_, e, s) => const ColoredBox(
        color: DjlColor.inkRaised,
        child: Center(
          child: TravelIcon(TravelIcons.photoMissing, color: DjlColor.paper),
        ),
      ),
      frameBuilder: photoFrame,
    );
    return tag == null || DjlMotion.reduced(c)
        ? image
        : Hero(tag: tag!, child: image);
  }
}

/// Cut the ends of the Surprise action like the fare coupons further down.
class _CouponClip extends CustomClipper<Path> {
  const _CouponClip();
  @override
  Path getClip(Size size) {
    final paper = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(9)),
      );
    final ends = Path();
    for (final x in [0.0, size.width]) {
      ends.addOval(
        Rect.fromCircle(center: Offset(x, size.height / 2), radius: 4),
      );
    }
    return Path.combine(PathOperation.difference, paper, ends);
  }

  @override
  bool shouldReclip(_CouponClip oldClipper) => false;
}

class _SurpriseTicket extends StatelessWidget {
  const _SurpriseTicket(this.owner);
  final _ExplorePageState owner;
  @override
  Widget build(BuildContext c) => Pressable(
    key: const ValueKey('guide-surprise'),
    minSize: 48,
    semanticLabel: 'Surprise me',
    onTap: owner.surprise,
    child: ClipPath(
      clipper: const _CouponClip(),
      child: ColoredBox(
        color: TravelPalette.travelYellow,
        child: Padding(
          padding: EdgeInsets.symmetric(
            vertical: _compactFeature(c) ? 6 : 10,
            horizontal: _compactFeature(c) ? 10 : 15,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const TravelIcon(
                TravelIcons.surprise,
                size: 21,
                strokeWidth: 1.8,
                color: DjlColor.ink,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  trCopy(c, 'Surprise me'),
                  style: DjlType.of(c).geist(16, 740, height: 1.2),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Showcase extends StatefulWidget {
  const _Showcase(this.owner, this.items, {super.key});
  final _ExplorePageState owner;
  final List<GuidePlace> items;
  @override
  State<_Showcase> createState() => _ShowcaseState();
}

class _ShowcaseState extends State<_Showcase> {
  final pages = PageController(keepPage: false);
  int active = 0;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void jump(int index) {
    if (index == active) {
      final p = widget.items[index];
      widget.owner.open(p, 'feature-${p.id}');
    } else if (DjlMotion.reduced(context)) {
      pages.jumpToPage(index);
    } else {
      pages.animateToPage(
        index,
        duration: DjlMotion.fill,
        curve: DjlMotion.ease,
      );
    }
  }

  Widget pager(BuildContext c) => Row(
    children: [
      for (final (i, item) in widget.items.indexed)
        Expanded(
          child: Pressable(
            key: ValueKey('feature-jump-$i'),
            minSize: 48,
            selected: active == i,
            semanticLabel: trCopy(c, item.name),
            onTap: () => jump(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: AnimatedContainer(
                duration: DjlMotion.of(c, DjlMotion.fast),
                height: 4,
                decoration: BoxDecoration(
                  color: active == i
                      ? TravelPalette.travelYellow
                      : DjlColor.paper.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ),
    ],
  );

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final large = MediaQuery.textScalerOf(c).scale(16) > 20;
    final compact = _compactFeature(c);
    final selected = widget.items[active];
    final multiple = widget.items.length > 1;
    String meta(GuidePlace p) =>
        '${trCopy(c, p.country)}  ·  ${_length(c, p.nights)}';
    bool longTitle(GuidePlace place) =>
        trCopy(c, place.name).runes.length > 17 &&
        MediaQuery.sizeOf(c).width < 480;
    final width = MediaQuery.sizeOf(c).width;
    final titleSize = compact ? (width < 350 ? 36.0 : 44.0) : 60.0;
    final metaStyle = t.geist(
      compact ? 16 : 17,
      590,
      height: 1.25,
      color: DjlColor.paper,
    );
    // Longer translations must not wrap upward into the Surprise action.
    bool belowPhoto(GuidePlace place) {
      if (large || longTitle(place) || meta(place).length > 28) return true;
      if (!compact) return false;
      final label = TextPainter(
        text: TextSpan(text: meta(place), style: metaStyle),
        textDirection: Directionality.of(c),
        textScaler: MediaQuery.textScalerOf(c),
      )..layout();
      // Outer gutters, title insets, arrow and its gap.
      final wraps = label.width > width - 32 - 34 - 34 - 8;
      label.dispose();
      return wraps;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _featureHeight(c),
          child: PageView.builder(
            key: const ValueKey('guide-pages'),
            controller: pages,
            allowImplicitScrolling: MediaQuery.accessibleNavigationOf(c),
            itemCount: widget.items.length,
            onPageChanged: (i) {
              setState(() => active = i);
              TravelFeedback.selectionClick();
            },
            itemBuilder: (c, i) {
              final p = widget.items[i];
              final tag = 'feature-${p.id}';
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Pressable.card(
                        semanticLabel:
                            '${trCopy(c, p.name)}, ${meta(p)}. ${trCopy(c, p.idea)}',
                        semanticHint: 'See trip idea',
                        onTap: () => widget.owner.open(p, tag),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            AnimatedBuilder(
                              animation: pages,
                              child: _Photo(p, tag: tag),
                              builder: (c, child) {
                                if (DjlMotion.reduced(c)) return child!;
                                final offset =
                                    pages.hasClients &&
                                        pages.position.hasContentDimensions
                                    ? (pages.page! - i).clamp(-1.0, 1.0)
                                    : 0;
                                return Transform.scale(
                                  scale: 1.05,
                                  child: Transform.translate(
                                    offset: Offset(offset * 6, 0),
                                    child: child,
                                  ),
                                );
                              },
                            ),
                            _PhotoShade(compact: compact),
                            Positioned(
                              left: 18,
                              right: 16,
                              bottom: multiple ? 48 : 18,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        if (!longTitle(p))
                                          FittedBox(
                                            fit: BoxFit.scaleDown,
                                            alignment: Alignment.centerLeft,
                                            child: Text(
                                              trCopy(c, p.name),
                                              style: t.geist(
                                                titleSize,
                                                810,
                                                height: 1.04,
                                                color: DjlColor.paper,
                                                trackingEm: -.03,
                                              ),
                                            ),
                                          ),
                                        if (!belowPhoto(p)) ...[
                                          SizedBox(height: compact ? 3 : 5),
                                          Text(meta(p), style: metaStyle),
                                        ],
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const TravelIcon(
                                    TravelIcons.open,
                                    size: 34,
                                    color: DjlColor.paper,
                                    strokeWidth: 2,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: compact ? 4 : 10,
                        left: compact ? 10 : 13,
                        right: compact ? 6 : 10,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            if (!large)
                              Flexible(child: _SurpriseTicket(widget.owner))
                            else
                              const Spacer(),
                            const SizedBox(width: 10),
                            _Save(widget.owner, p),
                          ],
                        ),
                      ),
                      if (multiple)
                        Positioned(
                          bottom: 0,
                          left: 15,
                          right: 15,
                          child: pager(c),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (large)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: _SurpriseTicket(widget.owner),
            ),
          ),
        ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => jump(active),
            child: Padding(
              padding: EdgeInsets.fromLTRB(18, compact ? 8 : 11, 18, 0),
              child: SizeMotion(
                alignment: Alignment.topLeft,
                child: AnimatedSwitcher(
                  duration: DjlMotion.of(c, DjlMotion.state),
                  child: Column(
                    key: ValueKey(selected.id),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (longTitle(selected))
                        Text(
                          trCopy(c, selected.name),
                          style: t.geist(32, 780, height: 1.15),
                        ),
                      if (belowPhoto(selected)) ...[
                        KeptText(
                          meta(selected),
                          plainWhenSafe: true,
                          style: t.geist(17, 660),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        trCopy(c, selected.idea),
                        style: t.geist(18, 470, height: 1.38),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A common contrast floor for the white titles in both photo collections.
class _PhotoShade extends StatelessWidget {
  const _PhotoShade({required this.compact});
  final bool compact;
  @override
  Widget build(BuildContext c) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: compact ? const [0, .12, .52, 1] : const [0, .26, .67, 1],
        colors: [
          TravelPalette.black.withAlpha(0x10),
          Colors.transparent,
          TravelPalette.black.withAlpha(0x99),
          TravelPalette.black.withAlpha(0xe6),
        ],
      ),
    ),
  );
}

const _categoryIcons = <TravelIconData>[
  TravelIcons.language,
  TravelIcons.mountains,
  TravelIcons.city,
  TravelIcons.coast,
  TravelIcons.camper,
];

class _MoodStrip extends StatelessWidget {
  const _MoodStrip(this.owner);
  final _ExplorePageState owner;
  @override
  Widget build(BuildContext c) => LayoutBuilder(
    builder: (context, box) {
      final t = DjlType.of(c);
      return Padding(
        padding: const EdgeInsets.only(top: 7, bottom: 15),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          primary: false,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: box.maxWidth - 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                for (final (i, label) in moods.indexed)
                  Builder(
                    builder: (c) {
                      final active = owner.filter.mood == label;
                      return Pressable(
                        key: ValueKey('mood-$i'),
                        selected: active,
                        minSize: 48,
                        semanticLabel: label,
                        onTap: () {
                          owner.apply(owner.filter.copy()..mood = label);
                          Scrollable.of(c).position.ensureVisible(
                            c.findRenderObject()!,
                            alignment: .5,
                            duration: DjlMotion.of(c, DjlMotion.state),
                          );
                        },
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal:
                                MediaQuery.textScalerOf(c).scale(16) > 18
                                ? 12
                                : box.maxWidth < 360
                                ? 3.5
                                : 5,
                          ),
                          child: Column(
                            children: [
                              SizedBox(
                                width: 40,
                                height: 37,
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    Positioned(
                                      top: 3,
                                      right: 3,
                                      child: AnimatedScale(
                                        duration: DjlMotion.of(
                                          c,
                                          DjlMotion.state,
                                        ),
                                        curve: DjlMotion.ease,
                                        scale: active ? 1 : 0,
                                        child: const DecoratedBox(
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: TravelPalette.travelYellow,
                                          ),
                                          child: SizedBox.square(dimension: 26),
                                        ),
                                      ),
                                    ),
                                    TravelIcon(
                                      _categoryIcons[i],
                                      color: DjlColor.ink,
                                      size: 29,
                                      strokeWidth: active ? 2 : 1.6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                trCopy(c, label),
                                style: t.geist(
                                  15,
                                  active ? 750 : 550,
                                  height: 1.28,
                                ),
                              ),
                              const SizedBox(height: 6),
                              AnimatedContainer(
                                duration: DjlMotion.of(c, DjlMotion.state),
                                width: active ? 24 : 0,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: DjlColor.ink,
                                  borderRadius: BorderRadius.circular(4),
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
          ),
        ),
      );
    },
  );
}

class _EmptyGuide extends StatelessWidget {
  const _EmptyGuide(this.owner, this.unavailable);
  final _ExplorePageState owner;
  final bool unavailable;
  @override
  Widget build(BuildContext c) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 34, 24, 16),
      child: Column(
        children: [
          Image.asset(
            'assets/images/home/profile-globe.webp',
            cacheWidth: 160,
            filterQuality: FilterQuality.low,
            height: 108,
            excludeFromSemantics: true,
          ),
          const SizedBox(height: 14),
          Text(
            trCopy(c, unavailable ? 'No sample fares' : 'No matching places'),
            style: DjlType.of(c).title1,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            trCopy(
              c,
              unavailable
                  ? 'Remove the fare limit to browse all destinations.'
                  : 'Try a different mood or a longer trip.',
            ),
            textAlign: TextAlign.center,
            style: DjlType.of(c).body,
          ),
          const SizedBox(height: 20),
          DjlPill(
            trCopy(c, 'Reset filters'),
            expand: true,
            onPressed: () => owner.apply(owner.filter.copy()..reset()),
          ),
          if (unavailable)
            TextButton(
              onPressed: () => owner.searches.fares.load(force: true),
              child: Text(trCopy(c, 'Retry fares')),
            ),
        ],
      ),
    );
  }
}
