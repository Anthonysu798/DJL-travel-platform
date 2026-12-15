import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../../../../core/app_router.dart';
import '../../../../core/app_services.dart';
import '../../../../core/cancellation.dart';
import '../../../../core/clock.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/field_error.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart'
    show TravelScroll, money;
import '../../../../ui/ui.dart';
import '../../data/cars_repository.dart';
import '../widgets/car_kind_view.dart';
import '../widgets/car_labels.dart';
import '../widgets/car_sheets.dart';
import 'car_search_controller.dart';

export 'car_search_controller.dart'
    show CarFilters, CarSearchController, CarSort;

/// The rental car search ticket on Explore. "Search cars" pushes the cars it
/// answers as their own route (`CarResultsRoute`, docs/design/mobile.md
/// 3.2); a refused field (also one the server names) or a failed search
/// stays here, under the field or the ticket.
///
/// The search lives in [controller], which Explore owns; shown alone (a test,
/// a deep link) the page keeps its own.
class CarsPage extends StatefulWidget {
  const CarsPage({
    required this.repository,
    this.clock = systemClock,
    this.controller,
    super.key,
  });
  final CarsRepository repository;
  final Clock clock;
  final CarSearchController? controller;

  @override
  State<CarsPage> createState() => _CarsPageState();
}

class _CarsPageState extends State<CarsPage> {
  late final CarSearchController? _owned = widget.controller == null
      ? CarSearchController(repository: widget.repository, clock: widget.clock)
      : null;

  CarSearchController get _search => widget.controller ?? _owned!;

  @override
  void dispose() {
    _owned?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TravelScroll(
      children: [
        CarSearchForm(
          search: _search,
          onListed: () => AppNavigator.push(context, CarResultsRoute(_search)),
        ),
      ],
    );
  }
}

/// The Cars search form ("Rent a car", mobile.md 6.9, Explore C): full-width
/// rows for the pick-up counter, the one-way switch and the drop-off
/// counter, the pick-up and drop-off dates and times (each opening the
/// dates and times sheet) with the rental days between them and the
/// counters' local time, and the driver age; then the full-width Ink
/// "Search cars".
///
/// States: filled (every row has a value), invalid (the failing cell's
/// Error ring and its exact sentence under it, focus moved there), locked
/// (a search is running: the cells ignore taps and the action shows its
/// progress) and Retry-After (the action waits with its countdown under
/// it). Explore shows it, and so does the results' search sheet, both on
/// the same [search].
///
/// On Explore ([onSent]) a search that passes the ticket's checks opens its
/// results at once and every answer shows there (PM decision 121): the
/// ticket keeps "Searching cars" until the results cover it, shows no
/// failure notice of its own (a refusal that names a field still rings it),
/// and keeps a running Retry-After on its action.
class CarSearchForm extends StatefulWidget {
  const CarSearchForm({
    required this.search,
    this.onListed,
    this.onSent,
    super.key,
  });

  final CarSearchController search;

  /// A new search answered with cars: the sheet over the results closes
  /// over them (and a ticket shown alone pushes them).
  final VoidCallback? onListed;

  /// A new search was sent: Explore opens its results at once (PM decision
  /// 121). With it, [onListed] is not called.
  final VoidCallback? onSent;

  @override
  State<CarSearchForm> createState() => _CarSearchFormState();
}

/// The car form's landmark, at its head or on Explore's cove.
const carLandmark = 'Rent a car';

/// The ticket action's label at rest.
const carSearchLabel = 'Search cars';

/// The ticket action's label while a new search from the ticket runs.
const carSearchingLabel = 'Searching cars';

class _CarSearchFormState extends State<CarSearchForm> {
  final _dropoffFocus = FocusNode();
  final _pickupDateFocus = FocusNode();
  final _dropoffDateFocus = FocusNode();
  final _ageFocus = FocusNode();

