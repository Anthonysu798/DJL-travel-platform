// The flight ticket's own pickers (docs/design/mobile.md 3.3 and 6.8): the
// dates sheet (one range calendar with Depart and Return header fields) and
// the passengers and cabin sheet (a stepper and a single-choice list). Each
// opens from its ticket cell, sized to its content.
import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../../../../core/clock.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../shared/widgets/field_error.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../pages/flight_search_controller.dart';

/// Opens the passengers and cabin sheet over the ticket. The choices are a
/// draft until "Done" applies them to the ticket (PM decision 129 (1));
/// swipe-down, the scrim and Back close it and keep the party as it was
/// (Android's predictive Back previews it).
Future<void> showFlightPartySheet(
  BuildContext context,
  FlightSearchController search,
) => showDjlModalSheet<void>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  barrierColor: DjlColor.ink.withValues(alpha: .32),
  builder: (_) => FlightPartySheet(search: search),
);

/// The passengers and cabin sheet: the title tracks the draft ("2
/// passengers · Premium Economy"); the Passengers stepper runs 1 to 9 and
/// its bounds disable their buttons; the "Cabin / fare" list is the cabins
/// chosen on the device over the listed fares, exactly as before; an Ink
/// "Done", pinned under them at every text size and saying the party it
/// keeps (PM decision 113). Only "Done" applies the draft; closing the
/// sheet any other way discards it (PM decision 129 (1)). Both controls
/// and Done lock while a search runs, so the fares always match what the
/// ticket shows.
class FlightPartySheet extends StatefulWidget {
  const FlightPartySheet({required this.search, super.key});

  final FlightSearchController search;

  /// The most passengers one search takes (the API's guests bound).
  static const maxPassengers = 9;

  @override
  State<FlightPartySheet> createState() => _FlightPartySheetState();
}

class _FlightPartySheetState extends State<FlightPartySheet> {
  late int _passengers = widget.search.passengers;
  late String _cabin = widget.search.cabin;

  void _done() {
    widget.search.chooseParty(passengers: _passengers, cabin: _cabin);
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final search = widget.search;
    return ListenableBuilder(
      listenable: search,
      builder: (context, _) {
        final locked = search.searching;
        final party =
            '${FlightSearchController.passengersLabel(_passengers)} · $_cabin';
        // Done stays pinned under the choices at every text size and says
        // the party it keeps (PM decision 113).
        return ContentSheetBody(
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                namesRoute: true,
                // "1 passenger · Any cabin": capped at 150%, fitted to its
                // widest word, its units kept and its dot never starting a
                // line (PM decisions 109 and 112), and never smaller than
                // the labels under it (PM decision 134 (1)).
                child: PickerTitle(
                  keepUnitsTogether(party),
                  semanticsLabel: trCopy(context, party),
                ),
              ),
              const SizedBox(height: DjlSpace.lg),
              DjlStepper(
                label: trCopy(context, 'Passengers'),
                value: _passengers,
                min: 1,
                max: FlightPartySheet.maxPassengers,
                describe: FlightSearchController.passengersLabel,
                onChanged: locked
                    ? null
                    : (value) => setState(() => _passengers = value),
              ),
              const SizedBox(height: DjlSpace.xxs),
              KeptText(
                trCopy(context, 'Up to 9 passengers.'),
                style: t.caption,
                plainWhenSafe: true,
              ),
              const SizedBox(height: DjlSpace.xl),
              ExcludeSemantics(
                child: Text(
                  trCopy(context, 'Cabin / fare'),
                  style: t.label.copyWith(color: t.secondary),
                ),
              ),
              const SizedBox(height: DjlSpace.xs),
              ChoiceGroup<String>(
                label: 'Cabin / fare',
                options: [
                  for (final cabin in cabins) ChoiceOption(cabin, cabin),
                ],
                value: _cabin,
                onChanged: locked
                    ? null
                    : (value) => setState(() => _cabin = value),
              ),
              const SizedBox(height: DjlSpace.xl),
            ],
          ),
          footer: DjlPill(
            'Done',
            semanticsLabel: trCopy(
              context,
              'Done, ${FlightSearchController.passengersLabel(_passengers)}, '
              '$_cabin',
            ),
            large: true,
            expand: true,
            onPressed: locked ? null : _done,
          ),
        );
      },
    );
  }
}

/// Which end of the trip the dates sheet is setting.
enum FlightDateEnd { depart, ret }

