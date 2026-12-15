part of 'explore_page.dart';

Future<T?> _sheet<T>(BuildContext c, Widget content) {
  FocusScope.of(c).unfocus();
  return showModalBottomSheet<T>(
    context: travelNavigator(c).context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    elevation: 0,
    backgroundColor: Colors.transparent,
    barrierColor: TravelPalette.modalScrim,
    sheetAnimationStyle: DjlMotion.reduced(c)
        ? AnimationStyle.noAnimation
        : AnimationStyle(
            duration: DjlMotion.enter,
            reverseDuration: DjlMotion.status,
          ),
    builder: (ctx) => SafeArea(
      top: false,
      minimum: const EdgeInsets.all(10),
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
        child: Material(
          color: DjlColor.paper,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(
                    color: DjlColor.control.withValues(alpha: .45),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Flexible(child: content),
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _close(BuildContext c) => IconButton(
  style: IconButton.styleFrom(fixedSize: const Size.square(48)),
  tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
  onPressed: () => Navigator.pop(c),
  icon: const TravelIcon(TravelIcons.close, size: 20),
);

class _Options extends StatefulWidget {
  const _Options(this.owner, this.section);
  final _ExplorePageState owner;
  final String? section;
  @override
  State<_Options> createState() => _OptionsState();
}

class _OptionsState extends State<_Options> {
  late GuideFilter draft = widget.owner.filter.copy();
  void change(VoidCallback action) {
    TravelFeedback.selectionClick();
    setState(action);
  }

  Widget section(String text) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 10),
    child: Text(
      trCopy(context, text),
      style: DjlType.of(context).geist(16, 680),
    ),
  );
  Widget choices(
    List<String> labels,
    String selected,
    ValueChanged<String> pick,
  ) => Wrap(
    spacing: 8,
    runSpacing: 6,
    children: [
      for (final s in labels)
        Pressable(
          minSize: 48,
          selected: s == selected,
          onTap: () => change(() => pick(s)),
          child: AnimatedContainer(
            duration: DjlMotion.of(context, DjlMotion.state),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
            decoration: BoxDecoration(
              color: s == selected ? DjlColor.lemon : DjlColor.desk,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Text(
              trCopy(context, s),
              style: DjlType.of(context).geist(16, 600),
            ),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext c) {
    final origin = widget.section == 'origin';
    final dates = widget.section == 'dates';
    final title = origin
        ? 'Leaving from'
        : dates
        ? 'When to go'
        : 'Travel filters';
    final owner = widget.owner;
    final source = owner.searches.fares;
    return ListenableBuilder(
      listenable: owner.signals,
      builder: (c, _) {
        final fares = owner.fares(draft);
        final currency = fares.values.firstOrNull?.currency ?? draft.currency;
        final count = owner.results(draft).length;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: 20, right: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: FitText.title(
                        trCopy(c, title),
                        style: DjlType.of(c).title1,
                      ),
                    ),
                  ),
                  if (!origin)
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.2,
                      child: TextButton(
                        onPressed: () => change(() {
                          if (dates) {
                            draft.window = 'Anytime';
                            draft.nights = null;
                          } else {
                            draft.reset();
                          }
                        }),
                        child: Text(trCopy(c, 'Reset')),
                      ),
                    ),
                  _close(c),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (dates) ...[
                      Align(
                        child: Image.asset(
                          'assets/images/home/passport.webp',
                          height: 80,
                          excludeFromSemantics: true,
                        ),
                      ),
                    ],
                    if (origin) ...[
                      Image.asset(
                        'assets/images/home/profile-flight.webp',
                        height: 94,
                        excludeFromSemantics: true,
                      ),
                      for (final e in gateways.entries)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(trCopy(c, e.value)),
                          subtitle: Text(e.key),
                          selected: draft.origin == e.key,
                          trailing: draft.origin == e.key
                              ? const CircleAvatar(
                                  radius: 15,
                                  backgroundColor: DjlColor.lemon,
                                  child: TravelIcon(
                                    TravelIcons.check,
                                    color: DjlColor.ink,
                                    size: 18,
                                  ),
                                )
                              : null,
                          onTap: () => change(() {
                            draft.origin = e.key;
                            draft.budget = null;
                          }),
                        ),
                    ] else ...[
                      if (!dates) ...[
                        section('Maximum one-way fare'),
                        if (draft.window != 'Anytime')
                          Text(
                            trCopy(
                              c,
                              'Choose Anytime to compare dated test fares.',
                            ),
                          )
                        else if (source.phase == BoardsPhase.loading)
                          const LinearProgressIndicator()
                        else if (fares.isEmpty) ...[
                          Text(
                            trCopy(
                              c,
                              'No sample fares for this departure. You can still browse places.',
                            ),
                          ),
                          if (source.phase == BoardsPhase.failed)
                            TextButton(
                              onPressed: () => source.load(force: true),
                              child: Text(trCopy(c, 'Retry fares')),
                            ),
                        ] else ...[
                          choices(
                            [
                              'No limit',
                              for (final n in [300, 500, 800, 1200])
                                '$currency $n',
                            ],
                            draft.budget == null
                                ? 'No limit'
                                : '$currency ${draft.budget}',
                            (s) {
                              draft.currency = currency;
                              draft.budget = int.tryParse(s.split(' ').last);
                            },
                          ),
                          const SizedBox(height: 10),
                          Text(
                            trCopy(
                              c,
                              'Test fares only. One way, one traveler in economy.',
                            ),
                            style: DjlType.of(c).geist(
                              16,
                              490,
                              height: 1.4,
                              color: DjlType.of(c).secondary,
                            ),
                          ),
                          Text(
                            '${draft.origin} · ${_date(c, fares.values.first.date)}',
                            style: DjlType.of(c).geist(
                              16,
                              490,
                              height: 1.4,
                              color: DjlType.of(c).secondary,
                            ),
                          ),
                        ],
                      ],
                      if (!dates) ...[
                        section('Region'),
                        choices(
                          [
                            'Anywhere',
                            'Abroad',
                            'Canada',
                            ...(owner.catalog.items
                                .map((p) => p.region)
                                .where((r) => r != 'Canada' && r.isNotEmpty)
                                .toSet()
                                .toList()
                              ..sort()),
                          ],
                          draft.region.isEmpty ? draft.scope : draft.region,
                          (s) {
                            draft.scope = scopes.contains(s) ? s : 'Anywhere';
                            draft.region = scopes.contains(s) ? '' : s;
                          },
                        ),
                        section('Travel mood'),
                        choices(moods, draft.mood, (s) => draft.mood = s),
                      ],
                      section('Departure'),
                      choices(windows, draft.window, (s) {
                        draft.window = s;
                        if (s != 'Anytime') draft.budget = null;
                      }),
                      if (draft.window != 'Anytime')
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            _date(c, draft.start(owner.now)),
                            style: DjlType.of(c).body,
                          ),
                        ),
                      section('Time away'),
                      choices(
                        [
                          'Any length',
                          for (final n in [2, 4, 6]) _length(c, n),
                        ],
                        draft.nights == null
                            ? 'Any length'
                            : _length(c, draft.nights!),
                        (s) => draft.nights = [
                          2,
                          4,
                          6,
                        ].where((n) => _length(c, n) == s).firstOrNull,
                      ),
                      if (draft.budget == null && owner.filter.budget != null)
                        Text(
                          trCopy(c, 'Fare limit cleared for this selection.'),
                        ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 6, 18, 18),
              child: Semantics(
                liveRegion: true,
                child: DjlPill(
                  trCopy(
                    c,
                    count == 1 ? 'Show 1 place' : 'Show {n} places',
                  ).replaceFirst('{n}', '$count'),
                  expand: true,
                  onPressed: () => Navigator.pop(c, draft),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Surprise extends StatefulWidget {
  const _Surprise(this.owner, this.pool);
  final _ExplorePageState owner;
  final List<GuidePlace> pool;
  @override
  State<_Surprise> createState() => _SurpriseState();
}

class _SurpriseState extends State<_Surprise> {
  late GuidePlace current;
  @override
  void initState() {
    super.initState();
    current = widget.owner.draw.next(widget.pool);
  }

  @override
  Widget build(BuildContext c) {
    final p = current;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(15, 0, 15, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const TravelIcon(
                TravelIcons.surprise,
                size: 35,
                color: DjlColor.ink,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  trCopy(c, 'Surprise me'),
                  style: DjlType.of(c).title1,
                ),
              ),
              _close(c),
            ],
          ),
          const SizedBox(height: 10),
          AnimatedSwitcher(
            duration: DjlMotion.of(c, DjlMotion.enter),
            switchInCurve: DjlMotion.ease,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(.08, .02),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: Column(
              key: ValueKey(p.id),
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    height: (MediaQuery.sizeOf(c).height * .31).clamp(148, 300),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        _Photo(p),
                        Positioned(
                          right: 10,
                          top: 10,
                          child: _Save(widget.owner, p),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    trCopy(c, p.name),
                    style: DjlType.of(c).largeTitle,
                  ),
                ),
                Text(
                  '${trCopy(c, p.country)} · ${_length(c, p.nights)}',
                  style: DjlType.of(
                    c,
                  ).geist(16, 490, height: 1.4, color: DjlType.of(c).secondary),
                ),
                const SizedBox(height: 6),
                Text(trCopy(c, p.idea), style: DjlType.of(c).body),
              ],
            ),
          ),
          const SizedBox(height: 20),
          DjlPill(
            trCopy(c, 'See trip idea'),
            expand: true,
            onPressed: () => Navigator.pop(c, p),
          ),
          if (widget.pool.length > 1)
            TextButton(
              onPressed: () {
                TravelFeedback.mediumImpact();
                setState(() => current = widget.owner.draw.next(widget.pool));
              },
              child: Text(trCopy(c, 'Show another place')),
            ),
        ],
      ),
    );
  }
}