  Map<String, FocusNode> get _focus => {
    'dropoff': _dropoffFocus,
    'pickupWhen': _pickupDateFocus,
    'dropoffWhen': _dropoffDateFocus,
    'driverAge': _ageFocus,
  };

  @override
  void dispose() {
    _dropoffFocus.dispose();
    _pickupDateFocus.dispose();
    _dropoffDateFocus.dispose();
    _ageFocus.dispose();
    super.dispose();
  }

  Future<void> _chooseCounter({required bool pickup}) async {
    final search = widget.search;
    final selected = await AppNavigator.push(
      context,
      CounterPickerRoute(
        title: pickup ? 'Pick-up location' : 'Drop-off location',
        counters: pickup ? search.repository.counters : search.oneWayCounters,
      ),
    );
    if (!mounted || selected == null) return;
    search.chooseCounter(pickup: pickup, code: selected);
  }

  Future<void> _chooseDates({required bool pickup, required bool times}) =>
      showRentalDatesSheet(
        context,
        widget.search,
        pickup: pickup,
        times: times,
      );

  Future<void> _chooseAge() => showDriverAgeSheet(context, widget.search);

  Future<void> _submit() async {
    final search = widget.search;
    final onSent = widget.onSent;
    final sending = search.search(focus: _focus);
    // Sent (the ticket's checks passed): the results open now.
    if (onSent != null && search.searching) onSent();
    final listed = await sending;
    if (listed && onSent == null && mounted) widget.onListed?.call();
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    return ListenableBuilder(
      listenable: Listenable.merge([search, search.errors]),
      builder: (context, _) {
        final offers = search.offers;
        // The results opening over Explore: the ticket stays as it was sent
        // until they cover it (PM decision 121).
        final opening = search.opening;
        final busy = (search.searching && !search.refining) || opening;
        if (HomeSearchTheme.of(context)) {
          final locked = search.searching || opening;
          final different = search.differentDropoff;
          final band = search.driverAge;
          Widget date(bool pickup) {
            final day = pickup ? search.pickupDate : search.dropoffDate;
            final time = pickup ? search.pickupTime : search.dropoffTime;
            final label = trCopy(context, pickup ? 'Pick-up' : 'Return');
            return CompactField(
              trCopy(context, shortDay(day)),
              caption: '$label · $time',
              spoken: '$label, ${trCopy(context, humanDay(day))}, $time',
              icon: pickup || djlStacks(context) ? TravelIcons.calendar : null,
              inset: !pickup,
              focus: pickup ? _pickupDateFocus : _dropoffDateFocus,
              onTap: locked
                  ? null
                  : () => _chooseDates(pickup: pickup, times: false),
            );
          }

          return ListenableBuilder(
            listenable: search.retry,
            builder: (context, _) => CompactSearch(
              location: CompactSearch.pair(
                context,
                CompactField(
                  '${search.pickup.code} · ${search.pickup.label}',
                  caption: 'Pick-up',
                  icon: TravelIcons.location,
                  onTap: locked ? null : () => _chooseCounter(pickup: true),
                ),
                Row(
                  children: [
                    const SizedBox(width: 10),
                    Expanded(
                      child: CompactField(
                        different
                            ? search.dropoff.code
                            : trCopy(context, 'Same location return'),
                        caption: 'Drop-off location',
                        focus: _dropoffFocus,
                        onTap: locked || search.oneWayCounters.isEmpty
                            ? null
                            : () async {
                                final code = await AppNavigator.push(
                                  context,
                                  CounterPickerRoute(
                                    title: 'Drop-off location',
                                    counters: search.oneWayCounters,
                                  ),
                                );
                                if (!mounted || code == null) return;
                                search.setDifferentDropoff(true);
                                search.chooseCounter(pickup: false, code: code);
                              },
                      ),
                    ),
                    if (different)
                      IconButton(
                        tooltip: trCopy(context, 'Same location return'),
                        onPressed: locked
                            ? null
                            : () => search.setDifferentDropoff(false),
                        icon: const TravelIcon(TravelIcons.close, size: 16),
                      ),
                  ],
                ),
              ),
              dates: CompactSearch.pair(context, date(true), date(false)),
              party: CompactField(
                '${trCopy(context, "Driver age")} · ${band == null ? trCopy(context, "Choose") : CarLabels.driverAge(band)}',
                icon: TravelIcons.account,
                chevron: true,
                focus: _ageFocus,
                onTap: locked ? null : _chooseAge,
              ),
              label: busy ? carSearchingLabel : carSearchLabel,
              busy: busy,
              onSubmit: locked || search.retry.waiting ? null : _submit,
              error:
                  search.errors['dropoff'] ??
                  search.errors['pickupWhen'] ??
                  search.errors['dropoffWhen'] ??
                  search.errors['driverAge'],
              footer: opening ? null : RetryWait(search.retry),
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SearchTicket(
              landmark: carLandmark,
              locked: search.searching || opening,
              face: _face(context),
              stubLead: _driverAge(context),
              action: ListenableBuilder(
                listenable: search.retry,
                builder: (context, _) => Semantics(
                  liveRegion: busy,
                  // The full-width action that ends the form.
                  child: DjlPill(
                    // A filter re-search keeps the label: the longer
                    // "Searching" text can wrap at large text sizes, and
                    // the taller button would push the chip the traveler
                    // just tapped down the screen (PM decision 46).
                    // "Updating results" on the list says what is
                    // happening then.
                    busy ? carSearchingLabel : carSearchLabel,
                    // The action keeps the height of its longer label, so
                    // "Searching cars" wrapping at large text never grows
                    // it by a line mid-search.
                    reserveLabels: const [carSearchLabel, carSearchingLabel],
                    icon: TravelIcons.search,
                    large: true,
                    expand: true,
                    busy: busy,
                    onPressed:
                        search.searching || opening || search.retry.waiting
                        ? null
                        : _submit,
                  ),
                ),
              ),
              // The reason Search is paused shows under it whenever the
              // wait holds it (PM decisions 121 and 129 (5)). While results
              // are listed the wait is also shown (and announced) under
              // Show more, so this copy stays silent there. A failed filter
              // re-search shows its wait beside its own Retry, under the
              // filters (PM decision 46), so this copy stays out only while
              // the results cover the ticket; once the ticket is in front
              // again (Back to Explore, or the search sheet over the
              // results) its held action keeps the running countdown.
              // Nothing joins it while the results opening cover the
              // ticket.
              footer:
                  !opening &&
                      (search.filterFailure == null ||
                          (ModalRoute.isCurrentOf(context) ?? true))
                  ? RetryWait(
                      search.retry,
                      announce: offers == null || search.searching,
                    )
                  : null,
            ),
            // On Explore the results show every answer; the ticket shows
            // none.
            if (widget.onSent == null &&
                search.message != null &&
                (offers == null || search.searching)) ...[
              const SizedBox(height: DjlSpace.sm),
              carFailureNotice(search),
            ],
          ],
        );
      },
    );
  }

  List<Widget> _face(BuildContext context) {
    final search = widget.search;
    final errors = search.errors;
    final locked = search.searching;
    final canOneWay = search.oneWayCounters.isNotEmpty;
    final t = DjlType.of(context);
    final codeStyle = t.geist(22, 700, height: 1.15, trackingEm: -.01);
    return [
      TicketCell(
        label: 'Pick-up',
        value: search.pickup.code,
        detail: search.pickup.label,
        spokenValue: '${search.pickup.code}, ${search.pickup.label}',
        icon: TravelIcons.location,
        valueStyle: codeStyle,
        onTap: locked ? null : () => _chooseCounter(pickup: true),
      ),
      const SizedBox(height: DjlSpace.xxs),
      _OneWaySwitch(
        value: search.differentDropoff,
        subtitle: canOneWay
            ? 'Same country only. A one-way fee applies.'
            : 'One-way rentals are not offered from this location.',
        onChanged: locked || !canOneWay ? null : search.setDifferentDropoff,
      ),
      _Reveal(
        // Under reduced motion the cell crossfades in and out at
        // DjlMotion.fast, with no size animation (mobile.md 6.9, PM
        // decision 129 (6)).
        child: AnimatedSwitcher(
          duration: DjlMotion.reduced(context)
              ? DjlMotion.fast
              : DjlMotion.status,
          child: search.differentDropoff
              ? Column(
                  key: const ValueKey('dropoff-shown'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: DjlSpace.xxs),
                    TicketCell(
                      label: 'Drop-off',
                      value: search.dropoff.code,
                      detail: search.dropoff.label,
                      spokenValue:
                          '${search.dropoff.code}, ${search.dropoff.label}',
                      icon: TravelIcons.location,
                      valueStyle: codeStyle,
                      focusNode: _dropoffFocus,
                      error: errors['dropoff'],
                      onTap: locked
                          ? null
                          : () => _chooseCounter(pickup: false),
                    ),
                    FieldError(errors['dropoff']),
                  ],
                )
              : const SizedBox(
                  key: ValueKey('dropoff-hidden'),
                  width: double.infinity,
                ),
        ),
      ),
      const TicketSeam(),
      _RentalWhen(
        search: search,
        pickupDateFocus: _pickupDateFocus,
        dropoffDateFocus: _dropoffDateFocus,
        onDates: locked
            ? null
            : (pickup, {required times}) =>
                  _chooseDates(pickup: pickup, times: times),
      ),
    ];
  }