/// Opens the dates sheet, titled "Dates" (PM decision 87: the sheet's one
/// header, which names the route). [end] is the field it opens on;
/// [addReturn] opens a one-way trip on its Return field, so "Done" makes it
/// a round trip. Nothing changes until "Done": Close, swipe-down and Back
/// keep the dates.
Future<void> showFlightDatesSheet(
  BuildContext context,
  FlightSearchController search, {
  FlightDateEnd end = FlightDateEnd.depart,
  bool addReturn = false,
}) => showTaskSheet<void>(
  context,
  title: FlightDatesSheet.title,
  builder: (_) =>
      FlightDatesSheet(search: search, end: end, addReturn: addReturn),
);

/// The dates sheet, under its title "Dates": Depart and Return header
/// fields (the one being set underlined in Ink and announced as selected;
/// "Add return" on a one-way trip), the months in one scrolling range
/// calendar (Ink discs at the ends, the Lemon band between, today ringed,
/// days outside the rules struck: before today and past 550 days for the
/// departure, on or before the departure and past 365 days after it for
/// the return), then a pinned summary ("Sat, Jan 9 – Tue, Jan 12"), the
/// dates rule's exact sentence when it refuses the selection, and an Ink
/// "Done", which waits for the return on a round trip (a departure past the
/// return clears it).
class FlightDatesSheet extends StatefulWidget {
  const FlightDatesSheet({
    required this.search,
    this.end = FlightDateEnd.depart,
    this.addReturn = false,
    super.key,
  });

  final FlightSearchController search;
  final FlightDateEnd end;
  final bool addReturn;

  /// The sheet's title, as hotels title theirs (PM decision 87).
  static const title = 'Dates';

  @override
  State<FlightDatesSheet> createState() => _FlightDatesSheetState();
}

class _FlightDatesSheetState extends State<FlightDatesSheet> {
  late bool _roundTrip = widget.search.roundTrip || widget.addReturn;
  late DateTime _depart = widget.search.depart;
  late DateTime? _return = widget.search.roundTrip
      ? widget.search.returnDate
      : null;
  late FlightDateEnd _end = widget.addReturn ? FlightDateEnd.ret : widget.end;
  final _selectedMonth = GlobalKey();

  /// The Depart and Return fields with the hairline under them.
  final _header = GlobalKey();

  /// The sliver that floats the fields from 150% text.
  final _floating = GlobalKey();

