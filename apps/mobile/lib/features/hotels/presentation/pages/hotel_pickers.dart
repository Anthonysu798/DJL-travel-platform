import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/recent_searches.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../ui/ui.dart';
import '../../../../ui/shell/shell.dart';
import '../../../account/presentation/widgets/form_sheet_route.dart';
import 'hotel_search_controller.dart';

/// The hotel ticket's pickers (docs/design/mobile.md 6.5): each ticket cell
/// opens its own sheet, sized to its content, over the screen it was opened
/// from. Each pinned action commits; Close, swipe-down, Escape and Back leave
/// the ticket as it was. Closing a sheet hands focus back to the cell that
/// opened it.

/// The picker's pinned action keys, so a test or a driver presses the one
/// on top.
const destinationDoneKey = ValueKey('hotel-destination-done');
const datesDoneKey = ValueKey('hotel-dates-done');

/// Keys the dates sheet's fields while they float over the months, from
/// 150% text (PM decision 130 (3)).
const hotelDatesFieldsKey = ValueKey('hotel-dates-fields');
const guestsDoneKey = ValueKey('hotel-guests-done');

/// The search fields' clear control, as every picker reads it (PM decision
/// 129 (4)).
const clearSearchLabel = 'Clear search';

/// The destination picker's one quiet line in place of "Places we cover"
/// when the places could not be read (PM decision 134 (1), FAB-5).
const placesFailedLine =
    'Places could not load. You can still type a destination.';

/// How far ahead the calendar offers days (days after it are struck).
const stayHorizonDays = 550;

/// The destination picker: an autofocused, clearable field (free text
/// allowed), the traveler's recent hotel searches on this device (each
/// removable), and "Places we cover" from Explore's sample stay search.
/// Typing filters both lists on the device. A destination over the API's
/// limit, or with hidden characters, is refused in place with the API's
/// sentence; Search refuses it again under the ticket.
///
/// It presents as the airport and counter pickers do (PM decisions 89 and
/// 94, mobile.md 3.3): on iOS the large-detent sheet with its grabber and
/// "Cancel", on Android the full-screen dialog with Close and predictive
/// Back, both on the root navigator over the screen and the section bar.
/// It carries no title: its first node is the "Destination" field. Cancel,
/// Close, a downward drag and Back leave the ticket as it was.
Future<void> showDestinationPicker(
  BuildContext context,
  HotelSearchController search,
) {
  final recents = AppScope.maybeOf(context)?.recentSearches;
  return travelNavigator(context).push<void>(
    DjlFormSheetRoute<void>(
      builder: (_) => _DestinationPicker(search: search, recents: recents),
    ),
  );
}

class _DestinationPicker extends StatefulWidget {
  const _DestinationPicker({required this.search, required this.recents});

  final HotelSearchController search;
  final RecentSearches? recents;

  @override
  State<_DestinationPicker> createState() => _DestinationPickerState();
}

class _DestinationPickerState extends State<_DestinationPicker> {
  late final _text = TextEditingController(
    text: widget.search.destination.text,
  );
  final _focus = FocusNode();

  /// Whether the traveler has typed since the sheet opened. Only typing
  /// filters the lists: opened over a destination already on the ticket,
  /// every recent search and place is still offered.
  bool _typed = false;