  Widget _driverAge(BuildContext context) {
    final search = widget.search;
    final band = search.driverAge;
    final error = search.errors['driverAge'];
    // The form's last row, at its full width.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TicketCell(
          label: 'Driver age',
          value: band == null ? null : CarLabels.driverAge(band),
          placeholder: 'Choose',
          spokenValue: band == null
              ? null
              : '${CarLabels.driverAge(band)}, ${CarLabels.driverAgeWords(band.value)}',
          icon: TravelIcons.account,
          next: band == null,
          focusNode: _ageFocus,
          error: error,
          onTap: search.searching ? null : _chooseAge,
        ),
        FieldError(error),
      ],
    );
  }
}

/// A failed search or page, in the region that failed: [search]'s mapped
/// sentence in the Error tone, or, when the connection was interrupted, in
/// the Warning tone with the wifi-off glyph (mobile.md 6.15).
Widget carFailureNotice(CarSearchController search) {
  final offline = search.messageOffline;
  return InlineNotice(
    search.message!,
    tone: offline ? DjlTone.warning : DjlTone.error,
    icon: offline ? TravelIcons.offline : null,
  );
}

/// Grows or shrinks to [child] in 200 ms; under reduced motion it follows
/// at once (an [AnimatedSize] with no duration would re-lay itself out),
/// and only the crossfade inside it runs.
class _Reveal extends StatelessWidget {
  const _Reveal({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (DjlMotion.reduced(context)) return child;
    return AnimatedSize(
      duration: DjlMotion.status,
      curve: DjlMotion.ease,
      alignment: Alignment.topCenter,
      child: child,
    );
  }
}

/// The one-way control: "Return to a different location" with its subtitle
/// and the platform switch, one row that toggles from anywhere on it and
/// reads as one switch. Disabled (null [onChanged]) where one-way rentals
/// are not offered, and while a search runs.
class _OneWaySwitch extends StatelessWidget {
  const _OneWaySwitch({
    required this.value,
    required this.subtitle,
    required this.onChanged,
  });

