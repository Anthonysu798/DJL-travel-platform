import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;

import '../../../../core/clock.dart';
import '../../../../core/deadline_watch.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';
import '../../../../ui/shell/shell.dart';
import '../../data/cars_repository.dart';
import '../../domain/rental_counters.dart';
import '../../domain/rental_rules.dart';
import '../pages/car_search_controller.dart';
import 'car_labels.dart';

/// "Local time at Toronto Pearson Airport (Toronto time). Counters open
/// 07:00–23:00.": the times of [counter] in its own place, with the counter
/// hours, word for word.
String counterHoursSentence(RentalLocation counter) =>
    'Local time at ${counter.label} (${zonePlace(counter.zone.id)}). Counters open 07:00–23:00.';

/// "Local time at Vancouver International Airport (Vancouver time).": the
/// place of a second counter's times when the hours were already said.
String counterPlaceSentence(RentalLocation counter) =>
    'Local time at ${counter.label} (${zonePlace(counter.zone.id)}).';

/// The dates and times sheet's title (mobile.md 7.1, PM decision 87).
const datesAndTimesTitle = 'Dates and times';

/// The most rental days a draft on the dates and times sheet can reach: a
/// pick-up today at the first slot and a drop-off on the calendar's last
/// day ([RentalRules.maxAheadDays] and [RentalRules.maxRentalDays] on, and
/// one more) at the last, a rule sentence but still on the summary line,
/// whose room keeps it (PM decision 135 (1)).
const longestDraftRentalDays =
    RentalRules.maxAheadDays + RentalRules.maxRentalDays + 2;

/// The driver age bands' explanation, word for word.
const driverAgeExplanation =
    'Drivers aged 21 to 24 pay a young driver fee, included in the price. '
    'Drivers under 21 cannot rent through this app. We never ask for a date of birth.';

/// Opens the driver age sheet: three choice rows (21–24, 25–69, 70+), each
/// read with its spoken description, the exact explanation, and Done. A
/// choice shows at once in the sheet as its draft; only Done keeps it (PM
/// decision 129 (1)), and the ticket's Driver age cell reads the kept band
/// alone, so Close, swipe-down, the scrim and Back never show the draft on
/// it, not even while the sheet slides away (PM decision 132 (4)).
///
/// It is the shared picker scaffold (PM decision 132 (3)): sized to its
/// content (the shell's medium presentation, mobile.md 3.3 and PM decision
/// 87) under its title "Driver age", the header that names it, with Done
/// pinned in a footer clear of the home indicator at every text size; from
/// 150% text it opens at the large detent and the choices and the
/// explanation scroll above Done.
Future<void> showDriverAgeSheet(
  BuildContext context,
  CarSearchController search,
) {
  // The sheet's draft, shared by the choices and the pinned Done. It holds
  // no resources and is left to go with the sheet, whose closing animation
  // still listens to it after the route is popped.
  final draft = ValueNotifier<DriverAgeBand?>(search.driverAge);
  return showTaskSheet<void>(
    context,
    title: 'Driver age',
    size: DjlSheetSize.medium,
    builder: (sheet) => DriverAgeChoices(search: search, draft: draft),
    footer: (sheet) => DriverAgeDone(search: search, draft: draft),
  );
}

/// The driver age sheet's content: the choices, set on its [draft], and the
/// explanation.
class DriverAgeChoices extends StatelessWidget {
  const DriverAgeChoices({
    required this.search,
    required this.draft,
    super.key,
  });

  final CarSearchController search;

  /// The band chosen in the sheet, which only Done keeps.
  final ValueNotifier<DriverAgeBand?> draft;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([search, draft]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChoiceGroup<DriverAgeBand>(
            label: 'Driver age',
            options: [
              for (final band in DriverAgeBand.values)
                ChoiceOption(
                  band,
                  CarLabels.driverAge(band),
                  detail: CarLabels.driverAgeWords(band.value),
                ),
            ],
            value: draft.value,
            onChanged: search.searching ? null : (band) => draft.value = band,
          ),
          const SizedBox(height: DjlSpace.md),
          Text(
            trCopy(context, driverAgeExplanation),
            style: t.callout.copyWith(color: t.secondary),
          ),
          const SizedBox(height: DjlSpace.lg),
        ],
      ),
    );
  }
}

