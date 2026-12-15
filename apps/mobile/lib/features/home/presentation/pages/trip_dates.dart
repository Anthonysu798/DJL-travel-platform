part of 'explore_page.dart';

class _TripDates extends StatelessWidget {
  const _TripDates({
    required this.start,
    required this.end,
    required this.nights,
    required this.choose,
    required this.change,
  });
  final DateTime start, end;
  final int nights;
  final VoidCallback choose;
  final ValueChanged<int> change;

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final large = MediaQuery.textScalerOf(c).scale(16) > 21;
    final lang = Localizations.localeOf(c).toString();
    final crossing = start.year != end.year;
    Widget date(DateTime d, {bool last = false}) => Column(
      crossAxisAlignment: last
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          DateFormat.E(lang).format(d),
          style: t.geist(13, 530, color: DjlColor.secondary),
        ),
        const SizedBox(height: 2),
        AnimatedSwitcher(
          duration: DjlMotion.of(c, DjlMotion.state),
          transitionBuilder: (child, a) => FadeTransition(
            opacity: a,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(0, .12),
                end: Offset.zero,
              ).animate(a),
              child: child,
            ),
          ),
          child: Text(
            (crossing ? DateFormat.yMMMd(lang) : DateFormat.MMMd(lang)).format(
              d,
            ),
            key: ValueKey(d),
            style: t.geist(21, 720, trackingEm: -.025),
            textAlign: last ? TextAlign.end : TextAlign.start,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  trCopy(c, 'Plan this trip'),
                  style: t.geist(21, 720, trackingEm: -.025),
                ),
              ),
            ),
            if (!large)
              TextButton(
                onPressed: choose,
                child: Text(trCopy(c, 'Change dates'), style: t.geist(13, 600)),
              )
            else
              IconButton(
                tooltip: trCopy(c, 'Change dates'),
                onPressed: choose,
                icon: const TravelIcon(TravelIcons.calendar),
              ),
          ],
        ),
        const SizedBox(height: 4),
        DecoratedBox(
          decoration: BoxDecoration(
            color: DjlColor.desk,
            borderRadius: BorderRadius.circular(19),
          ),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              children: [
                Pressable.card(
                  key: const ValueKey('trip-range'),
                  semanticLabel:
                      '${trCopy(c, "Change dates")}, ${MaterialLocalizations.of(c).formatFullDate(start)} – ${MaterialLocalizations.of(c).formatFullDate(end)}',
                  onTap: choose,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(9, 5, 9, 11),
                    child: Row(
                      children: [
                        Expanded(child: date(start)),
                        if (!large)
                          Expanded(
                            child: _PostRoute(key: ValueKey((start, nights))),
                          )
                        else
                          const TravelIcon(TravelIcons.routeArrow, size: 20),
                        Expanded(child: date(end, last: true)),
                      ],
                    ),
                  ),
                ),
                _DurationBar(value: nights, change: change),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

const _lengths = [2, 3, 4, 6];

class _DurationBar extends StatelessWidget {
  const _DurationBar({required this.value, required this.change});
  final int value;
  final ValueChanged<int> change;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final duration = DjlMotion.of(c, DjlMotion.state);
    return LayoutBuilder(
      builder: (c, box) {
        final large =
            MediaQuery.textScalerOf(c).scale(14) > 17 || box.maxWidth < 252;
        final columns = large ? 2 : 4;
        final index = _lengths.indexOf(value);
        return GestureDetector(
          key: const ValueKey('trip-duration'),
          onHorizontalDragEnd: large
              ? null
              : (drag) {
                  final speed = drag.primaryVelocity ?? 0;
                  if (speed.abs() < 60) return;
                  change(
                    _lengths[(index + (speed > 0 ? 1 : -1)).clamp(
                      0,
                      _lengths.length - 1,
                    )],
                  );
                },
          child: ClipRRect(
            borderRadius: BorderRadius.circular(13),
            child: ColoredBox(
              color: DjlColor.paper,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: AnimatedAlign(
                      alignment: Alignment(
                        -1 + 2 * (index % columns) / (columns - 1),
                        large ? (index < 2 ? -1 : 1) : 0,
                      ),
                      duration: duration,
                      curve: DjlMotion.ease,
                      child: FractionallySizedBox(
                        widthFactor: 1 / columns,
                        heightFactor: large ? .5 : 1,
                        child: Padding(
                          padding: const EdgeInsets.all(3),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: DjlColor.lemon,
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Wrap(
                    children: [
                      for (final n in _lengths)
                        SizedBox(
                          width: box.maxWidth / columns,
                          child: Pressable(
                            key: ValueKey('duration-$n'),
                            semanticLabel: _length(c, n),
                            selected: n == value,
                            onTap: () => change(n),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 3,
                              ),
                              child: Text(
                                _length(c, n),
                                textAlign: TextAlign.center,
                                style: t.geist(
                                  13,
                                  n == value ? 730 : 540,
                                  color: n == value
                                      ? DjlColor.ink
                                      : DjlColor.secondary,
                                ),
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
        );
      },
    );
  }
}

/// The plane follows the same quadratic curve as the SVG trail, once per date edit.
class _PostRoute extends StatelessWidget {
  const _PostRoute({super.key});
  static const path =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 44"><path d="M5 32Q50 2 95 32" fill="none" stroke="#858990" stroke-width="1.8" stroke-linecap="round" stroke-dasharray="3 5"/><circle cx="5" cy="32" r="3" fill="#0e0e10"/><circle cx="95" cy="32" r="3" fill="#0e0e10"/></svg>';
  static const plane =
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><path d="M3 17L1 10H4L8 14H14L10 3H14L21 14H27Q34 16 27 18H21L14 29H10L14 18H8L4 22H1Z" fill="#0e0e10"/></svg>';
  @override
  Widget build(BuildContext c) => ExcludeSemantics(
    child: AspectRatio(
      aspectRatio: 100 / 44,
      child: LayoutBuilder(
        builder: (c, box) => Stack(
          fit: StackFit.expand,
          children: [
            SvgPicture.string(path),
            TweenAnimationBuilder<double>(
              duration: DjlMotion.of(c, const Duration(milliseconds: 560)),
              curve: Curves.easeOutCubic,
              tween: Tween(begin: DjlMotion.reduced(c) ? .5 : 0.0, end: .5),
              child: SizedBox.square(
                dimension: 26,
                child: ColoredBox(
                  color: DjlColor.desk,
                  child: SvgPicture.string(plane),
                ),
              ),
              builder: (_, x, child) => Center(
                child: Transform.translate(
                  offset: Offset(
                    (90 * x - 45) * box.maxWidth / 100,
                    (10 - 60 * x * (1 - x)) * box.maxHeight / 44,
                  ),
                  child: Transform.rotate(
                    angle: math.atan((120 * x - 60) / 90),
                    child: child,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// The selected day is always the start. The duration belongs to the planner.
class _TripCalendar extends StatefulWidget {
  const _TripCalendar({
    required this.today,
    required this.start,
    required this.nights,
  });
  final DateTime today, start;
  final int nights;
  @override
  State<_TripCalendar> createState() => _TripCalendarState();
}

class _TripCalendarState extends State<_TripCalendar> {
  late final first = addDays(widget.today, 1);
  late final last = addDays(widget.today, 500);
  late DateTime day =
      widget.start.isAfter(widget.today) && !widget.start.isAfter(last)
      ? widget.start
      : first;
  late final center = DateTime(day.year, day.month);
  final anchor = UniqueKey();
  int gap(DateTime a, DateTime b) => (b.year - a.year) * 12 + b.month - a.month;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final end = addDays(day, widget.nights);
    Widget month(int delta) => CalendarPadding(
      preferred: 16,
      child: RangeCalendar(
        months: [DateTime(center.year, center.month + delta)],
        today: widget.today,
        firstDay: first,
        lastDay: last,
        start: day,
        end: end,
        startRole: 'departure',
        endRole: 'return',
        rangeRole: 'in your trip',
        onDay: (next) => setState(() => day = next),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 8, 6),
          child: Row(
            children: [
              Expanded(
                child: FitText.title(
                  trCopy(c, 'Change dates'),
                  style: t.title1,
                ),
              ),
              _close(c),
            ],
          ),
        ),
        Expanded(
          child: CustomScrollView(
            center: anchor,
            slivers: [
              SliverList.builder(
                itemCount: gap(first, center),
                itemBuilder: (_, i) => month(-1 - i),
              ),
              SliverList.builder(
                key: anchor,
                itemCount: gap(center, last) + 1,
                itemBuilder: (_, i) => month(i),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: Column(
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  '${_date(c, day)} – ${_date(c, end)} · ${_length(c, widget.nights)}',
                  textAlign: TextAlign.center,
                  style: t.geist(14, 550),
                ),
              ),
              const SizedBox(height: 10),
              DjlPill(
                trCopy(c, 'Done'),
                key: const ValueKey('apply-trip-dates'),
                expand: true,
                onPressed: () => Navigator.pop(c, day),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
