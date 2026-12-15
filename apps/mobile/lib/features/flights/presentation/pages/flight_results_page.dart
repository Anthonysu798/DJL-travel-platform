import 'package:djl_travel/core/i18n.dart';
import '../../../../core/app_services.dart';
import 'package:flutter/material.dart';

import 'package:djl_contracts/djl_contracts.dart';

import '../../../../core/app_router.dart';
import '../../../../core/clock.dart';
import '../widgets/destination.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../data/flights_repository.dart' show FlightSearch;
import 'flights_page.dart';

/// The fares a flight search answered, pushed from Explore
/// (`FlightResultsRoute`, `/flights/results`, docs/design/mobile.md 3.2 and
/// 6.8). The header's search stub opens the same ticket as a sheet,
/// prefilled; Back returns to Explore with the ticket unchanged, and the
/// results keep their state while detail is open.
///
/// Desk ground; the title "Flights from YYZ to BZE" (it never changes with
/// state); the chips "Refundable only" (a server re-search), "Nonstop" and
/// "Lowest total" (on the device), which never move; under them the notice
/// slot, the count (a polite live region) and the fare stub cards, which
/// rise in once, staggered, on first load.
///
/// States: a new search (from Explore's ticket or a board fare, which open
/// the results at once, PM decision 121, or from the sheet): the header and
/// the held chips over card-shaped skeletons read as "Searching flights",
/// the cards rising in when the answer lands; updating (a "Refundable only" re-search: the list
/// kept, dimmed, under the Ink progress line, the chip selected and focused,
/// toggles ignored); a failed re-search (the chip reverts, the notice with
/// Retry under the chips, Retry-After holding Retry, a 4xx without Retry);
/// a failed new search (its message with Retry, offline in the Warning
/// tone, under the reserved updating slot as on the hotel and car results,
/// PM decision 127 (6)); empty (the exact sentence and "Change search"); the end of the
/// list. PM decisions 25, 26, 30, 46 and 47 hold throughout.
class FlightResultsPage extends StatefulWidget {
  const FlightResultsPage({required this.search, super.key});

  final FlightSearchController search;

  @override
  State<FlightResultsPage> createState() => _FlightResultsPageState();
}

class _FlightResultsPageState extends State<FlightResultsPage> {
  final _refundableFocus = FocusNode();

  /// The search sheet is open over the results: a failed new search then
  /// shows its message in the sheet only.
  bool _editing = false;

  /// Cards rise in on the first list this page shows, never again (a filter
  /// re-search or a new search swaps them in place): the list it opened
  /// with, or the answer that replaces its first skeletons.
  bool _firstList = true;

  /// The route lines that have drawn since the last new search: each
  /// card's and skeleton's line draws once per search (mobile.md 4.6, PM
  /// decision 132 (14)).
  RouteDrawLedger _draws = RouteDrawLedger();

  /// The search [_draws] belongs to.
  FlightSearch? _drawsFor;

  /// Whether the skeletons showed at the last build, and whether they are
  /// fading out over the first answer that replaced them (PM decision 132
  /// (15)).
  bool _skeletons = false;
  bool _handOff = false;

  @override
  void dispose() {
    _refundableFocus.dispose();
    super.dispose();
  }