/// The driver age sheet's pinned Done: keeps the [draft] band on [search]
/// (the one way it reaches the ticket) and closes the sheet. It says the
/// band it keeps (PM decision 113).
class DriverAgeDone extends StatelessWidget {
  const DriverAgeDone({required this.search, required this.draft, super.key});

  final CarSearchController search;
  final ValueNotifier<DriverAgeBand?> draft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([search, draft]),
    builder: (context, _) {
      final band = draft.value;
      return DjlPill(
        'Done',
        semanticsLabel: trCopy(
          context,
          band == null
              ? 'Done'
              : 'Done, ${CarLabels.driverAge(band)}, '
                    '${CarLabels.driverAgeWords(band.value)}',
        ),
        large: true,
        expand: true,
        // Done is the one way to keep the choice (PM decision 129 (1)).
        onPressed: () {
          if (!search.searching && band != null) search.setDriverAge(band);
          Navigator.of(context).pop();
        },
      );
    },
  );
}

/// Opens the dates and times sheet at the large detent, titled "Dates and
/// times" (PM decision 87: the title sits beside Close and names the
/// sheet), with the pick-up field selected ([pickup]) or the drop-off one.
/// Below 150% text it opens on the month being set, unless opened from a
/// time ([times]) where the slot rails share the calendar's scroll; from
/// 150% it opens at its top, the header and the pick-up rail in view, and
/// below 175% the drop-off rail and the counter hours too (PM decisions 134
/// (1) and 135 (1)).
///
/// The sheet works on its own draft ([RentalWhenDraft]) and only Done
/// commits it (PM decisions 129 (1) and 132 (4)): the ticket's cells read
/// the kept rental alone, so Close, swipe-down, the scrim and Back leave
/// it as it was in every frame, and a draft that breaks a rule (a drop-off
/// before the pick-up) never reaches it that way. Done keeps the draft as
/// it is, and a rule it breaks shows on the ticket at once (PM decisions
/// 118 and 132 (11)).
Future<void> showRentalDatesSheet(
  BuildContext context,
  CarSearchController search, {
  required bool pickup,
  bool times = false,
}) {
  // Left to go with the sheet, as the driver age draft is.
  final draft = RentalWhenDraft(search);
  return showTaskSheet<void>(
    context,
    title: datesAndTimesTitle,
    builder: (sheet) => RentalDatesSheet(
      search: search,
      draft: draft,
      startOnPickup: pickup,
      startOnTimes: times,
    ),
  );
}

/// The dates and times sheet's content (mobile.md 6.9), under the sheet's
/// title: the pick-up and drop-off header fields (the one being set is selected), the range calendar in the
/// counter's own days, the two 30-minute slot rails in counter-local time
/// with the zone named as a place, the rental days and Done. Every choice
/// shows at once, under the same rules as before, and only Done keeps it
/// ([showRentalDatesSheet], PM decision 129 (1)); the rule
/// sentences (order, length, clock change, horizon) show above Done as soon
/// as a choice breaks one: every one below 150% text, from 150% one at a
/// time in reading order (PM decision 118). Done and the rental days stay
/// pinned at every text size, and Done says the rental it keeps and every
/// rule that applies (PM decisions 113 and 118).
class RentalDatesSheet extends StatefulWidget {
  const RentalDatesSheet({
    required this.search,
    this.draft,
    this.startOnPickup = true,
    this.startOnTimes = false,
    super.key,
  });

  final CarSearchController search;

  /// The dates and times the sheet sets, which only Done keeps; without one
  /// the sheet keeps its own.
  final RentalWhenDraft? draft;
  final bool startOnPickup;

  /// Opened from a time cell: where the rails share the calendar's scroll
  /// (large text, a short screen), they stay in view instead of the month.
  final bool startOnTimes;

  @override
  State<RentalDatesSheet> createState() => _RentalDatesSheetState();
}