  @override
  void initState() {
    super.initState();
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
    // The field takes focus once the sheet is up, so the keyboard rises
    // with it (mobile.md 3.3).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
    // A read of the places that failed is tried again as the picker opens,
    // once its first frame is built (the read tells the screens under it
    // at once); its answer shows here as it comes (PM decision 134 (1),
    // FAB-5).
    widget.search.placesChanged.addListener(_placesChanged);
    if (widget.search.placesFailed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(widget.search.rereadPlaces?.call());
      });
    }
  }

  void _placesChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.search.placesChanged.removeListener(_placesChanged);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The API's refusal of what is typed, shown in place. An empty field is
  /// not refused here (Search says so under the ticket).
  String? get _refusal {
    if (_text.text.trim().isEmpty) return null;
    return FieldRules.destination(_text.text);
  }

  void _commit([String? value]) {
    widget.search.setDestination(value ?? _text.text);
    Navigator.of(context).pop();
  }

  void _restore(RecentSearch entry) {
    widget.search.restore(
      destination: entry.place,
      checkIn: entry.start,
      checkOut: entry.end,
      guests: entry.party,
    );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final query = _typed ? _text.text : '';
    final recents = widget.recents;
    final places = [
      for (final place in widget.search.places)
        if (place.matches(query)) place,
    ];
    return Scaffold(
      backgroundColor: DjlColor.paper,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sheet chrome, no title (PM decision 94): the iOS grabber and
          // Cancel, or the Android Close.
          DjlNavBar(
            background: DjlColor.paper,
            leading: DjlNavBar.sheetLeadingOf(context),
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(
                DjlSpace.gutter,
                DjlSpace.xs,
                DjlSpace.gutter,
                DjlSpace.lg,
              ),
              children: [
                BrandField(
                  controller: _text,
                  focusNode: _focus,
                  label: 'Destination',
                  helper: 'City, area or property name',
                  error: _refusal,
                  privateInput: false,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onChanged: (_) => setState(() => _typed = true),
                  onSubmitted: (_) => _commit(),
                  suffix: _text.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: trCopy(context, clearSearchLabel),
                          onPressed: () {
                            _text.clear();
                            setState(() => _typed = true);
                            _focus.requestFocus();
                          },
                          icon: const TravelIcon(
                            TravelIcons.close,
                            size: 18,
                            color: DjlColor.ink,
                            strokeWidth: 1.8,
                          ),
                        ),
                ),
                if (recents != null)
                  ListenableBuilder(
                    listenable: recents,
                    builder: (context, _) {
                      final entries = [
                        for (final entry in recents.entries)
                          if (entry.vertical == RecentVertical.hotel &&
                              entry.place.toLowerCase().contains(
                                query.trim().toLowerCase(),
                              ))
                            entry,
                      ];
                      if (entries.isEmpty) return const SizedBox.shrink();
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: DjlSpace.xl),
                          _ListHead('Continue your search', style: t.section),
                          for (final entry in entries)
                            RecentSearchRow(
                              entry: entry,
                              onTap: () => _restore(entry),
                              onRemove: () => recents.remove(entry),
                            ),
                        ],
                      );
                    },
                  ),
                if (places.isNotEmpty) ...[
                  const SizedBox(height: DjlSpace.xl),
                  _ListHead('Places we cover', style: t.section),
                  for (final place in places)
                    _PickerRow(
                      icon: TravelIcons.location,
                      title: place.city,
                      detail: place.detail,
                      onTap: () => _commit(place.city),
                    ),
                ] else if (widget.search.places.isEmpty &&
                    widget.search.placesFailed) ...[
                  // One quiet line where the places would be: typing still
                  // works (PM decision 134 (1), FAB-5).
                  const SizedBox(height: DjlSpace.xl),
                  Text(
                    trCopy(context, placesFailedLine),
                    style: t.callout.copyWith(color: t.secondary),
                  ),
                ],
              ],
            ),
          ),
          _PinnedAction(
            child: DjlPill(
              'Done',
              buttonKey: destinationDoneKey,
              large: true,
              expand: true,
              onPressed: _commit,
            ),
          ),
        ],
      ),
    );
  }
}

/// The verticals a recent search is kept for ([RecentSearch.vertical]).
abstract final class RecentVertical {
  static const hotel = 'hotel';
  static const flight = 'flight';
  static const car = 'car';
}

/// One recent search: its glyph, place and dates (and party), one button
/// that restores it, and a separate remove control ("Remove Toronto from
/// recent searches"). Explore's "Continue your search" and the destination
/// picker show it.
class RecentSearchRow extends StatelessWidget {
  const RecentSearchRow({
    required this.entry,
    required this.onTap,
    required this.onRemove,
    super.key,
  });

