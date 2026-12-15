/// Pickers inside the date sheets: the range calendar and the time slot
/// rail.
library;

import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/travel_format.dart';
import 'documents.dart' show KeptText, keepUnitsTogether;
import 'layout.dart';
import 'pressable.dart';
import 'tokens.dart';
import 'type.dart';

/// A vertically stacked set of months for choosing a range (a stay, a
/// round trip, a rental). Day cells are a seventh of the width, targets of
/// at least 44 pt on iOS and 48 dp on Android, and are labelled with the
/// full date and their role ("Friday, January 8, 2027, check-in"; "in your
/// stay"; "today"; "unavailable").
///
/// States per day: start and end (Ink discs), in range (the Lemon band),
/// today (ringed), disabled (struck: before [firstDay] or after [lastDay]).
/// Prices never appear in cells. A numeral always fits its disc: at large
/// text it is set as large as the disc allows.
class RangeCalendar extends StatelessWidget {
  const RangeCalendar({
    required this.months,
    required this.today,
    required this.firstDay,
    required this.lastDay,
    required this.onDay,
    this.start,
    this.end,
    this.startRole = 'check-in',
    this.endRole = 'check-out',
    this.rangeRole = 'in your stay',
    super.key,
  });

  /// The first day of each month to show, in order.
  final List<DateTime> months;
  final DateTime today;
  final DateTime firstDay;
  final DateTime lastDay;
  final DateTime? start;
  final DateTime? end;

  /// Null makes the calendar read-only (a search in flight).
  final ValueChanged<DateTime>? onDay;
  final String startRole;
  final String endRole;
  final String rangeRole;

  /// The height of a week of day cells in a calendar [width] wide: a
  /// seventh of the width, at least the platform's target (44 pt iOS, 48 dp
  /// Android) and at most 64.
  static double dayHeight(BuildContext context, double width) =>
      (width / 7).clamp(DjlSpace.target(context), 64.0);

  /// The side padding a date sheet [width] wide gives its months: the
  /// sheet's own [preferred] padding, narrowed down to 12 pt/dp on a phone
  /// too narrow for seven day targets of the platform's minimum side by
  /// side (a 360 dp Android phone), so the targets fit without overlapping
  /// (PM decision 130 (2)).
  static double sidePadding(
    BuildContext context,
    double width,
    double preferred,
  ) {
    final room = (width - 7 * DjlSpace.target(context)) / 2;
    return math.max(
      math.min(DjlSpace.sm, preferred),
      math.min(preferred, room),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final month in months) ...[
        _Month(calendar: this, month: DateTime(month.year, month.month)),
        const SizedBox(height: DjlSpace.lg),
      ],
    ],
  );
}

/// A date sheet's months with their side padding: [preferred], narrowed on
/// a phone too narrow for seven day targets ([RangeCalendar.sidePadding]).
class CalendarPadding extends StatelessWidget {
  const CalendarPadding({
    required this.preferred,
    required this.child,
    super.key,
  });

  /// The sheet's own side padding, kept wherever seven targets fit.
  final double preferred;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final side = constraints.hasBoundedWidth
          ? RangeCalendar.sidePadding(context, constraints.maxWidth, preferred)
          : preferred;
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: side),
        child: child,
      );
    },
  );
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

class _Month extends StatelessWidget {
  const _Month({required this.calendar, required this.month});

  final RangeCalendar calendar;
  final DateTime month;

  static const _weekdays = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];

  /// From 150% text the weekday heads are single letters, so a short name
  /// never wraps or breaks inside its seventh of the width (PM decision
  /// 109); each still carries its full name.
  static const _letters = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
  static const _names = [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
  ];

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final lead = DateTime(month.year, month.month).weekday % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= days; d++) DateTime(month.year, month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }
    // Each row (the heading, the weekday heads, each week) is drawn whole
    // or not at all where a sheet's header covers the months ([WholeRow],
    // PM decision 134 (1)): no descender of the heading and no cut digits
    // ever show under it.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: WholeRow(
            child: Semantics(
              header: true,
              child: Text(
                trCopy(context, monthTitle(month)),
                style: t.headline,
              ),
            ),
          ),
        ),
        // The heads are excluded from the reading order (each day already
        // reads its full date), but each carries its full weekday name.
        WholeRow(
          child: ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Text(
                      trCopy(
                        context,
                        djlUnpins(context) ? _letters[i] : _weekdays[i],
                      ),
                      semanticsLabel: trCopy(context, _names[i]),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.visible,
                      style: t.caption.copyWith(fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        for (var row = 0; row < cells.length; row += 7)
          WholeRow(
            child: _Week(calendar: calendar, days: cells.sublist(row, row + 7)),
          ),
      ],
    );
  }
}