  Future<void> _editSearch() async {
    setState(() => _editing = true);
    await showTaskSheet<void>(
      context,
      builder: (sheetContext) => TravelScroll(
        children: [
          FlightSearchForm(
            search: widget.search,
            onListed: () => Navigator.of(sheetContext).pop(),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _editing = false);
  }

  /// Retry after a failed "Refundable only" re-search: focus goes back to
  /// the chip, whose state the new search answers.
  void _retryFilter(bool value) {
    focusChipInView(_refundableFocus);
    widget.search.toggleRefundable(value, announceFrom: context);
  }

  /// Follows a new search (not a filter re-search): its route lines draw
  /// afresh, and its skeletons hand over to its first cards.
  void _track(FlightSearchController search) {
    final skeletons = search.searching && !search.refining;
    if (skeletons && !identical(search.sent, _drawsFor)) {
      _drawsFor = search.sent;
      _draws = RouteDrawLedger();
    }
    if (skeletons) {
      _handOff = false;
    } else if (_skeletons && search.shown) {
      _handOff = true;
    }
    _skeletons = skeletons;
  }

  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: ListenableBuilder(
        listenable: Listenable.merge([search, search.retry]),
        builder: (context, _) {
          _track(search);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // From the unpin size the capsule scrolls with the list, Back
              // staying in the bar (PM decision 124).
              DjlNavBar(
                middle: SearchStub.scrolls(context) ? null : _stub(search),
              ),
              // Inset child by child: the chip row runs to the edges.
              Expanded(
                child: RouteDrawScope(
                  ledger: _draws,
                  child: TravelScroll(
                    bleed: true,
                    children: [
                      if (SearchStub.scrolls(context)) _stub(search).inList(),
                      ..._results(context, search),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The search as sent: origin and destination, the dates, the party.
  ({String origin, String destination, String dates, String party}) _sent(
    FlightSearchController search,
  ) {
    final sent = search.sent;
    final depart = sent?.depart ?? search.depart;
    final returnDate = sent == null
        ? (search.roundTrip ? search.returnDate : null)
        : sent.returnDate;
    return (
      origin: sent?.origin ?? search.origin,
      destination: sent?.destination ?? search.destination,
      dates: returnDate == null
          ? shortDay(depart)
          : dayRange(depart, returnDate),
      party: FlightSearchController.passengersLabel(
        sent?.passengers ?? search.passengers,
      ),
    );
  }

  SearchStub _stub(FlightSearchController search) {
    final sent = _sent(search);
    return SearchStub(
      title: '${sent.origin} → ${sent.destination}',
      subtitle: '${sent.dates} · ${sent.party}',
      semanticLabel:
          'Edit search: ${sent.origin} to ${sent.destination}, '
          '${sent.dates.replaceAll(' – ', ' to ')}, ${sent.party}',
      onTap: _editSearch,
    );
  }

  List<Widget> _results(BuildContext context, FlightSearchController search) {
    final t = DjlType.of(context);
    final sent = _sent(search);
    final api = AppScope.maybeOf(context)?.discovery;
    final city = api == null
        ? destinationName(sent.destination)
        : api.cityFor(sent.destination) ?? search.airportName(sent.destination);
    final offers = search.visible;
    final shown = search.shown;
    final message = search.message;
    final failed = !_editing && search.offers == null && message != null;
    // The chips and the reserved slot stay through a new search, its
    // answer and its failure, so nothing under them moves.
    final filters = offers != null || search.searching || failed;
    if (shown && offers!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _firstList) _firstList = false;
      });
    }
    return [
      DestinationPhoto(
        code: sent.destination,
        child: Container(
          alignment: AlignmentDirectional.bottomStart,
          constraints: BoxConstraints(
            minHeight: MediaQuery.sizeOf(context).height < 690 ? 94 : 135,
          ),
          padding: const EdgeInsets.fromLTRB(18, 50, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (city != null)
                Text(
                  trCopy(context, city),
                  style: t.geist(
                    31,
                    740,
                    height: 1.12,
                    trackingEm: -.033,
                    color: DjlColor.onInk,
                  ),
                ),
              const SizedBox(height: 5),
              Semantics(
                header: true,
                namesRoute: true,
                child: Text(
                  trCopy(
                    context,
                    'Flights from ${sent.origin} to ${sent.destination}',
                  ),
                  style: t.geist(
                    city == null ? 22 : 16,
                    590,
                    trackingEm: -.01,
                    color: DjlColor.onInk,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: DjlSpace.md),
      // The filters stay on screen (keyed, so the same chips) while
      // "Refundable only" searches again: a screen reader keeps its focus
      // on the chip it just toggled instead of losing it with the list.
      // Nothing above them changes height meanwhile, so the chip keeps its
      // place on screen too (PM decision 46). One row that scrolls sideways
      // at a fixed height (PM decision 108): the toggles, then the sort.
      // They are there, held, over a new search's skeletons and over its
      // failure too, so nothing under them moves (PM decision 121).
      if (filters)
        FullBleed(
          key: const ValueKey('flight-filters'),
          child: ChipRow(
            chips: [
              if (api != null && search.sent != null)
                ListenableBuilder(
                  listenable: api,
                  builder: (context, _) {
                    final trip = search.sent!;
                    final cabin = (trip.cabin ?? 'Economy')
                        .toLowerCase()
                        .replaceAll(' ', '_');
                    final start = calendarDate(trip.depart);
                    final end = trip.returnDate == null
                        ? null
                        : calendarDate(trip.returnDate!);
                    final active = api.watches
                        .where(
                          (w) =>
                              w.origin == trip.origin &&
                              w.destination == trip.destination &&
                              w.startDate == start &&
                              w.endDate == end &&
                              w.guests == trip.passengers &&
                              w.cabin == cabin,
                        )
                        .firstOrNull;
                    return DjlChip(
                      label: trCopy(
                        context,
                        active == null ? 'Watch fare' : 'Watching fare',
                      ),
                      selected: active != null,
                      held: search.searching,
                      onSelected: (_) async {
                        if (!api.signedIn) {
                          await AppNavigator.push(context, const SignInRoute());
                          if (!context.mounted || !api.signedIn) return;
                        }
                        final result = active == null
                            ? await api.watch(
                                FareWatchRequest(
                                  origin: trip.origin,
                                  destination: trip.destination,
                                  startDate: start,
                                  endDate: end,
                                  cabin: cabin,
                                  guests: trip.passengers,
                                ),
                              )
                            : await api.unwatch(active.id);
                        if (context.mounted && (!result || active == null)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                trCopy(
                                  context,
                                  result
                                      ? 'Fare changes of 5% or more appear in Notifications.'
                                      : 'Couldn’t update. Please retry.',
                                ),
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
              DjlChip(
                focusNode: _refundableFocus,
                label: trCopy(context, 'Refundable only'),
                selected: search.refundable,
                // Held, not disabled, while it searches again or waits
                // (decisions 25 and 47): it keeps focus, a toggle is ignored.
                held: search.searching || search.retry.waiting,
                onSelected: (value) =>
                    search.toggleRefundable(value, announceFrom: context),
              ),
              DjlChip(
                label: trCopy(context, 'Nonstop'),
                selected: search.nonstop,
                onSelected: search.setNonstop,
              ),
              DjlChip(
                label: trCopy(context, 'Lowest total'),
                selected: search.lowestFirst,
                onSelected: search.setLowestFirst,
              ),
            ],
          ),
        ),
      // The reserved slot under the chips (mobile.md 4.6, 6.6), as on the
      // hotel and car results: the 2 pt Ink line runs in it while
      // "Refundable only" searches again, and it keeps its height at rest,
      // so nothing moves when it starts or ends (PM decision 129 (2)).
      if (filters) ...[
        const SizedBox(height: DjlSpace.sm),
        UpdatingLine(updating: search.refining),
      ],
      // A failed re-search sits under the filter row, never above it, so
      // the chip does not move when it appears or goes (PM decision 46).
      if (search.filterFailure case final failure?)
        FilterSearchFailure(
          message: failure.message,
          wait: search.retry,
          onRetry: failure.retry == null
              ? null
              : () => _retryFilter(failure.retry!),
        ),
      // A new search from the sheet that failed: its message stays in the
      // sheet while it is open, and here once it is closed, with Retry
      // unless the server refused the request itself. It sits under the
      // same reserved updating slot as on the hotel and car results, so the
      // three verticals space it alike (PM decision 127 (6)).
      if (failed) ...[
        Padding(
          padding: const EdgeInsets.only(top: DjlSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InlineNotice(
                message,
                tone: search.messageOffline ? DjlTone.warning : DjlTone.error,
                icon: search.messageOffline ? TravelIcons.offline : null,
                retryHeld: search.messageRetryable,
                onRetry: search.messageRetryable && !search.retry.waiting
                    ? search.search
                    : null,
                footer: search.messageRetryable
                    ? RetryWait(search.retry)
                    : null,
              ),
              if (!search.messageRetryable) RetryWait(search.retry),
            ],
          ),
        ),
      ],
      // A new search from the sheet: card-shaped skeletons, one polite
      // status.
      if (search.searching && !search.refining) const _Searching(),
      // The result count is a polite live region: it is read once the new
      // search answers, without moving focus. A filter re-search keeps the
      // previous count and list on screen until it answers (PM decision
      // 30).
      if (shown)
        // The count and the cards; over the first answer after the
        // skeletons, the skeletons fade out where they were while the cards
        // rise in under them (PM decision 132 (15)).
        Stack(
          key: const ValueKey('flight-shown'),
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _shown(context, search, offers!),
            ),
            if (_handOff)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: HandOffFade(
                  onDone: () {
                    if (mounted) setState(() => _handOff = false);
                  },
                  child: const _Searching(),
                ),
              ),
          ],
        ),
    ];
  }

  /// The count and the fares (or the empty answer).
  List<Widget> _shown(
    BuildContext context,
    FlightSearchController search,
    List<Offer> offers,
  ) {
    return [
      const SizedBox(height: DjlSpace.lg),
      Semantics(
        container: true,
        liveRegion: true,
        // As tall as the widest count's line, whatever this count reads, so
        // the first fare lands where the first skeleton was (PM decision
        // 134 (2)).
        child: ReserveRoom(
          reserve: _countLine(context, count: _skeletonCount, refining: false),
          child: _countLine(
            context,
            count: search.countLabel!,
            refining: search.refining,
          ),
        ),
      ),
      const SizedBox(height: DjlSpace.sm),
      UpdatingResults(
        key: const ValueKey('flight-results'),
        updating: search.refining,
        // The line and the caption above say it; the list only dims.
        indicator: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (offers.isEmpty)
              _Empty(search: search, onChangeSearch: _editSearch)
            else ...[
              for (final (index, offer) in offers.indexed) ...[
                if (index > 0) const SizedBox(height: DjlSpace.md),
                _RiseIn(
                  key: ValueKey(offer.id),
                  index: index,
                  enabled: _firstList,
                  child: FlightResult(
                    offer: offer,
                    drawRoute: true,
                    onTap: () =>
                        AppNavigator.push(context, OfferDetailsRoute(offer)),
                  ),
                ),
              ],
              _EndOfList(onChangeSearch: _editSearch),
            ],
          ],
        ),
      ),
    ];
  }
}

/// The count line: the count and the visible "Updating results" while
/// "Refundable only" searches again, the page's one such node, keeping its
/// room at rest so the line never reflows (PM decision 129 (2), as on the
/// hotel results).
Widget _countLine(
  BuildContext context, {
  required String count,
  required bool refining,
}) => Wrap(
  spacing: DjlSpace.xs,
  crossAxisAlignment: WrapCrossAlignment.end,
  children: [
    Text(
      trCopy(context, count),
      style: DjlType.of(context).geist(17, 700, height: 1.3),
    ),
    UpdatingCaption(updating: refining),
  ],
);

/// A count as wide as any answer's (three digits): a new search's
/// skeletons keep the room of the count line it makes ([ReserveRoom]), and
/// the count line keeps it too, so the line takes as many lines whatever
/// the count reads and the first fare lands where the first skeleton was
/// (PM decision 134 (2)).
const _skeletonCount = '000 fares';

/// The first search's loading state: three card-shaped skeletons, there
/// from the first frame of the pushed page (PM decision 132 (15)), each
/// route line drawing in once from the left as it first paints (mobile.md
/// 4.6), read as one polite status, "Searching flights".
class _Searching extends StatelessWidget {
  const _Searching();

  @override
  Widget build(BuildContext context) => SkeletonGroup(
    child: Padding(
      padding: const EdgeInsets.only(top: DjlSpace.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // The count line's room, kept empty, so the first fare lands where
          // the first skeleton was (PM decision 134 (2)).
          ReserveRoom(
            reserve: _countLine(
              context,
              count: _skeletonCount,
              refining: false,
            ),
            child: const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: DjlSpace.sm),
          Semantics(
            container: true,
            liveRegion: true,
            label: trCopy(context, 'Searching flights'),
            excludeSemantics: true,
            child: Column(
              children: [
                for (var i = 0; i < 3; i++) ...[
                  if (i > 0) const SizedBox(height: DjlSpace.md),
                  _FareSkeleton(drawKey: ('skeleton', i)),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// A skeleton shaped like a fare stub card: the two times and codes with
/// the route line between, then the money stub. Only the blocks sweep; the
/// document and the stub keep their own grounds.
class _FareSkeleton extends StatelessWidget {
  const _FareSkeleton({required this.drawKey});

  /// Its route line's [RouteLine.drawKey].
  final Object drawKey;

  @override
  Widget build(BuildContext context) {
    Widget end(CrossAxisAlignment align) => Skeleton(
      child: Column(
        crossAxisAlignment: align,
        children: const [
          SkeletonBlock(width: 64, height: 24, radius: 8),
          SizedBox(height: 6),
          SkeletonBlock(width: 36, height: 12),
          SizedBox(height: 5),
          SkeletonBlock(width: 58, height: 11),
        ],
      ),
    );
    return DjlDocument(
      padding: const EdgeInsets.all(DjlSpace.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
            child: Row(
              children: [
                end(CrossAxisAlignment.start),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: RouteLine(
                      height: 14,
                      endRings: false,
                      drawIn: true,
                      drawKey: drawKey,
                    ),
                  ),
                ),
                end(CrossAxisAlignment.end),
              ],
            ),
          ),
          const DjlStub(
            child: Skeleton(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBlock(width: 120),
                        SizedBox(height: 8),
                        SkeletonBlock(width: 160, height: 12),
                      ],
                    ),
                  ),
                  SkeletonBlock(width: 88, height: 22, radius: 8),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Recovery stays on the current route, with no fabricated fare estimates.
class _Empty extends StatelessWidget {
  const _Empty({required this.search, required this.onChangeSearch});
  final FlightSearchController search;
  final VoidCallback onChangeSearch;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final held = search.searching || search.retry.waiting;
    final current = search.sent?.depart ?? search.depart;
    final today = calendarDay(search.clock());
    final dates =
        [for (int delta = -2; delta <= 2; delta++) addDays(current, delta)]
            .where(
              (day) =>
                  !day.isBefore(today) &&
                  !day.isAfter(search.lastDepartDay) &&
                  (!search.roundTrip ||
                      (day.isBefore(search.returnDate) &&
                          !search.returnDate.isAfter(
                            search.lastReturnDay(day),
                          ))),
            )
            .toList();
    final filtered = search.hasRestrictions;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          trCopy(
            context,
            'No flights match. Remove a filter or choose different dates and airports.',
          ),
          style: t.geist(16, 460, height: 1.4, color: t.secondary),
        ),
        if (filtered) ...[
          const SizedBox(height: 18),
          DjlPill(
            'Clear filters',
            onPressed: held ? null : search.clearRestrictions,
            expand: true,
            large: true,
          ),
        ],
        if (dates.length > 1) ...[
          const SizedBox(height: 24),
          Text(
            trCopy(context, 'Try a nearby date'),
            style: t.geist(20, 690, trackingEm: -.02),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, c) {
              final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
              final cell = (c.maxWidth - 8 * (dates.length - 1)) / dates.length;
              final width = cell
                  .clamp(54.0 * scale.clamp(1, 3), 96.0 * scale.clamp(1, 3))
                  .toDouble();
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final day in dates) ...[
                      if (day != dates.first) const SizedBox(width: 8),
                      _DayButton(
                        day: day,
                        width: width,
                        selected: DateUtils.isSameDay(day, current),
                        onPressed: held ? null : () => search.searchDay(day),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ],
        const SizedBox(height: 22),
        DjlPill(
          'Change search',
          tone: PillTone.outline,
          expand: true,
          large: true,
          icon: TravelIcons.edit,
          onPressed: onChangeSearch,
        ),
      ],
    );
  }
}

class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.day,
    required this.width,
    required this.selected,
    required this.onPressed,
  });
  final DateTime day;
  final double width;
  final bool selected;
  final VoidCallback? onPressed;
  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final parts = shortDay(day).split(', ');
    final minor = selected ? DjlColor.onLemon : t.secondary;
    return Pressable(
      semanticLabel: trCopy(context, spokenDay(day)),
      selected: selected,
      selectionClick: true,
      borderRadius: BorderRadius.circular(14),
      onTap: selected ? null : onPressed,
      child: AnimatedContainer(
        duration: DjlMotion.of(context, DjlMotion.state),
        curve: DjlMotion.ease,
        width: width,
        padding: const EdgeInsets.symmetric(vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: selected ? DjlColor.lemon : DjlColor.paper,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              trCopy(context, parts.first),
              style: t.geist(13, 540, color: minor),
            ),
            Text(trCopy(context, '${day.day}'), style: t.geist(22, 730)),
            Text(
              trCopy(context, parts.last.split(' ').first),
              style: t.geist(13, 540, color: minor),
            ),
          ],
        ),
      ),
    );
  }
}

/// The end of the list: a hairline and "Change search".
class _EndOfList extends StatelessWidget {
  const _EndOfList({required this.onChangeSearch});

  final VoidCallback onChangeSearch;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DjlSpace.xl),
    child: Column(
      children: [
        const Hairline(),
        const SizedBox(height: DjlSpace.md),
        DjlPill(
          'Change search',
          tone: PillTone.outline,
          onPressed: onChangeSearch,
        ),
      ],
    ),
  );
}

/// A card's first-load entrance: it rises 8 pt and fades in over 320 ms,
/// 50 ms after the card before it (six at most). Under reduced motion it
/// fades with no stagger. Cards that arrive later (a re-search, a new
/// sort) appear in place.
class _RiseIn extends StatefulWidget {
  const _RiseIn({
    required this.index,
    required this.enabled,
    required this.child,
    super.key,
  });

  final int index;
  final bool enabled;
  final Widget child;

  @override
  State<_RiseIn> createState() => _RiseInState();
}

class _RiseInState extends State<_RiseIn> with SingleTickerProviderStateMixin {
  late final AnimationController _enter;
  late final bool _animates =
      widget.enabled && widget.index < DjlMotion.staggerMax;

  @override
  void initState() {
    super.initState();
    final delay = DjlMotion.stagger * widget.index;
    _enter = AnimationController(
      vsync: this,
      duration: DjlMotion.enter + delay,
      value: _animates ? 0 : 1,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_animates && _enter.isDismissed) _enter.forward();
  }

  @override
  void dispose() {
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_animates) return widget.child;
    final reduce = DjlMotion.reduced(context);
    final total = _enter.duration!.inMicroseconds;
    final start = reduce
        ? 0.0
        : (DjlMotion.stagger * widget.index).inMicroseconds / total;
    final curve = CurvedAnimation(
      parent: _enter,
      curve: Interval(start, 1, curve: DjlMotion.ease),
    );
    return AnimatedBuilder(
      animation: curve,
      child: widget.child,
      builder: (context, child) => Opacity(
        opacity: curve.value,
        child: Transform.translate(
          offset: Offset(0, reduce ? 0 : DjlMotion.rise * (1 - curve.value)),
          child: child,
        ),
      ),
    );
  }
}