  final bool value;
  final String subtitle;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final onChanged = this.onChanged;
    final enabled = onChanged != null;
    return MergeSemantics(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged(!value) : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: DjlSpace.target(context)),
          child: Padding(
            // On the gutter at both ends, as the rows' words are.
            padding: const EdgeInsets.symmetric(
              horizontal: TicketCell.edge,
              vertical: 6,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trCopy(context, 'Return to a different location'),
                        style: t.geist(
                          15.5,
                          600,
                          height: 1.3,
                          color: enabled ? DjlColor.ink : t.secondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(trCopy(context, subtitle), style: t.caption),
                    ],
                  ),
                ),
                const SizedBox(width: DjlSpace.sm),
                Switch.adaptive(value: value, onChanged: onChanged),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The rental's dates and times on the ticket (PM decisions 84 and 108,
/// mobile.md 6.4): the pick-up and the drop-off on the route line the hotel
/// and flight tickets use, "Sat, Feb 6 · 10:00" · "3 days" · "Tue, Feb 9 ·
/// 10:00", each end its date cell over its time cell (each opens the dates
/// and times sheet), with the counter-hours sentence said once beneath the
/// line. A one-way drop-off at another counter names that counter's local
/// time under it. A refused date or time shows its exact sentence under the
/// line.
///
/// From 130% text, or when the two ends and the day count do not fit side
/// by side, the ends stack with the day count between them on a short
/// dashed rule, and the hours sentence once beneath both ends (PM decision
/// 125), never between them. Either way it reads in one order: pick-up date
/// and time, the day count, the hours sentence, then the drop-off date and
/// time (and its counter's place).
class _RentalWhen extends StatelessWidget {
  const _RentalWhen({
    required this.search,
    required this.pickupDateFocus,
    required this.dropoffDateFocus,
    required this.onDates,
  });