class _RentalDatesSheetState extends State<RentalDatesSheet> {
  late bool _pickup = widget.startOnPickup;
  final _activeMonth = GlobalKey();
  late final RentalWhenDraft _draft =
      widget.draft ?? RentalWhenDraft(widget.search);

  /// The month the sheet opens on: the one holding the day being set when
  /// it opened. It keeps the key [_revealMonth] scrolls to, so a day tap
  /// (which moves the end being set) never moves the key between months,
  /// rebuilding them, nor the scroll (PM decision 134 (1)).
  late final DateTime _openMonth = () {
    final day = widget.startOnPickup ? _draft.pickupDate : _draft.dropoffDate;
    return DateTime(day.year, day.month);
  }();

  @override
  void initState() {
    super.initState();
    // The slot rails reveal their selected slot after the first frame, in
    // every scroll around them: at large text or on a short screen that
    // includes this sheet's own scroll. The month waits one frame more, so
    // the calendar is what the sheet opens on.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealMonth());
      WidgetsBinding.instance.scheduleFrame();
    });
  }

  /// Scrolls the month being set to the top of the sheet's scroll, unless
  /// the sheet was opened from a time and the rails scroll with the months,
  /// or the text is 150% or larger: there the sheet opens at its top, so
  /// the header and the pick-up rail show before the calendar, and below
  /// 175% the drop-off rail and the counter hours too; from 175% the
  /// summary line keeps its widest room and they may start below the fold
  /// (PM decisions 134 (1) and 135 (1), which for this sheet override 130
  /// (3); the times change the rental days and the price).
  void _revealMonth() {
    final month = _activeMonth.currentContext;
    if (!mounted || month == null || !month.mounted) return;
    if (!SheetScrollBody.pins(context)) return;
    if (widget.startOnTimes && !_pinsRails(context)) return;
    Scrollable.ensureVisible(month);
  }

  /// Whether the slot rails stay pinned with the header fields (a tall
  /// screen at ordinary text sizes) instead of scrolling with the months.
  static bool _pinsRails(BuildContext context) =>
      !djlStacks(context) && MediaQuery.sizeOf(context).height >= 700;

  CarSearchController get _search => widget.search;

  void _chooseDay(DateTime day) {
    if (_pickup) {
      _draft.chooseDate(pickup: true, selection: day);
      setState(() => _pickup = false);
    } else {
      _draft.chooseDate(pickup: false, selection: day);
    }
  }

  /// Done: the draft reaches the ticket, then the sheet closes.
  void _done() {
    if (!_search.searching) _search.commitWhen(_draft.when);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_search, _draft]),
      builder: (context, _) {
        // The draft's dates and times; the counters and the lock are the
        // search's.
        final search = _draft;
        final locked = _search.searching;
        final today = _search.today;
        final horizon = addDays(today, RentalRules.maxAheadDays);
        final firstDay = _pickup ? today : search.pickupDate;
        final lastDay = _pickup
            ? horizon
            : addDays(horizon, RentalRules.maxRentalDays + 1);
        final months = [
          for (
            var month = DateTime(today.year, today.month);
            !month.isAfter(lastDay);
            month = DateTime(month.year, month.month + 1)
          )
            month,
        ];
        final request = search.request;
        final dropoffCounter = request.dropoff;
        final problems = RentalRules.check(request, now: _search.now);
        final days = request.rentalDays;
        // The header fields, the rails with the place sentence, the
        // calendar and Done make one scroll; below 150% text the fields (and
        // on a tall screen below 130%, the rails) stay pinned (PM decision
        // 109), and the footer with Done and the rental days at every size
        // (PM decision 113).
        final condensed = djlCondenses(context);
        final pinRails = _pinsRails(context);
        final rails = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _RailLabel('Pick-up time'),
            SlotRail(
              label: 'Pick-up time',
              slots: counterTimeSlots,
              selected: search.pickupTime,
              onSelected: locked
                  ? null
                  : (slot) => search.setTime(pickup: true, value: slot),
            ),
            const SizedBox(height: DjlSpace.sm),
            _RailLabel('Drop-off time'),
            SlotRail(
              label: 'Drop-off time',
              slots: counterTimeSlots,
              selected: search.dropoffTime,
              onSelected: locked
                  ? null
                  : (slot) => search.setTime(pickup: false, value: slot),
            ),
            const SizedBox(height: DjlSpace.sm),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
              child: _PlaceLine(
                [
                  counterHoursSentence(request.pickup),
                  if (dropoffCounter.code != request.pickup.code)
                    counterPlaceSentence(dropoffCounter),
                ].join(' '),
              ),
            ),
          ],
        );
        // On a phone too narrow for seven day targets the months narrow
        // their side padding (PM decision 130 (2)).
        final calendar = CalendarPadding(
          preferred: 14,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final month in months)
                Padding(
                  // The month the sheet opens on scrolls to the top, its
                  // heading clear of the hairline.
                  key: month == _openMonth ? _activeMonth : null,
                  padding: const EdgeInsets.only(top: DjlSpace.sm),
                  child: RangeCalendar(
                    months: [month],
                    today: today,
                    firstDay: firstDay,
                    lastDay: lastDay,
                    start: search.pickupDate,
                    end: search.dropoffDate,
                    startRole: 'pick-up',
                    endRole: 'drop-off',
                    rangeRole: 'in your rental',
                    onDay: locked ? null : _chooseDay,
                  ),
                ),
            ],
          ),
        );
        // The rules that apply, in reading order: pick-up's before
        // drop-off's. Below 150% text every one shows over Done; from 150%
        // one at a time, the first, and the next once it is resolved, so
        // no rule line is cut through over the pinned Done (PM decision
        // 118). Done names them all either way. A sentence both ends share
        // (the 18-month horizon) shows and is spoken once (PM decision 119).
        final errors = {?problems.pickupWhen, ?problems.dropoffWhen}.toList();
        final shown = SheetScrollBody.pins(context) ? errors : errors.take(1);
        final pickupValue =
            '${shortDay(search.pickupDate)} · ${search.pickupTime}';
        final pickupSpoken =
            '${humanDay(search.pickupDate)}, ${search.pickupTime}';
        final dropoffValue =
            '${shortDay(search.dropoffDate)} · ${search.dropoffTime}';
        final dropoffSpoken =
            '${humanDay(search.dropoffDate)}, ${search.dropoffTime}';
        final length = days == null || days < 1 ? null : CarLabels.days(days);
        // From 175% text the two fields collapse into the one summary line,
        // whose ends are still the fields (PM decision 109).
        final header = condensed
            ? RangeSummaryLine(
                start: RangeEnd(
                  text: pickupValue,
                  semanticLabel: trCopy(context, 'Pick-up · $pickupSpoken'),
                  selected: _pickup,
                  onTap: () => setState(() => _pickup = true),
                ),
                end: RangeEnd(
                  text: dropoffValue,
                  semanticLabel: trCopy(context, 'Drop-off · $dropoffSpoken'),
                  selected: !_pickup,
                  onTap: () => setState(() => _pickup = false),
                ),
                trailing: length,
                summary: length == null
                    ? null
                    : '$pickupValue – $dropoffValue · $length',
                // Each joiner inline right after its value, as the hotel
                // and flight summaries read, also where a value wraps at
                // large text (PM decision 134 (1)).
                endBuilder: (end, joiner, style, quiet) => RentalSummaryEnd(
                  end: end,
                  joiner: joiner,
                  style: style,
                  quiet: quiet,
                ),
                // The room of the widest rental a day tap can give the
                // line, as the hotel line keeps it: "Wed, May 10" at both
                // ends with their times (whose figures are tabular) and
                // the longest rental the calendar lets a draft reach, so
                // no day tap moves the months or the day just tapped (PM
                // decision 135 (1)).
                widest: (
                  start: '$widestPickerLabel · ${search.pickupTime}',
                  end: '$widestPickerLabel · ${search.dropoffTime}',
                  trailing: CarLabels.days(longestDraftRentalDays),
                ),
              )
            : _HeaderFields(
                pickup: _pickup,
                pickupValue: pickupValue,
                pickupRoom: '$widestPickerLabel · ${search.pickupTime}',
                pickupSpoken: pickupSpoken,
                dropoffValue: dropoffValue,
                dropoffRoom: '$widestPickerLabel · ${search.dropoffTime}',
                dropoffSpoken: dropoffSpoken,
                onPickup: () => setState(() => _pickup = true),
                onDropoff: () => setState(() => _pickup = false),
              );
        // Done says the rental it keeps (PM decision 113) and every rule
        // that applies, shown or not (PM decision 118).
        final spoken = spokenWithRules(
          [
            'Done',
            'pick-up ${spokenDay(search.pickupDate)}, ${search.pickupTime}',
            'drop-off ${spokenDay(search.dropoffDate)}, ${search.dropoffTime}',
            ?length,
          ].join(', '),
          errors,
        );
        return SheetScrollBody(
          pinFooter: true,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  DjlSpace.gutter,
                  0,
                  DjlSpace.gutter,
                  DjlSpace.sm,
                ),
                child: header,
              ),
              if (pinRails) ...[rails, const SizedBox(height: DjlSpace.sm)],
              const Hairline(),
            ],
          ),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: DjlSpace.md),
                  if (!pinRails) ...[
                    rails,
                    const SizedBox(height: DjlSpace.lg),
                  ],
                  calendar,
                ],
              ),
            ),
          ],
          notices: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final message in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: DjlSpace.xs),
                  child: InlineNotice(message, tone: DjlTone.error),
                ),
            ],
          ),
          footer: _DoneRow(
            summary: condensed ? null : length,
            spoken: spoken,
            onDone: _done,
          ),
        );
      },
    );
  }
}

