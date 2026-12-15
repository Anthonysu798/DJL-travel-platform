part of 'explore_page.dart';

/// The two library actions stay in reach even at the bottom of the guide.
class _GuideBar extends StatelessWidget {
  const _GuideBar(this.owner);
  final _ExplorePageState owner;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    return SliverAppBar(
      automaticallyImplyLeading: false,
      backgroundColor: DjlColor.paper,
      surfaceTintColor: Colors.transparent,
      shadowColor: DjlColor.photoOutline,
      scrolledUnderElevation: 2,
      pinned: true,
      centerTitle: false,
      titleSpacing: 18,
      toolbarHeight: 64,
      title: Semantics(
        header: true,
        child: FitText.title(
          trCopy(c, 'Explore'),
          style: t.geist(42, 830, trackingEm: -.035),
        ),
      ),
      actions: [
        IconButton(
          key: const ValueKey('guide-search'),
          style: IconButton.styleFrom(fixedSize: const Size.square(50)),
          tooltip: trCopy(c, 'Search places'),
          onPressed: () => owner.library(saved: false),
          icon: const TravelIcon(
            TravelIcons.search,
            color: DjlColor.ink,
            size: 26,
            strokeWidth: 1.9,
          ),
        ),
        IconButton(
          key: const ValueKey('guide-saved'),
          style: IconButton.styleFrom(fixedSize: const Size.square(50)),
          tooltip: trCopy(c, 'Saved places'),
          onPressed: () => owner.library(saved: true),
          icon: _SavedCount(owner.saves.ids.length),
        ),
        const SizedBox(width: 9),
      ],
    );
  }
}

class _TripControls extends StatelessWidget {
  const _TripControls(this.owner);
  final _ExplorePageState owner;
  @override
  Widget build(BuildContext c) {
    final f = owner.filter;
    final filtered =
        f.region.isNotEmpty ||
        f.nights != null ||
        f.budget != null ||
        f.scope != 'Anywhere' ||
        f.mood != 'All';
    final city = trCopy(c, gateways[f.origin]!);
    final t = DjlType.of(c);
    final time = trCopy(c, f.window);
    final from = trCopy(c, 'From {city}').replaceFirst('{city}', city);
    final style = t.geist(16, 620, height: 1.25, trackingEm: -.01);
    return LayoutBuilder(
      builder: (c, box) {
        // Choose the layout from measured localized labels, including Bold Text.
        double fieldWidth(String value) {
          final painter = TextPainter(
            text: TextSpan(text: value, style: style),
            textDirection: Directionality.of(c),
            textScaler: MediaQuery.textScalerOf(c),
          )..layout();
          final width = painter.width.ceilToDouble() + 45;
          painter.dispose();
          return width;
        }

        final available = box.maxWidth - 63;
        final dateWidth = fieldWidth(time);
        final compact = fieldWidth(from) + dateWidth > available;
        final departure = compact ? city : from;
        final originWidth = fieldWidth(departure);
        final stack = originWidth + dateWidth > available;
        Widget field(String label, String section, TravelIconData icon) =>
            Pressable(
              key: ValueKey('guide-$section'),
              minSize: 50,
              semanticLabel: section == 'origin' ? from : time,
              onTap: () => owner.options(section),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: stack ? 14 : 6,
                  vertical: 10,
                ),
                child: Row(
                  mainAxisAlignment: stack
                      ? MainAxisAlignment.start
                      : MainAxisAlignment.center,
                  children: [
                    TravelIcon(
                      icon,
                      size: 21,
                      strokeWidth: 1.8,
                      color: DjlColor.ink,
                    ),
                    const SizedBox(width: 8),
                    Flexible(child: Text(label, style: style)),
                  ],
                ),
              ),
            );
        final start = field(departure, 'origin', TravelIcons.takeoff);
        final date = field(time, 'dates', TravelIcons.calendar);
        return Row(
          children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: DjlColor.desk,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: stack
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          start,
                          const Divider(height: 1, indent: 14, endIndent: 14),
                          date,
                        ],
                      )
                    : Row(
                        children: [
                          SizedBox(
                            width:
                                originWidth +
                                (available - dateWidth - originWidth) / 2,
                            child: start,
                          ),
                          Container(
                            width: 1,
                            height: 22,
                            color: DjlColor.control.withValues(alpha: .42),
                          ),
                          Expanded(child: date),
                        ],
                      ),
              ),
            ),
            const SizedBox(width: 10),
            IconButton(
              key: const ValueKey('guide-filters'),
              tooltip: trCopy(c, 'Travel filters'),
              onPressed: owner.options,
              style: IconButton.styleFrom(
                fixedSize: const Size.square(52),
                backgroundColor: filtered
                    ? TravelPalette.travelYellow
                    : DjlColor.ink,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              icon: TravelIcon(
                TravelIcons.filters,
                color: filtered ? DjlColor.ink : DjlColor.paper,
                size: 25,
                strokeWidth: 1.9,
              ),
            ),
          ],
        );
      },
    );
  }
}