  final RecentSearch entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  /// "Sat, Feb 6 – Mon, Feb 8 · 2 guests": the dates and party as kept.
  static String detailOf(RecentSearch entry) {
    final end = entry.end;
    final party = entry.party;
    return [
      if (end == null) shortDay(entry.start) else dayRange(entry.start, end),
      if (party != null)
        switch (entry.vertical) {
          RecentVertical.flight =>
            party == 1 ? '1 passenger' : '$party passengers',
          _ => guestsLabel(party),
        },
    ].join(' · ');
  }

  /// "YYZ-BZE" (a route, or a one-way rental's counters) reads "YYZ to
  /// BZE"; any other place as kept.
  static String placeOf(RecentSearch entry) =>
      entry.vertical == RecentVertical.flight ||
          entry.vertical == RecentVertical.car
      ? entry.place.replaceFirst('-', ' to ')
      : entry.place;

  static TravelIconData iconOf(RecentSearch entry) => switch (entry.vertical) {
    RecentVertical.flight => TravelIcons.flight,
    RecentVertical.car => TravelIcons.car,
    _ => TravelIcons.hotel,
  };

  /// The room the remove control takes at the row's end.
  static const _removeWidth = 48.0;

  @override
  Widget build(BuildContext context) {
    final place = placeOf(entry);
    final detail = detailOf(entry);
    final remove = IconButton(
      tooltip: trCopy(context, 'Remove $place from recent searches'),
      onPressed: onRemove,
      icon: TravelIcon(
        TravelIcons.close,
        size: 18,
        color: DjlType.of(context).secondary,
        strokeWidth: 1.8,
      ),
    );
    Widget row({required bool stacked}) => _PickerRow(
      icon: iconOf(entry),
      title: place,
      detail: detail,
      semanticLabel: trCopy(context, '$place, $detail, recent search'),
      onTap: onTap,
      stacked: stacked,
      detailEnd: stacked ? _removeWidth : 0,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // The place takes the row's whole width, over its glyph and the
        // remove control, wherever a word of it would not fit whole beside
        // them (PM decision 132 (8)): "Vancouver" never breaks as
        // "Vancouve" / "r" at AX5. Only a word longer than the whole row is
        // set smaller (PM decision 124).
        final beside =
            constraints.maxWidth - _PickerRow.leadWidth - _removeWidth;
        final stacked =
            constraints.hasBoundedWidth &&
            !WordFit.fits(
              place,
              WordFit.resolve(context, _PickerRow.titleStyle(context)),
              beside,
              scaler: MediaQuery.textScalerOf(context),
              textDirection: Directionality.of(context),
            );
        if (!stacked) {
          return Row(
            children: [
              Expanded(child: row(stacked: false)),
              remove,
            ],
          );
        }
        return Stack(
          children: [
            row(stacked: true),
            PositionedDirectional(end: 0, bottom: 0, child: remove),
          ],
        );
      },
    );
  }
}

class _ListHead extends StatelessWidget {
  const _ListHead(this.text, {required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: DjlSpace.xs),
    // A list head keeps the 1.5x title cap (PM decision 124).
    child: Semantics(
      header: true,
      child: FitText.title(trCopy(context, text), style: style),
    ),
  );
}