/// One end of the car summary line ("Sun, Jan 10 · 10:00 –"): the value as
/// a button read as the field it replaces, underlined in Ink while the
/// calendar sets it, with its [joiner] ("–", "·") in the same paragraph
/// right after its last word, bound to it with a no-break space (PM
/// decision 134 (1)). Where the value wraps at large text the joiner stays
/// beside its time ("10:00 –"), never alone on a line or at the far edge,
/// and no line starts with it; the underline runs under the value only.
class RentalSummaryEnd extends StatelessWidget {
  const RentalSummaryEnd({
    required this.end,
    required this.joiner,
    required this.style,
    required this.quiet,
    super.key,
  });

  final RangeEnd end;
  final String? joiner;
  final TextStyle style;
  final TextStyle quiet;

  @override
  Widget build(BuildContext context) => Semantics(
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
        constraints: BoxConstraints(minHeight: DjlSpace.target(context)),
        child: Align(
          widthFactor: 1,
          alignment: AlignmentDirectional.bottomStart,
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(
              end: end.selected
                  ? DjlColor.ink
                  : DjlColor.ink.withValues(alpha: 0),
            ),
            duration: DjlMotion.of(context, DjlMotion.state),
            curve: DjlMotion.ease,
            builder: (context, color, _) => _InlineJoined(
              value: end.text,
              joiner: joiner,
              style: style,
              quiet: quiet,
              underline: color ?? DjlColor.ink.withValues(alpha: 0),
            ),
          ),
        ),
      ),
    ),
  );
}