  final CarSearchController search;
  final FocusNode pickupDateFocus;
  final FocusNode dropoffDateFocus;

  /// Opens the dates and times sheet on the pick-up or the drop-off, from
  /// a date cell or a time cell ([times]).
  final void Function(bool pickup, {required bool times})? onDates;

  /// The gap on each side of the day count on the line.
  static const _tagGap = DjlSpace.xxs;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final errors = search.errors;
    final oneWay =
        search.differentDropoff && search.dropoff.code != search.pickup.code;
    final days = search.request.rentalDays;
    final tag = days != null && days >= 1
        ? RouteTag(CarLabels.days(days))
        : null;
    final pickup = _End(
      noun: 'Pick-up',
      date: search.pickupDate,
      time: search.pickupTime,
      focusNode: pickupDateFocus,
      message: errors['pickupWhen'],
      timeMarked: search.timeRuleShown(pickup: true),
      onTap: onDates == null
          ? null
          : ({required times}) => onDates!(true, times: times),
    );
    final dropoff = _End(
      noun: 'Drop-off',
      date: search.dropoffDate,
      time: search.dropoffTime,
      focusNode: dropoffDateFocus,
      message: errors['dropoffWhen'],
      timeMarked: search.timeRuleShown(pickup: false),
      onTap: onDates == null
          ? null
          : ({required times}) => onDates!(false, times: times),
    );
    Widget ordered(double order, Widget child) =>
        Semantics(sortKey: OrdinalSortKey(order), child: child);
    final hours = ordered(
      4,
      Padding(
        padding: const EdgeInsets.fromLTRB(
          TicketCell.edge,
          6,
          TicketCell.edge,
          0,
        ),
        // "(Toronto time)" stays whole and "07:00–23:00" never splits at its
        // dash; it reads as the exact sentence (PM decisions 93 and 95).
        child: KeptText(
          trCopy(context, counterHoursSentence(search.pickup)),
          semanticsLabel: trCopy(context, counterHoursSentence(search.pickup)),
          style: t.caption,
          binding: KeptBinding.sentence,
          plainWhenSafe: true,
        ),
      ),
    );
    final place = oneWay
        ? ordered(
            7,
            Padding(
              padding: const EdgeInsets.fromLTRB(
                TicketCell.edge,
                4,
                TicketCell.edge,
                0,
              ),
              child: KeptText(
                trCopy(context, counterPlaceSentence(search.dropoff)),
                semanticsLabel: trCopy(
                  context,
                  counterPlaceSentence(search.dropoff),
                ),
                style: t.caption,
                binding: KeptBinding.sentence,
                plainWhenSafe: true,
              ),
            ),
          )
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            djlStacks(context) ||
            !_fits(context, constraints.maxWidth, pickup, dropoff, tag);
        final Widget layout;
        if (stacked) {
          layout = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ...pickup.stacked(first: 1),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(
                  TicketCell.edge,
                  6,
                  0,
                  0,
                ),
                child: ordered(
                  3,
                  Row(
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 34,
                        child: CustomPaint(painter: _DashPainter()),
                      ),
                      const SizedBox(width: DjlSpace.xs),
                      if (tag != null) Flexible(child: tag),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: DjlSpace.xs),
              ...dropoff.stacked(first: 5),
              // Once, beneath both ends, never between them (PM decisions
              // 108 and 125); it keeps its place in the reading order.
              hours,
              ?place,
            ],
          );
        } else {
          layout = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: pickup.column(first: 1)),
                  if (tag != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: _tagGap),
                      child: ordered(3, tag),
                    )
                  else
                    const SizedBox(width: _tagGap * 2),
                  Expanded(child: dropoff.column(first: 5, end: true)),
                ],
              ),
              pickup.error(2.5, pickup.message),
              dropoff.error(6.5, dropoff.message),
              hours,
              ?place,
            ],
          );
        }
        // Its own semantics container, so the order above holds among its
        // parts whatever the geometry says (the drop-off date sits beside
        // the pick-up date on the line).
        return Semantics(
          container: true,
          explicitChildNodes: true,
          child: layout,
        );
      },
    );
  }

  /// Whether both ends, each as wide as its widest label or value, fit
  /// beside the day count in [width] without wrapping a word.
  static bool _fits(
    BuildContext context,
    double width,
    _End pickup,
    _End dropoff,
    RouteTag? tag,
  ) {
    final t = DjlType.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String text, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: trCopy(context, text), style: style),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final width = painter.width;
      painter.dispose();
      return width;
    }

    double end(_End stop) =>
        [
          measure(stop.dateLabel, t.ticketLabel),
          measure(stop.timeLabel, t.ticketLabel),
          measure(shortDay(stop.date), _End.valueStyle(t)),
          measure(stop.time, _End.valueStyle(t)),
        ].reduce(math.max) +
        _End.cellInset;
    final middle = tag == null
        ? _tagGap * 2
        : measure(tag.text, RouteTag.textStyle(t)) +
              RouteTag.padding.horizontal +
              _tagGap * 2;
    final each = (width - middle) / 2;
    return end(pickup) <= each && end(dropoff) <= each;
  }
}