/// A list row of a picker: a glyph on a Desk disc, the title and a caption,
/// one button. [stacked] sets the title on its own line across the row's
/// whole width, the glyph and the caption under it, the caption keeping
/// [detailEnd] clear at its end (a recent row's remove control).
class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
    this.semanticLabel,
    this.stacked = false,
    this.detailEnd = 0,
  });

  final TravelIconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;
  final String? semanticLabel;
  final bool stacked;
  final double detailEnd;

  /// The glyph's disc and the gap after it, before the title beside it.
  static const leadWidth = 40.0 + DjlSpace.sm;

  /// The title's style.
  static TextStyle titleStyle(BuildContext context) =>
      DjlType.of(context).geist(16.5, 640, height: 1.25);

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final disc = Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        color: DjlColor.desk,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: TravelIcon(
        icon,
        size: 18,
        color: DjlColor.ink,
        strokeWidth: TravelIcons.restStroke,
      ),
    );
    // "Sat, Feb 6 – Mon, Feb 8 · 2 guests", "Canada · 1 stay": units
    // together, each " · " held to the word before it (PM decisions 93, 112
    // and 124).
    final caption = KeptText(
      trCopy(context, detail),
      style: t.caption,
      plainWhenSafe: true,
    );
    return Pressable(
      onTap: onTap,
      semanticLabel: trCopy(context, semanticLabel ?? '$title, $detail'),
      pressedScale: DjlMotion.cardPressScale,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FitText(trCopy(context, title), style: titleStyle(context)),
                  const SizedBox(height: DjlSpace.xs),
                  Padding(
                    padding: EdgeInsetsDirectional.only(end: detailEnd),
                    child: Row(
                      children: [
                        disc,
                        const SizedBox(width: DjlSpace.sm),
                        Expanded(child: caption),
                      ],
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  disc,
                  const SizedBox(width: DjlSpace.sm),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          trCopy(context, title),
                          style: titleStyle(context),
                        ),
                        const SizedBox(height: 2),
                        caption,
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

/// The action pinned to the foot of a picker sheet, above the keyboard and
/// the home indicator, over a hairline.
class _PinnedAction extends StatelessWidget {
  const _PinnedAction({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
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
        child: child,
      ),
    ),
  );
}

/// The stay dates picker: Check-in and Check-out header fields (the end
/// being set is underlined in Ink), the months scrolling down from this one,
/// 44 pt days labelled with the full date and their role, today ringed,
/// days before today and beyond [stayHorizonDays] struck, then the pinned
/// summary ("Fri, Jan 8 – Sun, Jan 10 · 2 nights"), a stay-rule refusal in
/// place ("Choose a stay of 1 to 30 nights." keeps the selection) and
/// "Done · 2 nights". No prices in cells. Done stays pinned at every text
/// size and says the stay it applies; from 150% the header and the summary
/// scroll with the months (PM decisions 109 and 113).
///
/// Opened from Check-out, the next tap sets the check-out; from Check-in,
/// it sets the check-in and moves on to the check-out.
///
/// The sheet is titled "Dates" (PM decision 87): the header that names the
/// route, read first when it rises (mobile.md 7.1).
Future<void> showStayDatesPicker(
  BuildContext context,
  HotelSearchController search, {
  required bool checkOut,
}) => showTaskSheet<void>(
  context,
  title: datesSheetTitle,
  builder: (_) => _DatesPicker(search: search, settingCheckOut: checkOut),
);

/// The dates sheet's title (PM decision 87).
const datesSheetTitle = 'Dates';

class _DatesPicker extends StatefulWidget {
  const _DatesPicker({required this.search, required this.settingCheckOut});

  final HotelSearchController search;
  final bool settingCheckOut;

  @override
  State<_DatesPicker> createState() => _DatesPickerState();
}

class _DatesPickerState extends State<_DatesPicker> {
  late DateTime _start = widget.search.checkIn;
  late DateTime? _end = widget.search.checkOut;
  late bool _settingEnd = widget.settingCheckOut;
  ScrollController? _scroll;

  DateTime get _today => calendarDay(widget.search.clock());
  DateTime get _first => _today;
  DateTime get _last => addDays(_today, stayHorizonDays);

  List<DateTime> get _months {
    final first = DateTime(_first.year, _first.month);
    final last = DateTime(_last.year, _last.month);
    return [
      for (
        var month = first;
        !month.isAfter(last);
        month = DateTime(month.year, month.month + 1)
      )
        month,
    ];
  }

  @override
  void dispose() {
    _scroll?.dispose();
    super.dispose();
  }

  void _tap(DateTime day) {
    setState(() {
      final end = _end;
      if (!_settingEnd) {
        _start = day;
        if (end != null && !end.isAfter(day)) _end = null;
        _settingEnd = true;
      } else if (day.isAfter(_start)) {
        _end = day;
      } else {
        _start = day;
        _end = null;
      }
    });
  }

  void _commit() {
    widget.search.chooseRange(checkIn: _start, checkOut: _end!);
    Navigator.of(context).pop();
  }

  /// The day the sheet opens on: the check-out when it is being set in the
  /// check-in's month, otherwise the check-in.
  DateTime get _openDay {
    final end = _end;
    return _settingEnd &&
            end != null &&
            end.year == _start.year &&
            end.month == _start.month
        ? end
        : _start;
  }

  /// From 150% text the check-in's month opens under the floating fields.
  /// Where that leaves the day the sheet opens on below the end of the
  /// scroll (late in its month at AX5), the months move as little further
  /// as shows it whole, never so far that it passes under the fields, and
  /// the fields show again over them (as on the flight dates sheet). At
  /// every size the months then settle on a row boundary under the header
  /// or the fields, so no row opens cut through there (PM decision 134
  /// (1)).
  void _revealDay() {
    final scroll = _scroll;
    if (!mounted || scroll == null || !scroll.hasClients) return;
    // A check-in late in the last bookable month cannot open with its month
    // at the top: the months end first, and the opening offset lies past
    // the end of the scroll. Settle at the end at once, with no spring back
    // at open, and align the rows once the months are laid out there (PM
    // decision 134 (1); defect R11-T-1).
    final opened = scroll.position;
    if (opened.pixels > opened.maxScrollExtent) {
      opened.jumpTo(opened.maxScrollExtent);
      WidgetsBinding.instance.addPostFrameCallback((_) => _revealDay());
      WidgetsBinding.instance.scheduleFrame();
      return;
    }
    final found = _openDayBox();
    if (SheetScrollBody.pins(context)) {
      alignScrollToRows(context, scroll.position, keep: found);
      return;
    }
    RenderFloatingSheetFields? fields;
    void visit(Element element) {
      final widget = element.widget;
      if (widget is FloatingSheetFields) {
        final box = element.renderObject;
        if (box is RenderFloatingSheetFields) fields = box;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    final floating = fields;
    final header = floating?.child;
    if (found == null || floating == null || header == null) return;
    final viewport = RenderAbstractViewport.of(found);
    final position = scroll.position;
    final dayTop = viewport.getOffsetToReveal(found, 0).offset;
    final dayEnd = viewport.getOffsetToReveal(found, 1).offset;
    final target = math.min(
      math.min(dayEnd, dayTop - header.size.height),
      position.maxScrollExtent,
    );
    if (target <= position.pixels) {
      alignScrollToRows(context, position, keep: found);
      return;
    }
    position.jumpTo(target);
    floating.reveal();
    // Once the months are laid out where the jump put them, they settle
    // on a row boundary under the fields.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final scroll = _scroll;
      if (!mounted || scroll == null || !scroll.hasClients) return;
      alignScrollToRows(context, scroll.position, keep: _openDayBox());
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  /// The cell of the day the sheet opens on, found by the full date it
  /// reads.
  RenderBox? _openDayBox() {
    final spoken = spokenDay(_openDay);
    RenderBox? day;
    void visit(Element element) {
      if (day != null) return;
      final widget = element.widget;
      if (widget is Semantics &&
          (widget.properties.label?.startsWith(spoken) ?? false)) {
        final box = element.findRenderObject();
        if (box is RenderBox && box.hasSize) day = box;
        return;
      }
      element.visitChildren(visit);
    }

    context.visitChildElements(visit);
    return day;
  }

  /// The height one month takes in a column [width] wide, so the list opens
  /// on the check-in's month without building the months before it.
  double _monthHeight(BuildContext context, DateTime month, double width) {
    final t = DjlType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final lead = DateTime(month.year, month.month).weekday % 7;
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final rows = ((lead + days) / 7).ceil();
    final cell = RangeCalendar.dayHeight(context, width);
    // The month's heading takes two lines where it wraps (at AX5 on a
    // phone narrower than the 402 pt iPhone), so measure how many it takes
    // in the heading's room (the width less its 4 pt inset): a month the
    // sum leaves out of the count would open the sheet off the check-in's
    // month (defect found at the R11 merge).
    final heading = TextPainter(
      text: TextSpan(
        text: trCopy(context, monthTitle(month)),
        style: t.headline,
      ),
      textDirection: TextDirection.ltr,
      textScaler: scaler,
    )..layout(maxWidth: math.max(0, width - 4));
    final lines = heading.computeLineMetrics().length;
    heading.dispose();
    final title =
        math.max(1, lines) *
        scaler.scale(t.headline.fontSize!) *
        t.headline.height!;
    final weekdays = scaler.scale(12) * t.caption.height!;
    return title + 10 + weekdays + 6 + rows * cell + DjlSpace.lg;
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final end = _end;
    final nights = end == null ? null : daysBetween(_start, end);
    final refusal = end == null
        ? null
        : FieldRules.stayDates(_start, end, today: _today);
    final months = _months;
    final summary = end == null
        ? null
        : '${dayRange(_start, end)} · ${nightsLabel(nights!)}';
    // From 175% text the two fields collapse into the one summary line,
    // whose dates are still the fields (PM decision 109).
    final condensed = djlCondenses(context);
    final Widget fields = condensed
        ? RangeSummaryLine(
            start: RangeEnd(
              text: shortDay(_start),
              semanticLabel: trCopy(context, 'Check-in, ${humanDay(_start)}'),
              selected: !_settingEnd,
              onTap: () => setState(() => _settingEnd = false),
            ),
            end: RangeEnd(
              text: end == null ? '–' : shortDay(end),
              semanticLabel: trCopy(
                context,
                'Check-out, ${end == null ? 'not chosen' : humanDay(end)}',
              ),
              selected: _settingEnd,
              onTap: () => setState(() => _settingEnd = true),
            ),
            trailing: nights == null ? null : nightsLabel(nights),
            summary: summary,
            // The room of the widest stay a tap can give the line (PM
            // decision 134 (1), FAB-1): a stay longer than the rule allows
            // still shows its nights, up to the calendar's last day (135
            // (1)).
            widest: (
              start: widestPickerLabel,
              end: widestPickerLabel,
              trailing: nightsLabel(stayHorizonDays),
            ),
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _EndField(
                  label: 'Check-in',
                  day: _start,
                  selected: !_settingEnd,
                  onTap: () => setState(() => _settingEnd = false),
                ),
              ),
              const SizedBox(width: DjlSpace.sm),
              Expanded(
                child: _EndField(
                  label: 'Check-out',
                  day: end,
                  selected: _settingEnd,
                  onTap: () => setState(() => _settingEnd = true),
                ),
              ),
            ],
          );
    return LayoutBuilder(
      builder: (context, constraints) {
        // On a phone too narrow for seven day targets the months narrow
        // their side padding (PM decision 130 (2)).
        final side = RangeCalendar.sidePadding(
          context,
          constraints.maxWidth,
          DjlSpace.gutter,
        );
        final width = constraints.maxWidth - 2 * side;
        if (_scroll == null) {
          var offset = 0.0;
          for (final month in months) {
            if (month.year == _start.year && month.month == _start.month) {
              break;
            }
            offset += _monthHeight(context, month, width);
          }
          // The check-in's month opens at the top, under the months'
          // padding: below a pinned header (the months scroll under it), or
          // under the fields floating over the months before it, from 150%
          // text, as on the flight dates sheet (PM decision 130 (3)).
          _scroll = ScrollController(initialScrollOffset: offset);
          WidgetsBinding.instance.addPostFrameCallback((_) => _revealDay());
        }
        // Header, months, summary and footer make one scroll; the header and
        // the summary stay pinned below 150% text only (PM decision 109),
        // the footer with Done at every size (PM decision 113). From 150%
        // the fields scroll away with the months and float back in on a
        // scroll up, as on the flight dates sheet (PM decision 130 (3)).
        final summaryPinned = SheetScrollBody.pins(context);
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                DjlSpace.gutter,
                0,
                DjlSpace.gutter,
                DjlSpace.sm,
              ),
              // The fields keep the tallest room they have taken, so a day
              // tap that shortens them never moves the months or the day
              // just tapped (PM decision 134 (1)).
              child: KeepRoom(child: fields),
            ),
            const Hairline(),
          ],
        );
        return SheetScrollBody(
          controller: _scroll,
          pinFooter: true,
          header: summaryPinned ? header : null,
          slivers: [
            if (!summaryPinned)
              FloatingSheetFields(
                key: hotelDatesFieldsKey,
                revealAtStart: true,
                // Opaque, as the pinned fields are: the months pass under it.
                child: ColoredBox(color: DjlColor.paper, child: header),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(side, DjlSpace.md, side, 0),
              sliver: SliverList.builder(
                itemCount: months.length,
                itemBuilder: (context, index) => RangeCalendar(
                  months: [months[index]],
                  today: _today,
                  firstDay: _first,
                  lastDay: _last,
                  start: _start,
                  end: end,
                  onDay: _tap,
                ),
              ),
            ),
          ],
          summary: summary == null || condensed
              ? null
              : Semantics(
                  container: true,
                  liveRegion: true,
                  child: KeptText(
                    trCopy(context, summary),
                    semanticsLabel: trCopy(context, summary),
                    style: t.geist(15, 600, height: 1.35),
                  ),
                ),
          notices: AnimatedFieldMessage(refusal),
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if ((summary != null && !condensed && summaryPinned) ||
                  refusal != null)
                const SizedBox(height: DjlSpace.sm),
              DjlPill(
                nights == null ? 'Done' : 'Done · ${nightsLabel(nights)}',
                // Done says the stay it applies (PM decision 113) and the
                // rule that refuses it (PM decision 118).
                semanticsLabel: trCopy(
                  context,
                  spokenWithRules(
                    end == null
                        ? 'Done, check-in ${spokenDay(_start)}, check-out not '
                              'chosen'
                        : 'Done, ${spokenDay(_start)} to ${spokenDay(end)}, '
                              '${nightsLabel(nights!)}',
                    [?refusal],
                  ),
                ),
                buttonKey: datesDoneKey,
                large: true,
                expand: true,
                onPressed: end == null ? null : _commit,
              ),
            ],
          ),
        );
      },
    );
  }
}