/// [value] and its [joiner] as one paragraph, its units kept together and
/// set just small enough for its widest unit to fit (as [FitText] sets a
/// summary value), with a 2 pt [underline] 4 pt under the value's lines,
/// spanning them only.
class _InlineJoined extends StatefulWidget {
  const _InlineJoined({
    required this.value,
    required this.joiner,
    required this.style,
    required this.quiet,
    required this.underline,
  });

  final String value;
  final String? joiner;
  final TextStyle style;
  final TextStyle quiet;
  final Color underline;

  @override
  State<_InlineJoined> createState() => _InlineJoinedState();
}

class _InlineJoinedState extends State<_InlineJoined> {
  /// The paragraph the underline is measured on.
  final _paragraph = GlobalKey();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final _InlineJoined(:value, :joiner, :style, :quiet, :underline) = widget;
      final kept = keepUnitsTogether(value);
      final joined = joiner == null ? kept : '$kept\u00A0$joiner';
      final reader = MediaQuery.textScalerOf(context);
      final scaler = constraints.hasBoundedWidth
          ? WordFit.scalerFor(
              joined,
              WordFit.resolve(context, style),
              constraints.maxWidth,
              scaler: reader,
              textDirection: Directionality.of(context),
            )
          : reader;
      return CustomPaint(
        foregroundPainter: _ValueUnderline(
          paragraph: _paragraph,
          length: kept.length,
          color: underline,
        ),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text.rich(
            key: _paragraph,
            TextSpan(
              style: style,
              children: [
                TextSpan(text: trCopy(context, kept)),
                if (joiner != null)
                  TextSpan(
                    text: trCopy(context, '\u00A0$joiner'),
                    style: quiet,
                  ),
              ],
            ),
            textScaler: identical(scaler, reader) ? null : scaler,
            textWidthBasis: TextWidthBasis.longestLine,
          ),
        ),
      );
    },
  );
}