/// One week of day cells. Each day is drawn in its seventh of the width
/// and its target is that seventh, at least the platform's minimum (44 pt
/// iOS, 48 dp Android, mobile.md 4.3 and 7) in both directions: the date
/// sheets narrow their side padding where seven such targets would not fit
/// ([RangeCalendar.sidePadding]), so a day's target never overlaps its
/// neighbour's (PM decision 130 (2)).
class _Week extends StatelessWidget {
  const _Week({required this.calendar, required this.days});

  final RangeCalendar calendar;
  final List<DateTime?> days;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final pitch = width / 7;
        final height = RangeCalendar.dayHeight(context, width);
        // Each target is the day's own seventh: targets never overlap.
        Widget cell(int i, DateTime day) => Positioned(
          left: pitch * i,
          top: 0,
          width: pitch,
          height: height,
          child: _Day(calendar: calendar, day: day, pitch: pitch),
        );

        return SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              for (var i = 0; i < days.length; i++)
                if (days[i] case final day?) cell(i, day),
            ],
          ),
        );
      },
    );
  }
}

/// The least clear space between the numerals of two neighbouring days in
/// a week [pitch] wide per day: a third of the pitch, so at AX5 a two-digit
/// day is set a little smaller rather than run into the next (PM decision
/// 132 (12)). At the text sizes where the numerals fit at their own size
/// they are already further apart, and nothing changes.
double numeralGap(double pitch) => pitch / 3;

class _Day extends StatelessWidget {
  const _Day({required this.calendar, required this.day, required this.pitch});

  final RangeCalendar calendar;
  final DateTime day;