/// One end of the stay in the dates sheet's header: its label over the
/// date, underlined in Ink while it is the end being set.
class _EndField extends StatelessWidget {
  const _EndField({
    required this.label,
    required this.day,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final DateTime? day;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final day = this.day;
    return Pressable(
      onTap: onTap,
      selected: selected,
      semanticLabel: trCopy(
        context,
        '$label, ${day == null ? 'not chosen' : humanDay(day)}',
      ),
      pressedScale: DjlMotion.cardPressScale,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      alignment: AlignmentDirectional.centerStart,
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.fast),
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: selected ? DjlColor.ink : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // "Check-in" never breaks at its hyphen (PM decision 109).
            FitText(
              trCopy(context, keepUnitsTogether(label)),
              style: t.ticketLabel,
            ),
            const SizedBox(height: 4),
            FitText(
              trCopy(
                context,
                day == null ? '–' : keepUnitsTogether(shortDay(day)),
              ),
              style: t.geist(18, 700, height: 1.2),
            ),
          ],
        ),
      ),
    );
  }
}

/// The guests picker: a medium sheet whose title tracks the count ("1
/// guest", "2 guests"), one stepper between 1 and 9 (the bounds disable
/// their buttons) and "Done". The count changes as the stepper moves, as a
/// draft: only "Done" (or Enter) applies it to the ticket; Close,
/// swipe-down, the scrim and Back keep the guests as they were (PM decision
/// 129 (1)). From a keyboard the stepper has focus when the sheet opens:
/// the arrow keys change the count and Enter applies it and closes the
/// sheet, which hands focus back to the Guests cell. No rooms or children:
/// the contract has neither.
///
/// It is the shell's content-sized (medium) task sheet (PM decision 87);
/// its title is the count, so it is the content's own heading.
///
/// Done stays pinned under the stepper at every text size and says the
/// count it keeps ("Done, 2 guests"; PM decision 113).
Future<void> showGuestsPicker(
  BuildContext context,
  HotelSearchController search,
) {
  // The sheet's draft, shared by the stepper and the pinned Done. It holds
  // no resources and is left to go with the sheet, whose closing animation
  // still listens to it after the route is popped.
  final draft = ValueNotifier<int>(search.guests);
  return showTaskSheet<void>(
    context,
    size: DjlSheetSize.medium,
    builder: (_) => _GuestsPicker(search: search, draft: draft),
    footer: (_) => _GuestsDone(search: search, draft: draft),
  );
}