Size _libraryPhotoSize(BuildContext context) =>
    Size(MediaQuery.sizeOf(context).width < 350 ? 60 : 82, 78);

class _LibraryLoading extends StatelessWidget {
  const _LibraryLoading();
  @override
  Widget build(BuildContext c) {
    final photo = _libraryPhotoSize(c);
    return SingleChildScrollView(
      key: const ValueKey('library-loading'),
      padding: const EdgeInsets.fromLTRB(16, 0, 10, 16),
      child: Skeleton(
        label: 'Loading destinations',
        child: Column(
          children: [
            for (int i = 0; i < 3; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  children: [
                    SkeletonBlock(
                      width: photo.width,
                      height: photo.height,
                      radius: 13,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: i.isEven ? .68 : .46,
                            child: const SkeletonBlock(height: 17),
                          ),
                          const SizedBox(height: 7),
                          const FractionallySizedBox(
                            widthFactor: .45,
                            child: SkeletonBlock(height: 12),
                          ),
                          const SizedBox(height: 7),
                          const FractionallySizedBox(
                            widthFactor: .6,
                            child: SkeletonBlock(height: 12),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(
                      width: 48,
                      child: Center(
                        child: SkeletonBlock(width: 36, height: 36, radius: 18),
                      ),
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

class _Library extends StatefulWidget {
  const _Library(this.owner, {required this.saved});
  final _ExplorePageState owner;
  final bool saved;
  @override
  State<_Library> createState() => _LibraryState();
}

class _LibraryState extends State<_Library> {
  final search = TextEditingController();
  final focus = FocusNode();
  GuidePlace? removed;
  int? generation;
  bool shortest = false;
  Timer? hide;
  @override
  void dispose() {
    hide?.cancel();
    search.dispose();
    focus.dispose();
    super.dispose();
  }

  void remember(GuidePlace p, int session) {
    if (!mounted ||
        session != widget.owner.widget.services.session.generation) {
      return;
    }
    hide?.cancel();
    setState(() {
      removed = p;
      generation = session;
    });
    hide = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => removed = null);
    });
  }

  String normalize(String s) => s
      .toLowerCase()
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[áàâä]'), 'a')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòôö]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .trim();
  bool matches(BuildContext c, GuidePlace p) {
    final q = normalize(search.text);
    if (q.isEmpty) return true;
    final terms = [
      p.region,
      p.name,
      p.country,
      p.airport,
      p.idea,
      p.plan,
      ...p.moods,
    ];
    final index = normalize(
      [...terms, for (final term in terms) trCopy(c, term)].join(' '),
    );
    return q.split(RegExp(r'\s+')).every(index.contains);
  }

  Widget _single(BuildContext c, GuidePlace p) {
    final t = DjlType.of(c);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 16),
      child: Stack(
        children: [
          Pressable.card(
            key: ValueKey('library-${p.id}'),
            semanticHint: 'See trip idea',
            onTap: () {
              focus.unfocus();
              widget.owner.open(p, null);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: SizedBox(
                    height: (MediaQuery.sizeOf(c).height * .24).clamp(
                      128.0,
                      210.0,
                    ),
                    child: _Photo(p),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(trCopy(c, p.name), style: t.title1),
                          Text(
                            '${trCopy(c, p.country)}  ·  ${p.airport}  ·  ${_length(c, p.nights)}',
                            style: t.geist(14, 500, color: DjlColor.secondary),
                          ),
                        ],
                      ),
                    ),
                    const CircleAvatar(
                      backgroundColor: DjlColor.lemon,
                      child: TravelIcon(
                        TravelIcons.routeArrow,
                        color: DjlColor.ink,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(trCopy(c, p.idea), style: t.body),
              ],
            ),
          ),
          Positioned(top: 6, right: 6, child: _Save(widget.owner, p)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final owner = widget.owner;
    final saved = widget.saved;
    return ListenableBuilder(
      listenable: owner.saves,
      builder: (c, _) {
        final ids = owner.saves.ids;
        final current = owner.widget.services.session.generation;
        final undo = removed;
        final rows = owner.catalog.items
            .where((p) => saved ? ids.contains(p.id) : matches(c, p))
            .toList();
        if (shortest) {
          rows.sort(
            (a, b) => a.nights.compareTo(b.nights) != 0
                ? a.nights.compareTo(b.nights)
                : a.name.compareTo(b.name),
          );
        }
        final keyboard = MediaQuery.viewInsetsOf(c).bottom > 0;
        final compact =
            MediaQuery.sizeOf(c).height - MediaQuery.viewInsetsOf(c).bottom <
            400;
        return ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(c).height * .86,
          ),
          child: Column(
            mainAxisSize: !saved && keyboard
                ? MainAxisSize.max
                : MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!compact || saved)
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 8, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: FitText.title(
                            trCopy(c, saved ? 'Saved places' : 'Search places'),
                            style: t.title1,
                          ),
                        ),
                      ),
                      if (saved && rows.isNotEmpty)
                        Image.asset(
                          'assets/images/home/passport.webp',
                          height: 67,
                          excludeFromSemantics: true,
                        ),
                      IconButton(
                        key: const ValueKey('library-close'),
                        onPressed: () => Navigator.pop(c),
                        tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                        icon: const TravelIcon(TravelIcons.close, size: 20),
                      ),
                    ],
                  ),
                ),
              if (!saved)
                Padding(
                  key: const ValueKey('library-search-field'),
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: search,
                          focusNode: focus,
                          autofocus: true,
                          textInputAction: TextInputAction.search,
                          autocorrect: false,
                          onChanged: (_) => setState(() {}),
                          onSubmitted: (_) {
                            if (rows.length == 1) {
                              focus.unfocus();
                              owner.open(rows.single, null);
                            }
                          },
                          decoration: InputDecoration(
                            hintText: trCopy(c, 'City, airport or activity'),
                            prefixIcon: const Center(
                              widthFactor: 1,
                              child: TravelIcon(TravelIcons.search, size: 19),
                            ),
                            suffixIcon: search.text.isEmpty
                                ? null
                                : IconButton(
                                    key: const ValueKey('library-clear'),
                                    tooltip: trCopy(c, 'Clear search'),
                                    icon: const TravelIcon(
                                      TravelIcons.excluded,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      search.clear();
                                      focus.requestFocus();
                                      setState(() {});
                                    },
                                  ),
                            filled: true,
                            fillColor: DjlColor.desk,
                            border: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide.none,
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                      if (compact)
                        IconButton(
                          key: const ValueKey('library-close'),
                          onPressed: () => Navigator.pop(c),
                          tooltip: MaterialLocalizations.of(
                            c,
                          ).closeButtonTooltip,
                          icon: const TravelIcon(TravelIcons.close, size: 19),
                        ),
                    ],
                  ),
                ),
              if (saved && rows.length > 1)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Pressable(
                      selected: shortest,
                      onTap: () {
                        TravelFeedback.selectionClick();
                        setState(() => shortest = !shortest);
                      },
                      child: AnimatedContainer(
                        duration: DjlMotion.of(c, DjlMotion.state),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: shortest ? DjlColor.lemon : DjlColor.desk,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TravelIcon(
                              shortest ? TravelIcons.check : TravelIcons.sort,
                              size: 18,
                            ),
                            const SizedBox(width: 7),
                            Flexible(
                              child: Text(
                                trCopy(c, 'Shortest trips first'),
                                style: t.geist(16, 600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              Flexible(
                fit: !saved && keyboard ? FlexFit.tight : FlexFit.loose,
                child: rows.isEmpty && owner.catalog.loading
                    ? const _LibraryLoading()
                    : rows.isEmpty && owner.catalog.failed
                    ? SingleChildScrollView(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(18, 8, 18, 20),
                          child: Column(
                            children: [
                              Text(
                                trCopy(c, 'Could not refresh places'),
                                textAlign: TextAlign.center,
                                style: t.title2,
                              ),
                              const SizedBox(height: 12),
                              DjlPill(
                                'Retry',
                                key: const ValueKey('library-retry'),
                                onPressed: () =>
                                    owner.catalog.load(force: true),
                              ),
                            ],
                          ),
                        ),
                      )
                    : rows.isEmpty
                    ? SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
                        child: Column(
                          children: [
                            if (!keyboard)
                              Image.asset(
                                saved
                                    ? 'assets/images/home/passport.webp'
                                    : 'assets/images/home/profile-globe.webp',
                                height: 96,
                                excludeFromSemantics: true,
                              ),
                            const SizedBox(height: 12),
                            Text(
                              trCopy(
                                c,
                                saved
                                    ? 'No saved places yet'
                                    : 'No places found',
                              ),
                              style: t.title2,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              trCopy(
                                c,
                                saved
                                    ? 'Tap a heart to keep a place here.'
                                    : 'Try a city, airport code or travel mood.',
                              ),
                              textAlign: TextAlign.center,
                              style: t.body,
                            ),
                          ],
                        ),
                      )
                    : rows.length == 1 && !keyboard && !saved
                    ? _single(c, rows.single)
                    : ListView.builder(
                        shrinkWrap: saved || !keyboard,
                        key: ValueKey((search.text, shortest)),
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 0, 10, 16),
                        itemCount: rows.length,
                        itemBuilder: (c, i) {
                          final p = rows[i];
                          return Padding(
                            key: ValueKey(p.id),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Pressable.card(
                                    key: ValueKey('library-${p.id}'),
                                    onTap: () {
                                      focus.unfocus();
                                      owner.open(p, null);
                                    },
                                    semanticHint: 'See trip idea',
                                    child: Row(
                                      children: [
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            13,
                                          ),
                                          child: SizedBox.fromSize(
                                            size: _libraryPhotoSize(c),
                                            child: _Photo(p, small: true),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                trCopy(c, p.name),
                                                style: t.geist(
                                                  17,
                                                  690,
                                                  trackingEm: -.02,
                                                ),
                                              ),
                                              Text(
                                                trCopy(c, p.country),
                                                style: t.geist(
                                                  15,
                                                  480,
                                                  color: DjlColor.secondary,
                                                ),
                                              ),
                                              const SizedBox(height: 3),
                                              Text(
                                                '${p.airport}  ·  ${_length(c, p.nights)}',
                                                style: t.geist(15, 580),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                _Save(
                                  owner,
                                  p,
                                  onRemoved: saved
                                      ? () => remember(p, current)
                                      : null,
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (undo != null &&
                  generation == current &&
                  !ids.contains(undo.id))
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          trCopy(
                            c,
                            'Removed {place}',
                          ).replaceFirst('{place}', trCopy(c, undo.name)),
                          style: t.body,
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          hide?.cancel();
                          setState(() => removed = null);
                          TravelFeedback.lightImpact();
                          if (current ==
                                  owner.widget.services.session.generation &&
                              !owner.saves.ids.contains(undo.id)) {
                            final ok = await owner.saves.toggle(undo.id);
                            if (!ok && c.mounted) owner.refused(c);
                          }
                        },
                        child: Text(trCopy(c, 'Undo')),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
