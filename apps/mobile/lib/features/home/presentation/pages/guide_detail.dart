part of 'explore_page.dart';

class _Detail extends StatefulWidget {
  const _Detail(this.owner, this.place, this.tag);
  final _ExplorePageState owner;
  final GuidePlace place;
  final String? tag;
  @override
  State<_Detail> createState() => _DetailState();
}

class _DetailState extends State<_Detail> {
  _ExplorePageState get owner => widget.owner;
  GuidePlace get p => widget.place;
  GuideFare? get fare =>
      p.gateway ? null : owner.fares(owner.filter)[p.airport];
  late DateTime start = owner.filter.start(owner.now, fare: fare);
  late int nights = owner.filter.nights ?? p.nights;
  DateTime get end => addDays(start, nights);
  final sheet = DraggableScrollableController();
  @override
  void dispose() {
    sheet.dispose();
    super.dispose();
  }

  Future<void> chooseDay() async {
    TravelFeedback.selectionClick();
    final today = calendarDay(owner.now);
    final choice = await _sheet<DateTime>(
      context,
      _TripCalendar(today: today, start: start, nights: nights),
    );
    if (choice != null && mounted) {
      TravelFeedback.lightImpact();
      setState(() => start = choice);
    }
  }

  void changeLength(int value) {
    if (nights == value) return;
    TravelFeedback.selectionClick();
    setState(() => nights = value);
  }

  void move(double size) {
    if (!sheet.isAttached) return;
    TravelFeedback.selectionClick();
    if (DjlMotion.reduced(context)) {
      sheet.jumpTo(size);
    } else {
      sheet.animateTo(size, duration: DjlMotion.fill, curve: DjlMotion.ease);
    }
  }