  /// The day's seventh of the week's width: where it is drawn, and its
  /// target.
  final double pitch;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final c = calendar;
    final start = c.start == null ? null : _day(c.start!);
    final end = c.end == null ? null : _day(c.end!);
    final isStart = start != null && _sameDay(day, start);
    final isEnd = end != null && _sameDay(day, end);
    final inRange =
        start != null && end != null && day.isAfter(start) && day.isBefore(end);
    final isToday = _sameDay(day, c.today);
    final disabled =
        day.isBefore(_day(c.firstDay)) || day.isAfter(_day(c.lastDay));
    final band = (inRange || (isStart && end != null) || isEnd) && !disabled;
    final disc = isStart || isEnd;
    final role = [
      if (isStart) c.startRole,
      if (isEnd) c.endRole,
      if (inRange) c.rangeRole,
      if (isToday) 'today',
      if (disabled) 'unavailable',
    ];
    final label = [spokenDay(day), ...role].join(', ');
    final numeral = t.geist(
      16,
      disc ? 700 : 520,
      height: 1,
      color: disc
          ? DjlColor.paper
          : disabled
          ? DjlColor.control
          : DjlColor.ink,
    );
    final enabled = !disabled && c.onDay != null;
    return Semantics(
      container: true,
      button: true,
      enabled: enabled,
      selected: disc,
      label: trCopy(context, label),
      excludeSemantics: true,
      onTap: enabled ? () => c.onDay!(day) : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled
            ? () {
                TravelFeedback.selectionClick();
                c.onDay!(day);
              }
            : null,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final height = constraints.maxHeight;
            // The disc keeps 4 pt inside the cell's height and 2 pt from
            // each neighbour.
            final size = math.min(height - 8, pitch - 4);
            return Stack(
              children: [
                Positioned(
                  left: 0,
                  top: 0,
                  width: pitch,
                  height: height,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (band)
                        Positioned.fill(
                          top: 4,
                          bottom: 4,
                          left: isStart ? pitch / 2 : 0,
                          right: isEnd ? pitch / 2 : 0,
                          child: const ColoredBox(color: DjlColor.lemon),
                        ),
                      if (disc || isToday)
                        Container(
                          width: size,
                          height: size,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: disc ? DjlColor.ink : null,
                            border: !disc && isToday
                                ? Border.all(color: DjlColor.ink, width: 1.5)
                                : null,
                          ),
                        ),
                      // The numeral keeps 3 pt inside the disc at every
                      // text size: from about 175% it is set just small
                      // enough to fit, never cut and never over the disc's
                      // edge. Two-digit days keep a visible gap between
                      // neighbours at every size ([numeralGap], PM decision
                      // 132 (12)): "10 11", never "1011".
                      SizedBox(
                        width: math.min(size - 6, pitch - numeralGap(pitch)),
                        height: size - 6,
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            trCopy(context, '${day.day}'),
                            maxLines: 1,
                            style: disabled
                                ? numeral.copyWith(
                                    decoration: TextDecoration.lineThrough,
                                    decorationColor: DjlColor.control,
                                  )
                                : numeral,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// A horizontal rail of 30-minute, 24-hour time slots (07:00 to 23:00 at a
/// rental counter). The selected slot is Lemon; slots outside opening hours
/// are struck and disabled; the selection scrolls into view within the rail
/// alone (the sheet around it never moves).
class SlotRail extends StatefulWidget {
  const SlotRail({
    required this.label,
    required this.slots,
    required this.selected,
    required this.onSelected,
    this.isAvailable,
    super.key,
  });

  /// The rail's name ("Pick-up time").
  final String label;

  /// "HH:MM" slots in order.
  final List<String> slots;
  final String? selected;

  /// Null locks the rail.
  final ValueChanged<String>? onSelected;

  /// Whether a slot can be chosen; every slot when null.
  final bool Function(String slot)? isAvailable;

  @override
  State<SlotRail> createState() => _SlotRailState();
}

class _SlotRailState extends State<SlotRail> {
  final _selectedKey = GlobalKey();
  final _rail = ScrollController();

  @override
  void dispose() {
    _rail.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _reveal(animate: false);
  }

  @override
  void didUpdateWidget(SlotRail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selected != widget.selected) _reveal(animate: true);
  }

  /// Centres the selected slot in this rail. Only the rail scrolls: the
  /// sheet or page holding it stays where the traveler left it.
  void _reveal({required bool animate}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = _selectedKey.currentContext;
      if (!mounted || target == null) return;
      revealInOwnScroll(
        _rail,
        target,
        duration: animate
            ? DjlMotion.of(context, DjlMotion.state)
            : Duration.zero,
        curve: DjlMotion.ease,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Semantics(
      container: true,
      label: trCopy(context, widget.label),
      child: SingleChildScrollView(
        controller: _rail,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
        child: Row(
          children: [
            for (final slot in widget.slots) ...[
              _slot(context, t, slot),
              const SizedBox(width: DjlSpace.xs),
            ],
          ],
        ),
      ),
    );
  }

  Widget _slot(BuildContext context, DjlType t, String slot) {
    final on = slot == widget.selected;
    final open = widget.isAvailable?.call(slot) ?? true;
    final enabled = open && widget.onSelected != null;
    final style = t.geist(
      15,
      on ? 680 : 540,
      height: 1.1,
      color: open ? DjlColor.ink : DjlColor.control,
    );
    // The pill keeps its 44 pt height; its target is the platform's (44 pt
    // iOS, 48 dp Android), with the press scale and the selection click
    // (mobile.md 4.3 and 7).
    return KeyedSubtree(
      key: on ? _selectedKey : null,
      child: Pressable(
        onTap: enabled ? () => widget.onSelected!(slot) : null,
        selected: on,
        selectionClick: true,
        semanticLabel: trCopy(context, open ? slot : '$slot, unavailable'),
        child: AnimatedContainer(
          duration: DjlMotion.of(context, DjlMotion.state),
          curve: DjlMotion.ease,
          constraints: const BoxConstraints(minHeight: DjlSpace.targetIos),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: on ? DjlColor.lemon : DjlColor.paper,
            borderRadius: BorderRadius.circular(DjlRadius.pill),
            boxShadow: on ? null : DjlShadow.ring(.10),
          ),
          child: Text(
            trCopy(context, slot),
            style: open
                ? style
                : style.copyWith(
                    decoration: TextDecoration.lineThrough,
                    decorationColor: DjlColor.control,
                  ),
          ),
        ),
      ),
    );
  }
}

/// One end of a [RangeSummaryLine]: what it shows ("Fri, Jan 8", "Add
/// return"), how it reads ("Check-in, Friday, January 8, 2027"), whether it
/// is the end the calendar sets, and how to make it so.
@immutable
class RangeEnd {
  const RangeEnd({
    required this.text,
    required this.semanticLabel,
    required this.selected,
    this.onTap,
  });

  final String text;
  final String semanticLabel;
  final bool selected;
  final VoidCallback? onTap;
}

/// A day whose short label, "Wed, May 10", is as wide as any day's in the
/// app's type: the widest weekday and month names in Geist, and two
/// figures (tabular). A dates sheet's end fields and summary line keep the
/// room this day's label takes ([widestPickerLabel]), so a day tap never
/// lengthens the header and moves the months or the day just tapped (PM
/// decision 134 (1), FAB-1).
final widestPickerDay = DateTime(2028, 5, 10);

/// The short label of [widestPickerDay]: "Wed, May 10".
String get widestPickerLabel => shortDay(widestPickerDay);

/// A date sheet's header from 175% text (PM decision 109): the two end
/// fields collapse into one summary line, "Fri, Jan 8 – Sun, Jan 10 · 2
/// nights", whose dates are still the end fields: each is a button read as
/// the field it replaces, and the end the calendar sets is underlined in
/// Ink. The line wraps between its parts only, so a dash or a separator's
/// dot ends a line and never starts one; a part's words stay together.
///
/// [trailing] ("2 nights", "3 days") closes the line; it carries [summary]
/// as one polite live region, so the whole range is announced as it
/// changes.
class RangeSummaryLine extends StatelessWidget {
  const RangeSummaryLine({
    required this.start,
    required this.end,
    this.trailing,
    this.summary,
    this.endBuilder,
    this.widest,
    super.key,
  });

  final RangeEnd start;
  final RangeEnd end;
  final String? trailing;
  final String? summary;

  /// The widest ends and trailing a day tap can give the line ("Wed, May
  /// 10" at both ends, the longest stay's nights): the line keeps the room
  /// it would take with them, never drawn or read, so a tap that lengthens
  /// it never moves what is under it (PM decision 134 (1), FAB-1). Null
  /// keeps the room the line takes.
  final ({String start, String end, String? trailing})? widest;

  /// Draws an end with the [joiner] after it (null: none) in the line's
  /// [style], the joiner in [quiet]; null draws the value with its joiner in
  /// a row beside it. The car summary, whose ends wrap at large text, sets
  /// each joiner inline after its value (PM decision 134 (1)).
  final Widget Function(
    RangeEnd end,
    String? joiner,
    TextStyle style,
    TextStyle quiet,
  )?
  endBuilder;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(18, 700, height: 1.25);
    final quiet = style.copyWith(color: t.secondary);
    Widget part(RangeEnd end, String? joiner) => Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(
          child: Semantics(
            container: true,
            button: true,
            selected: end.selected,
            enabled: end.onTap != null,
            label: trCopy(context, end.semanticLabel),
            excludeSemantics: true,
            onTap: end.onTap,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: end.onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: DjlSpace.target(context),
                ),
                child: Align(
                  widthFactor: 1,
                  alignment: AlignmentDirectional.bottomStart,
                  child: AnimatedContainer(
                    duration: DjlMotion.of(context, DjlMotion.state),
                    curve: DjlMotion.ease,
                    padding: const EdgeInsets.only(bottom: 4),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: end.selected
                              ? DjlColor.ink
                              : DjlColor.ink.withValues(alpha: 0),
                          width: 2,
                        ),
                      ),
                    ),
                    child: FitText(
                      trCopy(context, keepUnitsTogether(end.text)),
                      style: style,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (joiner != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: ExcludeSemantics(
              child: Text(trCopy(context, '\u00A0$joiner'), style: quiet),
            ),
          ),
      ],
    );
    Widget line(RangeEnd start, RangeEnd end, String? trailing) => Wrap(
      spacing: 6,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        for (final (value, joiner) in [
          (start, '–'),
          (end, trailing == null ? null : '·'),
        ])
          endBuilder?.call(value, joiner, style, quiet) ?? part(value, joiner),
        if (trailing != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Semantics(
              container: true,
              liveRegion: true,
              label: trCopy(context, summary ?? trailing),
              excludeSemantics: true,
              child: KeptText(trCopy(context, trailing), style: style),
            ),
          ),
      ],
    );
    final drawn = line(start, end, trailing);
    final widest = this.widest;
    if (widest == null) return drawn;
    RangeEnd as(RangeEnd end, String text) => RangeEnd(
      text: text,
      semanticLabel: trCopy(context, end.semanticLabel),
      selected: end.selected,
    );
    return ReserveRoom(
      reserve: line(
        as(start, widest.start),
        as(end, widest.end),
        widest.trailing,
      ),
      // Full width: the room is measured at the line's width.
      child: SizedBox(width: double.infinity, child: drawn),
    );
  }
}