/// The selected end's underline: 2 pt, 4 pt under the value's last line,
/// as wide as the value's lines (the joiner after it stays clear of it).
class _ValueUnderline extends CustomPainter {
  _ValueUnderline({
    required this.paragraph,
    required this.length,
    required this.color,
  });

  final GlobalKey paragraph;
  final int length;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final text = paragraph.currentContext?.findRenderObject();
    if (text is! RenderParagraph || !text.hasSize) return;
    final boxes = text.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: length),
    );
    if (boxes.isEmpty) return;
    var left = boxes.first.left;
    var right = boxes.first.right;
    for (final box in boxes) {
      if (box.left < left) left = box.left;
      if (box.right > right) right = box.right;
    }
    final top = text.size.height + 4;
    canvas.drawRect(
      Rect.fromLTRB(left, top, right, top + 2),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_ValueUnderline old) =>
      old.color != color || old.length != length;
}

class _RailLabel extends StatelessWidget {
  const _RailLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(DjlSpace.gutter, 0, DjlSpace.gutter, 6),
    child: ExcludeSemantics(
      child: Text(
        trCopy(context, text),
        style: DjlType.of(context).ticketLabel,
      ),
    ),
  );
}

class _PlaceLine extends StatelessWidget {
  const _PlaceLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LineGlyph(
          TravelIcons.time,
          size: 16,
          line: t.caption,
          color: t.secondary,
          strokeWidth: TravelIcons.restStroke,
        ),
        const SizedBox(width: DjlSpace.xs),
        // "(Toronto time)" stays whole and "07:00–23:00" never splits at
        // its dash; it reads as the exact sentence (PM decisions 93 and 95).
        Expanded(
          child: KeptText(
            trCopy(context, text),
            semanticsLabel: trCopy(context, text),
            style: t.caption,
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          ),
        ),
      ],
    );
  }
}

/// The two header fields: "Pick-up" and "Drop-off", each with its day and
/// time; the one the calendar sets is selected (an Ink underline), and
/// tapping the other moves the calendar to it.
class _HeaderFields extends StatelessWidget {
  const _HeaderFields({
    required this.pickup,
    required this.pickupValue,
    required this.pickupRoom,
    required this.pickupSpoken,
    required this.dropoffValue,
    required this.dropoffRoom,
    required this.dropoffSpoken,
    required this.onPickup,
    required this.onDropoff,
  });

  final bool pickup;
  final String pickupValue;
  final String pickupSpoken;
  final String dropoffValue;
  final String dropoffSpoken;

  /// The widest values a day tap can give the fields ("Wed, May 10 ·
  /// 10:00"), whose room they keep.
  final String pickupRoom;
  final String dropoffRoom;
  final VoidCallback onPickup;
  final VoidCallback onDropoff;