  @override
  Widget build(BuildContext c) {
    final media = MediaQuery.of(c);
    final t = DjlType.of(c);
    final top = media.padding.top;
    final height = media.size.height;
    final expanded = (1 - (top + 62) / height).clamp(.68, .93);
    final initial = (1 - (height * .37).clamp(205.0, 410.0) / height).clamp(
      .50,
      expanded - .04,
    );
    final reduced = DjlMotion.reduced(c);
    return Scaffold(
      backgroundColor: DjlColor.ink,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: sheet,
              child: _Photo(p, tag: widget.tag),
              builder: (context, photo) {
                final size = sheet.isAttached ? sheet.size : initial;
                final visible = height * (1 - size);
                final compact =
                    visible <
                    top + (media.textScaler.scale(16) > 21 ? 180 : 142);
                final compactFade = ((top + 142 - visible) / 32).clamp(
                  0.0,
                  1.0,
                );
                return Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: visible + 35,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ClipRect(
                        child: OverflowBox(
                          minHeight: height * .78 + 36,
                          maxHeight: height * .78 + 36,
                          child: Transform.translate(
                            offset: Offset(
                              0,
                              reduced ? 0 : (initial - size) * height * .09,
                            ),
                            child: photo,
                          ),
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0, .32, .92],
                            colors: [
                              TravelPalette.black.withAlpha(0x95),
                              compact
                                  ? TravelPalette.black.withAlpha(0x88)
                                  : Colors.transparent,
                              compact
                                  ? TravelPalette.black.withAlpha(0x99)
                                  : TravelPalette.black.withAlpha(0xd9),
                            ],
                          ),
                        ),
                      ),
                      if (!compact)
                        Positioned(
                          left: 22,
                          right: 22,
                          bottom: 55,
                          child: Semantics(
                            header: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    trCopy(c, p.name),
                                    style: t.geist(
                                      40,
                                      770,
                                      trackingEm: -.035,
                                      height: 1.08,
                                      color: DjlColor.paper,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Row(
                                  children: [
                                    const TravelIcon(
                                      TravelIcons.location,
                                      color: DjlColor.paper,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 5),
                                    Flexible(
                                      child: Text(
                                        trCopy(c, p.country),
                                        style: t.geist(
                                          15,
                                          550,
                                          color: DjlColor.paper,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    const _Dot(),
                                    const SizedBox(width: 10),
                                    Flexible(
                                      child: AnimatedSwitcher(
                                        duration: DjlMotion.of(
                                          c,
                                          DjlMotion.state,
                                        ),
                                        child: Text(
                                          _length(c, nights),
                                          key: ValueKey(nights),
                                          style: t.geist(
                                            15,
                                            550,
                                            color: DjlColor.paper,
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
                      Positioned.fill(
                        child: Semantics(
                          button: true,
                          label: trCopy(c, 'Resize trip planner'),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () =>
                                move(size < initial - .03 ? initial : .32),
                          ),
                        ),
                      ),
                      if (compact)
                        Positioned(
                          top: top + 8,
                          left: 72,
                          right: 72,
                          height: 46,
                          child: Opacity(
                            opacity: media.textScaler.scale(16) > 21
                                ? 1
                                : compactFade,
                            child: Center(
                              child: FitText.title(
                                trCopy(c, p.name),
                                style: t.geist(19, 680, color: DjlColor.paper),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            Positioned(
              top: top + 6,
              left: 14,
              right: 14,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton.filled(
                    style: IconButton.styleFrom(
                      backgroundColor: DjlColor.paper,
                      foregroundColor: DjlColor.ink,
                      minimumSize: const Size.square(46),
                    ),
                    tooltip: MaterialLocalizations.of(c).backButtonTooltip,
                    onPressed: () => Navigator.pop(c),
                    icon: const TravelIcon(TravelIcons.backArrow),
                  ),
                  _Save(owner, p),
                ],
              ),
            ),
            DraggableScrollableSheet(
              controller: sheet,
              minChildSize: .32,
              initialChildSize: initial,
              maxChildSize: expanded,
              snap: true,
              snapSizes: [initial],
              snapAnimationDuration: reduced
                  ? const Duration(milliseconds: 1)
                  : DjlMotion.state,
              builder: (c, scroll) => Material(
                color: DjlColor.paper,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(30),
                ),
                clipBehavior: Clip.antiAlias,
                child: CustomScrollView(
                  controller: scroll,
                  physics: const ClampingScrollPhysics(
                    parent: AlwaysScrollableScrollPhysics(),
                  ),
                  slivers: [
                    SliverToBoxAdapter(
                      child: Semantics(
                        button: true,
                        label: trCopy(c, 'Resize trip planner'),
                        child: GestureDetector(
                          key: const ValueKey('plan-handle'),
                          behavior: HitTestBehavior.opaque,
                          onTap: () => move(
                            sheet.size > initial + .02 ? initial : expanded,
                          ),
                          child: Center(
                            child: Container(
                              height: 4,
                              width: 38,
                              margin: const EdgeInsets.symmetric(vertical: 13),
                              decoration: BoxDecoration(
                                color: DjlColor.control.withValues(alpha: .55),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 610),
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(
                              18,
                              0,
                              18,
                              media.padding.bottom + 19,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  trCopy(c, p.plan),
                                  style: t.geist(
                                    15,
                                    470,
                                    height: 1.43,
                                    color: DjlColor.secondary,
                                  ),
                                ),
                                const SizedBox(height: 14),
                                _TripDates(
                                  start: start,
                                  end: end,
                                  nights: nights,
                                  choose: chooseDay,
                                  change: changeLength,
                                ),
                                const SizedBox(height: 16),
                                _TripActions(detail: this),
                                _GuideCredits(p),
                              ],
                            ),
                          ),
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

class _Dot extends StatelessWidget {
  const _Dot();
  @override
  Widget build(BuildContext c) => const DecoratedBox(
    decoration: BoxDecoration(shape: BoxShape.circle, color: DjlColor.lemon),
    child: SizedBox.square(dimension: 4),
  );
}