/// One end of the rental on the ticket: its date cell ("Pick-up date ·
/// Sat, Feb 6, 2027") over its time cell ("Pick-up time · 10:00"), both
/// opening the dates and times sheet. The time cell keeps its existing key
/// (mobile.md 8.10), never its value, so it keeps keyboard focus after a
/// time is chosen (PM decision 71).
class _End {
  const _End({
    required this.noun,
    required this.date,
    required this.time,
    required this.focusNode,
    required this.message,
    required this.onTap,
    this.timeMarked = false,
  });

  final String noun;
  final DateTime date;
  final String time;
  final FocusNode focusNode;

  /// The end's refusal, the exact rule sentence, or null.
  final String? message;

  /// Whether [message] is about this end's time too (a past pick-up time,
  /// PM decision 132 (11)): the time cell is then marked as well as the
  /// date.
  final bool timeMarked;

  /// Opens the dates and times sheet, from the time cell when [times].
  final void Function({required bool times})? onTap;

  String get dateLabel => '$noun date';
  String get timeLabel => '$noun time';

  /// A ticket cell's value style, and the room its padding and ring take.
  static TextStyle valueStyle(DjlType t) => t.geist(20, 720, height: 1.2);
  static const cellInset = 6.0 * 2 + 1.5 * 2;