  @override
  Widget build(BuildContext context) {
    Widget field(
      String label,
      String value,
      String room,
      String spoken,
      bool selected,
      VoidCallback onTap,
    ) => _HeaderField(
      label: label,
      value: value,
      room: room,
      spoken: spoken,
      selected: selected,
      onTap: onTap,
    );
    final first = field(
      'Pick-up',
      pickupValue,
      pickupRoom,
      pickupSpoken,
      pickup,
      onPickup,
    );
    final second = field(
      'Drop-off',
      dropoffValue,
      dropoffRoom,
      dropoffSpoken,
      !pickup,
      onDropoff,
    );
    if (djlStacks(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          first,
          const SizedBox(height: DjlSpace.xs),
          second,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: first),
        const SizedBox(width: DjlSpace.sm),
        Expanded(child: second),
      ],
    );
  }
}

class _HeaderField extends StatelessWidget {
  const _HeaderField({
    required this.label,
    required this.value,
    required this.room,
    required this.spoken,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String value;

  /// The widest value a day tap can give the field, whose room it keeps.
  final String room;
  final String spoken;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: trCopy(context, '$label · $spoken'),
      selectionClick: true,
      alignment: AlignmentDirectional.centerStart,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.state),
        curve: DjlMotion.ease,
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? DjlColor.ink : djlHairline(context),
              width: selected ? 2 : 1,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FitText(
              trCopy(context, keepUnitsTogether(label)),
              style: t.ticketLabel,
            ),
            const SizedBox(height: 2),
            // The room of the widest value a day tap can give the field
            // ([room], at the selected weight), so a tap that lengthens the
            // value never moves the months or the day just tapped (PM
            // decision 134 (1), FAB-1).
            ReserveRoom(
              reserve: FitText(
                trCopy(context, keepUnitsTogether(room)),
                style: t.geist(17, 700, height: 1.25),
              ),
              // Full width: the room is measured at the field's width.
              child: SizedBox(
                width: double.infinity,
                child: FitText(
                  trCopy(context, keepUnitsTogether(value)),
                  style: t.geist(17, selected ? 700 : 600, height: 1.25),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DoneRow extends StatelessWidget {
  const _DoneRow({required this.spoken, required this.onDone, this.summary});

  final String? summary;

  /// Keeps the draft and closes the sheet.
  final VoidCallback onDone;

  /// Done's spoken label: the rental it keeps, then every rule that
  /// applies (PM decision 118).
  final String spoken;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final done = DjlPill(
      'Done',
      semanticsLabel: trCopy(context, spoken),
      large: true,
      expand: djlStacks(context),
      // Done is the one way to keep the draft (PM decision 129 (1)).
      onPressed: onDone,
    );
    final lead = Semantics(
      liveRegion: true,
      child: Text(
        trCopy(context, summary ?? ''),
        style: t.geist(17, 700, height: 1.25),
      ),
    );
    if (djlStacks(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summary != null) ...[lead, const SizedBox(height: DjlSpace.xs)],
          done,
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: lead),
        const SizedBox(width: DjlSpace.sm),
        done,
      ],
    );
  }
}

/// Opens the sort sheet: "Sort by" with Recommended (the server's order),
/// Lowest price and Highest price. A choice applies and closes the sheet.
/// Sized to its content (the shell's medium presentation, PM decision 87).
Future<void> showCarSortSheet(
  BuildContext context,
  CarSearchController search,
) => showTaskSheet<void>(
  context,
  title: 'Sort by',
  size: DjlSheetSize.medium,
  builder: (sheet) => ChoiceGroup<CarSort>(
    label: 'Sort by',
    options: [
      for (final sort in CarSort.values) ChoiceOption(sort, sort.label),
    ],
    value: search.filters.sort,
    onChanged: (sort) {
      search.setFilters(search.filters.copyWith(sort: sort));
      Navigator.of(sheet).pop();
    },
  ),
);

/// Opens the filters sheet over the listed cars, titled "Filters" beside
/// Close: vehicle class, rental company and seats as single-choice lists,
/// and "Show N cars", the count of the loaded pages that pass them. Nothing
/// changes until that action; the filters then apply to every loaded page
/// and to pages loaded later.
Future<void> showCarFiltersSheet(
  BuildContext context,
  CarSearchController search,
) => showTaskSheet<void>(
  context,
  title: 'Filters',
  builder: (sheet) => CarFiltersSheet(search: search),
);

/// The filters sheet's content.
class CarFiltersSheet extends StatefulWidget {
  const CarFiltersSheet({required this.search, super.key});

  final CarSearchController search;

  @override
  State<CarFiltersSheet> createState() => _CarFiltersSheetState();
}

class _CarFiltersSheetState extends State<CarFiltersSheet> {
  late CarFilters _draft = widget.search.filters;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final search = widget.search;
    final offers = search.offers ?? const <Offer>[];
    final details = [
      for (final offer in offers) carDetailsOf(offer.details),
    ].whereType<CarDetails>().toList();
    final options = CarFilterOptions.of(details, _draft);
    final count = _draft
        .apply(offers, now: effectiveNow(context, search.clock()))
        .length;
    Widget section<T>(
      String title,
      T value,
      List<ChoiceOption<T>> choices,
      CarFilters Function(T value) apply,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Never smaller than the option labels it introduces (ChoiceGroup's
        // 16 pt labels; PM decisions 132 (19) and 134 (1)).
        SectionHead(title, labels: t.geist(16, 500, height: 1.3)),
        const SizedBox(height: DjlSpace.xs),
        ChoiceGroup<T>(
          label: title,
          options: choices,
          value: value,
          onChanged: (choice) => setState(() => _draft = apply(choice)),
        ),
        const SizedBox(height: DjlSpace.xl),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              0,
              DjlSpace.gutter,
              DjlSpace.md,
            ),
            children: [
              const SizedBox(height: DjlSpace.xs),
              section<String?>(
                'Vehicle class',
                _draft.vehicleClass,
                [
                  const ChoiceOption(null, 'Any class'),
                  for (final value in options.classes)
                    ChoiceOption(value, CarLabels.vehicleClass(value)),
                ],
                (value) => _draft.copyWith(vehicleClass: () => value),
              ),
              section<String?>(
                'Rental company',
                _draft.supplier,
                [
                  const ChoiceOption(null, 'Any company'),
                  for (final value in options.suppliers)
                    ChoiceOption(value, value),
                ],
                (value) => _draft.copyWith(supplier: () => value),
              ),
              section<int?>(
                'Seats',
                _draft.minSeats,
                [
                  const ChoiceOption(null, 'Any seats'),
                  for (final seats in options.seats)
                    ChoiceOption(seats, '$seats or more'),
                ],
                (value) => _draft.copyWith(minSeats: () => value),
              ),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: DjlColor.paper,
            border: Border(top: BorderSide(color: djlHairline(context))),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                DjlSpace.gutter,
                DjlSpace.sm,
                DjlSpace.gutter,
                DjlSpace.sm,
              ),
              child: DjlPill(
                count == 1 ? 'Show 1 car' : 'Show $count cars',
                large: true,
                expand: true,
                onPressed: () {
                  search.setFilters(_draft);
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The values the filters offer for the loaded [cars]. A value kept from an
/// earlier search stays listed even when the new results lack it, so the
/// traveler can see it and clear it.
@immutable
class CarFilterOptions {
  const CarFilterOptions({
    required this.classes,
    required this.suppliers,
    required this.seats,
  });

  factory CarFilterOptions.of(List<CarDetails> cars, CarFilters filters) {
    int rank(String wire) {
      final known = VehicleClass.tryParse(wire);
      return known == null ? VehicleClass.values.length : known.index;
    }

    final classes = {
      for (final car in cars) car.vehicleClass,
      ?filters.vehicleClass,
    }.toList()..sort((a, b) => rank(a).compareTo(rank(b)));
    final suppliers = {
      for (final car in cars) car.supplier,
      ?filters.supplier,
    }.toList()..sort();
    final seats = {
      for (final car in cars) car.seats,
      ?filters.minSeats,
    }.toList()..sort();
    return CarFilterOptions(
      classes: classes,
      suppliers: suppliers,
      seats: seats,
    );
  }

  final List<String> classes;
  final List<String> suppliers;
  final List<int> seats;
}