  FlightSearchController get _search => widget.search;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
  }

  /// Opens on the selected month. Below 150% text the fields stay pinned
  /// and the month scrolls to the top under them. From 150% the fields
  /// scroll with the months (PM decision 109) and float back in when the
  /// traveler scrolls up; the sheet still opens with them in view (PM
  /// decision 129): the selected month sits right under the fields, which
  /// float over the months before it, so the end being set is never out of
  /// sight at open.
  ///
  /// At every size the months then settle on a row boundary under the
  /// fields, so no row opens cut through there (PM decision 134 (1)).
  void _reveal() {
    final month = _selectedMonth.currentContext;
    if (month == null || !month.mounted) return;
    if (SheetScrollBody.pins(month)) {
      Scrollable.ensureVisible(month);
      _alignAfterLayout();
      return;
    }
    final box = month.findRenderObject();
    final header = _header.currentContext?.findRenderObject();
    final fields = _floating.currentContext?.findRenderObject();
    final position = Scrollable.maybeOf(month)?.position;
    if (box is! RenderBox ||
        header is! RenderBox ||
        fields is! RenderFloatingSheetFields ||
        position == null) {
      return;
    }
    // The offset that puts the month's top at the top of the scroll, less
    // the fields' room and the months' padding: the month then starts
    // under the fields, as the first month does at the top. Where that
    // leaves the selected day below the end of the scroll (the return late
    // in its month at AX5), as little further as shows it whole, never so
    // far that it passes under the fields.
    final viewport = RenderAbstractViewport.of(box);
    final room = header.size.height;
    var target = viewport.getOffsetToReveal(box, 0).offset - room - DjlSpace.md;
    final day = _dayBox(month, _focusDay);
    if (day != null) {
      final dayTop = viewport.getOffsetToReveal(day, 0).offset;
      final dayEnd = viewport.getOffsetToReveal(day, 1).offset;
      target = math.min(math.max(target, dayEnd), dayTop - room);
    }
    target = math.min(target, position.maxScrollExtent);
    // The selected month already starts under the fields at the top.
    if (target <= 0) {
      _alignRows();
      return;
    }
    position.jumpTo(target);
    fields.reveal();
    _alignAfterLayout();
  }

  /// Settles the months on a row boundary under the fields, keeping the day
  /// the sheet opens on whole ([alignScrollToRows]).
  void _alignRows() {
    final month = _selectedMonth.currentContext;
    if (!mounted || month == null || !month.mounted) return;
    final position = Scrollable.maybeOf(month)?.position;
    if (position == null) return;
    alignScrollToRows(context, position, keep: _dayBox(month, _focusDay));
  }

  /// [_alignRows] once the months are laid out where a jump put them.
  void _alignAfterLayout() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _alignRows());
    WidgetsBinding.instance.scheduleFrame();
  }

  /// The day the sheet opens on: the end being set, or the departure while
  /// a return is still to choose.
  DateTime get _focusDay =>
      _end == FlightDateEnd.ret && _return != null ? _return! : _depart;

  /// The box of [day]'s cell inside [month], found by the full date it
  /// reads.
  static RenderBox? _dayBox(BuildContext month, DateTime day) {
    final spoken = spokenDay(day);
    RenderBox? found;
    void visit(Element element) {
      if (found != null) return;
      final widget = element.widget;
      if (widget is Semantics &&
          (widget.properties.label?.startsWith(spoken) ?? false)) {
        final box = element.findRenderObject();
        if (box is RenderBox && box.hasSize) found = box;
        return;
      }
      element.visitChildren(visit);
    }

    month.visitChildElements(visit);
    return found;
  }

  void _pick(DateTime day) {
    setState(() {
      // A day on or before the departure, tapped while the return is being
      // set, moves the departure there instead.
      if (_end == FlightDateEnd.depart || !day.isAfter(_depart)) {
        _depart = day;
        if (_return != null && !_return!.isAfter(day)) _return = null;
        if (_roundTrip) _end = FlightDateEnd.ret;
      } else {
        _return = day;
      }
    });
  }

  /// Whether the dates on screen can be applied: a round trip waits for its
  /// return, so "Done" never applies a return the traveler did not choose.
  bool get _complete => !_roundTrip || _return != null;

  void _done() {
    _search.chooseDates(
      depart: _depart,
      returnDate: _roundTrip ? _return : null,
    );
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final today = calendarDay(_search.clock());
    final settingReturn = _end == FlightDateEnd.ret;
    // Setting the return, days before the departure are struck; the
    // departure itself stays choosable (it moves the departure).
    final first = settingReturn ? _depart : today;
    final last = settingReturn
        ? _search.lastReturnDay(_depart)
        : _search.lastDepartDay;
    // Through the last day either end may take, so the months do not move
    // when the end being set changes.
    final departLimit = _search.lastDepartDay;
    final returnLimit = _search.lastReturnDay(_depart);
    final through = returnLimit.isAfter(departLimit)
        ? returnLimit
        : departLimit;
    final months = <DateTime>[
      for (
        var month = DateTime(today.year, today.month);
        !month.isAfter(DateTime(through.year, through.month));
        month = DateTime(month.year, month.month + 1)
      )
        month,
    ];
    final focus = _focusDay;
    final rule = FieldRules.flightDates(
      _depart,
      _roundTrip ? _return : null,
      today: today,
    );
    final summary = _roundTrip && _return != null
        ? dayRange(_depart, _return!)
        : shortDay(_depart);
    final locked = _search.searching;
    // From 175% text the two fields collapse into the one summary line,
    // whose dates are still the fields (PM decision 109).
    final condensed = djlCondenses(context);
    // The fields keep the tallest room they have taken, so a day tap that
    // shortens them never moves the months or the day just tapped (PM
    // decision 134 (1)).
    final header = Padding(
      padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
      child: KeepRoom(
        child: condensed
            ? RangeSummaryLine(
                // The room of the widest dates a day tap can give the line,
                // so a return longer than "Add return" never pushes the
                // months down (PM decision 135 (3)).
                widest: (
                  start: widestPickerLabel,
                  end: widestPickerLabel,
                  trailing: null,
                ),
                start: RangeEnd(
                  text: shortDay(_depart),
                  semanticLabel: trCopy(
                    context,
                    'Depart · ${humanDay(_depart)}',
                  ),
                  selected: !settingReturn,
                  onTap: () => setState(() => _end = FlightDateEnd.depart),
                ),
                end: RangeEnd(
                  text: _roundTrip && _return != null
                      ? shortDay(_return!)
                      : 'Add return',
                  semanticLabel: trCopy(
                    context,
                    'Return · ${_roundTrip && _return != null ? humanDay(_return!) : 'Add return'}',
                  ),
                  selected: settingReturn,
                  onTap: () => setState(() {
                    _roundTrip = true;
                    _end = FlightDateEnd.ret;
                  }),
                ),
              )
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _EndField(
                      label: 'Depart',
                      value: shortDay(_depart),
                      spoken: humanDay(_depart),
                      selected: !settingReturn,
                      onTap: () => setState(() => _end = FlightDateEnd.depart),
                    ),
                  ),
                  const SizedBox(width: DjlSpace.sm),
                  Expanded(
                    child: _EndField(
                      label: 'Return',
                      value: _roundTrip && _return != null
                          ? shortDay(_return!)
                          : null,
                      spoken: _roundTrip && _return != null
                          ? humanDay(_return!)
                          : null,
                      placeholder: 'Add return',
                      selected: settingReturn,
                      onTap: () => setState(() {
                        _roundTrip = true;
                        _end = FlightDateEnd.ret;
                      }),
                    ),
                  ),
                ],
              ),
      ),
    );
    // On a phone too narrow for seven day targets the months narrow their
    // side padding (PM decision 130 (2)).
    final calendar = CalendarPadding(
      preferred: DjlSpace.md,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final month in months)
            KeyedSubtree(
              key: month.year == focus.year && month.month == focus.month
                  ? _selectedMonth
                  : null,
              child: RangeCalendar(
                months: [month],
                today: today,
                firstDay: first,
                lastDay: last,
                start: _depart,
                end: _roundTrip ? _return : null,
                startRole: 'departure',
                endRole: 'return',
                rangeRole: 'in your trip',
                onDay: locked ? null : _pick,
              ),
            ),
        ],
      ),
    );
    // The fields, the months, the summary and Done make one scroll; below
    // 150% text the fields and the summary stay pinned (PM decision 109),
    // the footer with Done at every size (PM decision 113).
    final summaryPinned = SheetScrollBody.pins(context);
    final returnDate = _roundTrip ? _return : null;
    final fields = Column(
      key: _header,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: DjlSpace.xs),
        const Hairline(),
      ],
    );
    return SheetScrollBody(
      pinFooter: true,
      // Below 150% the body pins the fields; from 150% they scroll with
      // the months and float back in on a scroll up (see [_reveal]).
      header: summaryPinned ? fields : null,
      slivers: [
        if (!summaryPinned)
          FloatingSheetFields(
            key: _floating,
            // Opaque, as the pinned fields are: the months pass under it.
            child: ColoredBox(color: DjlColor.paper, child: fields),
          ),
        SliverPadding(
          padding: const EdgeInsets.only(top: DjlSpace.md),
          sliver: SliverToBoxAdapter(child: calendar),
        ),
      ],
      summary: !condensed
          ? Semantics(
              container: true,
              liveRegion: true,
              child: KeptText(
                trCopy(context, summary),
                semanticsLabel: trCopy(context, summary),
                style: t.geist(16, 650),
              ),
            )
          // The line at the top shows the range; it is still read here,
          // before Done, and announced as it changes (mobile.md 7.1).
          : Semantics(
              container: true,
              liveRegion: true,
              label: trCopy(context, summary),
              child: const SizedBox(
                width: double.infinity,
                height: DjlSpace.xxs,
              ),
            ),
      notices: FieldError(rule),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (summaryPinned || rule != null)
            const SizedBox(height: DjlSpace.sm),
          DjlPill(
            'Done',
            // Done says the dates it applies (PM decision 113) and the rule
            // that refuses them (PM decision 118).
            semanticsLabel: trCopy(
              context,
              spokenWithRules(
                !_roundTrip
                    ? 'Done, one way, ${spokenDay(_depart)}'
                    : returnDate == null
                    ? 'Done, departing ${spokenDay(_depart)}, return not chosen'
                    : 'Done, ${spokenDay(_depart)} to ${spokenDay(returnDate)}',
                [?rule],
              ),
            ),
            large: true,
            expand: true,
            onPressed: locked || !_complete ? null : _done,
          ),
        ],
      ),
    );
  }
}

/// A header field of the dates sheet: its label over the date it holds
/// (or its [placeholder]), Ink-underlined and announced as selected while
/// it is the end being set.
class _EndField extends StatelessWidget {
  const _EndField({
    required this.label,
    required this.value,
    required this.selected,
    required this.onTap,
    this.spoken,
    this.placeholder,
  });

  final String label;
  final String? value;
  final String? spoken;
  final String? placeholder;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final empty = value == null;
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: trCopy(
        context,
        '$label · ${spoken ?? value ?? placeholder ?? ''}',
      ),
      alignment: AlignmentDirectional.centerStart,
      borderRadius: BorderRadius.circular(DjlRadius.control),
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
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TravelIcon(
                  TravelIcons.calendar,
                  size: 16,
                  color: t.secondary,
                  strokeWidth: TravelIcons.restStroke,
                  scaleWithText: true,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: FitText(trCopy(context, label), style: t.ticketLabel),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FitText(
              trCopy(
                context,
                keepUnitsTogether(empty ? (placeholder ?? '') : value!),
              ),
              style: empty
                  ? t.geist(18, 560, height: 1.2, color: t.secondary)
                  : t.geist(18, 700, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}