  TicketCell dateCell({bool end = false}) => TicketCell(
    label: dateLabel,
    value: shortDay(date),
    spokenValue: humanDay(date),
    focusNode: focusNode,
    error: message,
    end: end,
    onTap: onTap == null ? null : () => onTap!(times: false),
  );

  TicketCell timeCell({bool end = false}) => TicketCell(
    key: ValueKey('$noun-time'),
    label: timeLabel,
    value: time,
    error: timeMarked ? message : null,
    end: end,
    onTap: onTap == null ? null : () => onTap!(times: true),
  );

  /// On the line: the date over the time, at the line's [end] for the
  /// drop-off; read in the order [first], [first] + 1.
  Widget column({required double first, bool end = false}) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Semantics(
        sortKey: OrdinalSortKey(first),
        child: dateCell(end: end),
      ),
      Semantics(
        sortKey: OrdinalSortKey(first + 1),
        child: timeCell(end: end),
      ),
    ],
  );

  /// The end's refusal under it, read in the order [order] while it shows
  /// (no node, and no empty stop for a screen reader, while it does not).
  /// A rule that appears (from Done or from Search) is announced and
  /// scrolled clear of the floating tab bar (PM decision 132 (10)).
  Widget error(double order, String? message) => Semantics(
    sortKey: message == null ? null : OrdinalSortKey(order),
    child: TicketAlert(message: message, child: FieldError(message)),
  );

  /// Stacked: the date over the time, then the end's refusal; read in the
  /// order [first], [first] + 1.
  List<Widget> stacked({required double first}) => [
    Semantics(sortKey: OrdinalSortKey(first), child: dateCell()),
    const SizedBox(height: DjlSpace.xxs),
    Semantics(sortKey: OrdinalSortKey(first + 1), child: timeCell()),
    error(first + 1.5, message),
  ];
}

