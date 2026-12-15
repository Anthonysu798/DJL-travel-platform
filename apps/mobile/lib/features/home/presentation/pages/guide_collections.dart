part of 'explore_page.dart';

Widget _collectionTitle(BuildContext c, String title) => Semantics(
  header: true,
  child: Text(
    trCopy(c, title),
    style: DjlType.of(c).geist(31, 800, trackingEm: -.03, height: 1.17),
  ),
);

/// A partially visible next photograph makes the sideways gesture discoverable.
class _Weekends extends StatefulWidget {
  const _Weekends(this.owner, this.items, {super.key});
  final _ExplorePageState owner;
  final List<GuidePlace> items;
  @override
  State<_Weekends> createState() => _WeekendsState();
}

class _WeekendsState extends State<_Weekends> {
  late final pages = PageController(
    viewportFraction: widget.items.length == 1 ? 1 : .79,
    keepPage: false,
  );
  int active = 0;
  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void step(int delta) {
    final next = (active + delta) % widget.items.length;
    if (DjlMotion.reduced(context) || (active - next).abs() > 1) {
      pages.jumpToPage(next);
    } else {
      pages.animateToPage(
        next,
        duration: DjlMotion.fill,
        curve: DjlMotion.ease,
      );
    }
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final items = widget.items;
    final p = items[active];
    final large = MediaQuery.textScalerOf(c).scale(16) > 21;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: EdgeInsets.fromLTRB(
            18,
            _compactFeature(c) ? 16 : 23,
            12,
            12,
          ),
          child: Row(
            children: [
              Expanded(child: _collectionTitle(c, 'Two nights away')),
              if (items.length > 1) ...[
                if (!large) ...[
                  const SizedBox(width: 8),
                  Text(
                    '${active + 1} / ${items.length}',
                    style: t.geist(15, 590, tabular: true, color: t.secondary),
                  ),
                ],
                const SizedBox(width: 6),
                IconButton(
                  key: const ValueKey('weekend-next'),
                  tooltip: trCopy(c, 'Next destination'),
                  onPressed: () => step(1),
                  style: IconButton.styleFrom(
                    fixedSize: const Size.square(48),
                    backgroundColor: DjlColor.desk,
                  ),
                  icon: const TravelIcon(
                    TravelIcons.routeArrow,
                    size: 24,
                    strokeWidth: 1.9,
                  ),
                ),
              ],
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: LayoutBuilder(
            builder: (c, box) {
              return SizedBox(
                height: _weekendHeight(box.maxWidth),
                child: PageView.builder(
                  key: const ValueKey('weekend-pages'),
                  controller: pages,
                  padEnds: false,
                  allowImplicitScrolling: MediaQuery.accessibleNavigationOf(c),
                  itemCount: items.length,
                  onPageChanged: (i) {
                    if (i != active) {
                      TravelFeedback.selectionClick();
                      setState(() => active = i);
                    }
                  },
                  itemBuilder: (c, i) {
                    final place = items[i];
                    final tag = 'weekend-${place.id}';
                    return Padding(
                      padding: EdgeInsets.only(
                        right: items.length == 1 ? 0 : 12,
                      ),
                      child: AnimatedScale(
                        scale: active == i ? 1 : .95,
                        duration: DjlMotion.of(c, DjlMotion.state),
                        curve: DjlMotion.ease,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Pressable.card(
                              semanticLabel:
                                  '${trCopy(c, place.name)}, ${trCopy(c, place.country)}. ${trCopy(c, place.idea)}',
                              semanticHint: active == i
                                  ? 'See trip idea'
                                  : 'Preview trip',
                              onTap: () => active == i
                                  ? widget.owner.open(place, tag)
                                  : step(i - active),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(18),
                                child: AnimatedBuilder(
                                  animation: pages,
                                  child: _Photo(place, tag: tag),
                                  builder: (c, photo) {
                                    if (DjlMotion.reduced(c)) return photo!;
                                    final delta =
                                        pages.hasClients &&
                                            pages.position.hasContentDimensions
                                        ? (pages.page! - i).clamp(-1.0, 1.0)
                                        : 0.0;
                                    return Transform.translate(
                                      offset: Offset(8 * delta, 0),
                                      child: Transform.scale(
                                        scale: 1.08,
                                        child: photo,
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                            if (active == i)
                              Positioned(
                                top: 8,
                                right: 8,
                                child: _Save(widget.owner, place),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 16, 0),
          child: Pressable.card(
            onTap: () => widget.owner.open(p, 'weekend-${p.id}'),
            semanticHint: 'See trip idea',
            child: SizeMotion(
              alignment: Alignment.topLeft,
              child: AnimatedSwitcher(
                duration: DjlMotion.of(c, DjlMotion.state),
                child: Column(
                  key: ValueKey(p.id),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 10,
                            children: [
                              Text(
                                trCopy(c, p.name),
                                style: t.geist(
                                  28,
                                  760,
                                  trackingEm: -.026,
                                  height: 1.2,
                                ),
                              ),
                              Text(
                                trCopy(c, p.country),
                                style: t.geist(17, 530, color: t.secondary),
                              ),
                            ],
                          ),
                        ),
                        const TravelIcon(
                          TravelIcons.open,
                          size: 24,
                          strokeWidth: 1.9,
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      trCopy(c, p.idea),
                      style: t.geist(18, 470, height: 1.38),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Give the stay length its own line so a country never splits the
/// number from the unit on a narrow phone.
class _LocationInfo extends StatelessWidget {
  const _LocationInfo(this.place);
  final GuidePlace place;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          trCopy(c, place.country),
          style: t.geist(16, 490, height: 1.3, color: t.secondary),
        ),
        const SizedBox(height: 5),
        Row(
          children: [
            const TravelIcon(
              TravelIcons.night,
              size: 16,
              strokeWidth: 1.9,
              color: DjlColor.ink,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                _length(c, place.nights),
                style: t.geist(15, 610, height: 1.25),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// A compact comparison list. Selecting another row opens its description
/// in place; tapping the current selection takes you into the itinerary.
class _Longer extends StatefulWidget {
  const _Longer(this.owner, this.items, {super.key});
  final _ExplorePageState owner;
  final List<GuidePlace> items;
  @override
  State<_Longer> createState() => _LongerState();
}

class _LongerState extends State<_Longer> {
  int selected = 0;
  @override
  Widget build(BuildContext c) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 32, 16, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 14),
          child: _collectionTitle(c, 'A little longer'),
        ),
        for (final (i, p) in widget.items.indexed) ...[
          if (i > 0)
            const Divider(height: 27, thickness: 1, color: DjlColor.hairline),
          _entry(c, p, i),
        ],
      ],
    ),
  );
  Widget _entry(BuildContext c, GuidePlace p, int i) {
    final t = DjlType.of(c);
    final active = i == selected;
    final tag = 'panorama-${p.id}';
    final large = MediaQuery.textScalerOf(c).scale(16) > 20;
    final small = MediaQuery.sizeOf(c).width < 360;
    void activate() {
      if (active) {
        widget.owner.open(p, tag);
        return;
      }
      TravelFeedback.selectionClick();
      setState(() => selected = i);
    }

    final title = Text(
      trCopy(c, p.name),
      style: t.geist(25, 730, height: 1.17, trackingEm: -.02),
    );
    final thumb = ClipRRect(
      borderRadius: BorderRadius.circular(13),
      child: AnimatedContainer(
        duration: DjlMotion.of(c, DjlMotion.state),
        curve: DjlMotion.ease,
        width: large
            ? double.infinity
            : small
            ? 82
            : 104,
        height: large
            ? 155
            : active
            ? 100
            : 90,
        child: _Photo(p, tag: tag, small: !large),
      ),
    );
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Flexible(child: title),
            if (!active) ...[
              const SizedBox(width: 6),
              const TravelIcon(
                TravelIcons.chevronDown,
                size: 18,
                strokeWidth: 2,
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        _LocationInfo(p),
      ],
    );
    final story = SizeMotion(
      alignment: Alignment.topLeft,
      child: !active
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      trCopy(c, p.idea),
                      style: t.geist(18, 470, height: 1.38),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const CircleAvatar(
                    radius: 22,
                    backgroundColor: TravelPalette.travelYellow,
                    child: TravelIcon(
                      TravelIcons.routeArrow,
                      size: 23,
                      strokeWidth: 2,
                      color: DjlColor.ink,
                    ),
                  ),
                ],
              ),
            ),
    );
    return Stack(
      children: [
        Pressable.card(
          key: ValueKey('long-${p.id}'),
          selected: active,
          onTap: activate,
          semanticHint: active ? 'See trip idea' : 'Preview trip',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (large) ...[
                thumb,
                const SizedBox(height: 10),
                labels,
              ] else
                Row(
                  children: [
                    thumb,
                    const SizedBox(width: 14),
                    Expanded(child: labels),
                    const SizedBox(width: 50),
                  ],
                ),
              story,
            ],
          ),
        ),
        Positioned(
          right: large ? 8 : 0,
          top: large
              ? 8
              : active
              ? 26
              : 21,
          child: _Save(widget.owner, p),
        ),
      ],
    );
  }
}