/// Applies the guests [draft] to [search] and closes the sheet.
void _applyGuests(
  BuildContext context,
  HotelSearchController search,
  ValueNotifier<int> draft,
) {
  if (search.searching) return;
  search.setGuests(draft.value);
  Navigator.of(context).pop();
}

class _GuestsPicker extends StatefulWidget {
  const _GuestsPicker({required this.search, required this.draft});

  final HotelSearchController search;
  final ValueNotifier<int> draft;

  @override
  State<_GuestsPicker> createState() => _GuestsPickerState();
}

class _GuestsPickerState extends State<_GuestsPicker> {
  bool _ring = false;

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final draft = widget.draft;
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowUp ||
        key == LogicalKeyboardKey.arrowRight) {
      _step(draft.value + 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowDown ||
        key == LogicalKeyboardKey.arrowLeft) {
      _step(draft.value - 1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter ||
        key == LogicalKeyboardKey.space) {
      _applyGuests(context, widget.search, draft);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _step(int value) {
    if (widget.search.searching) return;
    if (value < HotelSearchController.minGuests ||
        value > HotelSearchController.maxGuests) {
      return;
    }
    TravelFeedback.selectionClick();
    widget.draft.value = value;
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    final draft = widget.draft;
    return ListenableBuilder(
      listenable: Listenable.merge([search, draft]),
      builder: (context, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            namesRoute: true,
            // Never smaller than the stepper's label under it (PM decision
            // 134 (1)).
            child: PickerTitle(guestsLabel(draft.value)),
          ),
          const SizedBox(height: DjlSpace.lg),
          Focus(
            autofocus: true,
            onKeyEvent: _key,
            onFocusChange: (focused) => setState(
              () => _ring =
                  focused &&
                  FocusManager.instance.highlightMode ==
                      FocusHighlightMode.traditional,
            ),
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(DjlRadius.control),
                border: Border.all(
                  color: _ring ? DjlColor.focus : Colors.transparent,
                  width: 2,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(DjlSpace.xs),
                child: DjlStepper(
                  label: trCopy(context, 'Guests'),
                  value: draft.value,
                  min: HotelSearchController.minGuests,
                  max: HotelSearchController.maxGuests,
                  describe: guestsLabel,
                  onChanged: search.searching
                      ? null
                      : (value) => draft.value = value,
                ),
              ),
            ),
          ),
          const SizedBox(height: DjlSpace.xl),
        ],
      ),
    );
  }
}

/// The guests picker's Done, pinned under the stepper: it applies the
/// draft, closes the sheet and says the count ("Done, 2 guests").
class _GuestsDone extends StatelessWidget {
  const _GuestsDone({required this.search, required this.draft});

  final HotelSearchController search;
  final ValueNotifier<int> draft;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([search, draft]),
    builder: (context, _) => DjlPill(
      'Done',
      semanticsLabel: trCopy(context, 'Done, ${guestsLabel(draft.value)}'),
      buttonKey: guestsDoneKey,
      large: true,
      expand: true,
      onPressed: search.searching
          ? null
          : () => _applyGuests(context, search, draft),
    ),
  );
}