/// The short dashed rail between the two stops.
class _DashPainter extends CustomPainter {
  const _DashPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DjlColor.control
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    final x = size.width / 2;
    for (var y = 3.0; y < size.height - 3; y += 7) {
      canvas.drawLine(
        Offset(x, y),
        Offset(x, (y + 3.5).clamp(0, size.height - 3)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_DashPainter oldDelegate) => false;
}

/// One car in the results, a car stub card (mobile.md 6.9): the labelled
/// class placeholder on a Desk panel (PM decision 61: no vehicle artwork
/// this release), the vehicle with "or similar" lighter, the spec glyph row
/// and the mileage line, the rental company and counter, the exact tier
/// line in its tone, and the money stub: "Rental total", the days and the
/// daily rate, and the total. The whole card is one button whose label
/// carries every visible field.
class CarResult extends StatelessWidget {
  const CarResult({required this.offer, required this.onTap, super.key});
  final Offer offer;
  final VoidCallback onTap;

  /// The tone of [offer]'s tier line at [now]: free in Success; late and an
  /// ended tier in Warning; prepaid and none neutral.
  static TierTone toneOf(Offer offer, DateTime now) {
    if (offer.refundable != true) return TierTone.none;
    final status = cancellationStatusOf(offer.details);
    if (status != null && hasEnded(status, now)) return TierTone.ended;
    if (status == null && legacyDeadlineEnded(offer.details, now)) {
      return TierTone.ended;
    }
    return switch (status?.tierValue) {
      CancellationTier.late => TierTone.late,
      CancellationTier.fee => TierTone.fee,
      CancellationTier.none => TierTone.none,
      _ => TierTone.free,
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final car = carDetailsOf(offer.details);
    final now = nowIn(context);
    final total = money(offer.totalMinor, offer.currency);
    final tier = carResultCancellation(offer, now: now);
    final (vehicle, caveat) = CarLabels.vehicleName(offer.title);
    final className = car == null
        ? null
        : CarLabels.vehicleClass(car.vehicleClass);
    final specs = car == null
        ? const <(TravelIconData, String)>[]
        : CarSpecRow.specsOf(car);
    final mileage = car == null ? null : CarLabels.mileage(car);
    final days = car == null ? null : CarLabels.days(car.rentalDays);
    final rate = '${money(offer.unitMinor, offer.currency)} a day';
    final label = [
      offer.title,
      ?className,
      for (final (_, spec) in specs) spec,
      ?mileage,
      offer.subtitle,
      tier,
      days == null ? '$total total' : '$total total · $days',
      if (car != null) rate,
    ].join(', ');
    final specStyle = t.geist(14, 520, height: 1.3);
    return Pressable.card(
      onTap: onTap,
      semanticLabel: trCopy(context, label),
      child: DjlDocument(
        padding: const EdgeInsets.all(DjlSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (className != null)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 18),
                decoration: BoxDecoration(
                  color: DjlColor.desk,
                  borderRadius: BorderRadius.circular(DjlRadius.inner),
                ),
                child: Column(
                  children: [
                    TravelIcon(
                      TravelIcons.car,
                      size: 40,
                      color: t.secondary,
                      strokeWidth: 1.3,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      trCopy(context, className),
                      textAlign: TextAlign.center,
                      style: t.geist(
                        13.5,
                        620,
                        height: 1.3,
                        color: t.secondary,
                      ),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: trCopy(context, vehicle),
                          style: t.cardTitle,
                        ),
                        if (caveat != null)
                          TextSpan(
                            text: trCopy(context, ' $caveat'),
                            style: t.geist(16, 450, color: t.secondary),
                          ),
                      ],
                    ),
                  ),
                  if (specs.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        for (final (icon, spec) in specs)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              LineGlyph(
                                icon,
                                size: 16,
                                line: specStyle,
                                color: DjlColor.ink,
                                strokeWidth: TravelIcons.restStroke,
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  trCopy(context, spec),
                                  style: specStyle,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ],
                  if (mileage != null) ...[
                    const SizedBox(height: 6),
                    Text(trCopy(context, mileage), style: t.caption),
                  ],
                  const SizedBox(height: DjlSpace.xs),
                  Text(
                    trCopy(context, offer.subtitle),
                    style: t.geist(14, 500, height: 1.35, color: t.secondary),
                  ),
                  const SizedBox(height: DjlSpace.xs),
                  TierLine(tier, tier: toneOf(offer, now)),
                ],
              ),
            ),
            _CarMoney(
              total: total,
              caption: days == null ? null : '$days · $rate',
            ),
          ],
        ),
      ),
    );
  }
}

/// The card's money stub: "Rental total" and the days and daily rate on the
/// left, the total on the right; from 130% text the total drops under its
/// labels, left-aligned. An amount is never cut.
class _CarMoney extends StatelessWidget {
  const _CarMoney({required this.total, this.caption});

  final String total;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          trCopy(context, 'Rental total'),
          style: t.geist(15, 650, height: 1.3),
        ),
        // "3 days · USD 39.00 a day", its units kept together (PM decision
        // 93); the card reads its own sentence.
        if (caption case final caption?)
          KeptText(trCopy(context, caption), style: t.caption),
      ],
    );
    final amount = Amount(total, figure: t.figM);
    return DjlStub(
      child: djlStacks(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                labels,
                const SizedBox(height: DjlSpace.xs),
                amount,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: labels),
                const SizedBox(width: DjlSpace.sm),
                amount,
              ],
            ),
    );
  }
}
