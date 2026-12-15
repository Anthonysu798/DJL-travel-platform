import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../../../../core/deadline_watch.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart' show TravelScroll;
import '../../../../ui/ui.dart';
import '../../../../ui/shell/shell.dart';
import '../../data/cars_repository.dart';
import '../../domain/rental_rules.dart';
import '../widgets/car_details.dart';
import '../widgets/car_labels.dart';
import '../widgets/car_sheets.dart';
import 'car_search_controller.dart';
import 'cars_page.dart';

/// The cars a rental search answered, pushed from Explore
/// (`CarResultsRoute`, `/cars/results`, docs/design/mobile.md 3.2 and 6.9).
///
/// In reading order: Back and the search stub (which opens the same ticket
/// as a sheet, prefilled), the title "Rental cars at" and the pick-up counter,
/// the class rail, the chips "Free cancellation only", "Automatic",
/// "Manual", "Sort" and "Filters", the notice of a failed re-search, the
/// count, the car stub cards and "Show more cars". Back returns to Explore
/// with the ticket unchanged, and the results keep their state while a
/// car's details are open.
///
/// "Free cancellation only" is the server re-search with refundable=true,
/// re-checked on the device clock (PM decision 45), under the shared keep,
/// revert and Retry rules (decisions 30, 46, 47): nothing above the chips
/// changes height while it runs or fails, so the chip never moves. As on
/// the hotel results, its 2 pt Ink line runs in the reserved slot under the
/// chips, above the count, and "Updating results" shows beside the count
/// (PM decision 125).
///
/// A new search (from Explore's ticket, which opens the results at once,
/// PM decision 121, or from the sheet) keeps the title, the class rail and
/// the held chips over three card-shaped skeletons that match the hotel and
/// flight ones (PM decision 125); the cards rise in when the answer lands.
/// Its failure shows under the chips with Retry (none for a refusal of the
/// request itself), the Retry-After countdown or the offline Warning; a
/// refusal that names a field of the ticket shows its sentence with "Change
/// search"; none found shows the empty state.
class CarResultsPage extends StatefulWidget {
  const CarResultsPage({required this.search, super.key});

  final CarSearchController search;

  @override
  State<CarResultsPage> createState() => _CarResultsPageState();
}

class _CarResultsPageState extends State<CarResultsPage> {
  final _freeFocus = FocusNode();

  /// The search sheet is open over the results: a failed new search then
  /// shows its message in the sheet only.
  bool _editing = false;

  /// The first results have risen in; later lists and pages appear at once.
  bool _entered = false;

  /// Whether the skeletons showed at the last build, and whether they are
  /// fading out over the first answer that replaced them, as on the hotel
  /// and flight results (PM decision 132 (15)).
  bool _skeletons = false;
  bool _handOff = false;

  /// Follows a new search's skeletons, so they hand over to its first
  /// cars.
  void _track(CarSearchController search) {
    final skeletons = search.searching && !search.refining;
    if (skeletons) {
      _handOff = false;
    } else if (_skeletons && search.offers != null) {
      _handOff = true;
    }
    _skeletons = skeletons;
  }

  @override
  void dispose() {
    _freeFocus.dispose();
    super.dispose();
  }

  Future<void> _editSearch() async {
    setState(() => _editing = true);
    await showTaskSheet<void>(
      context,
      builder: (sheetContext) => TravelScroll(
        children: [
          CarSearchForm(
            search: widget.search,
            onListed: () => Navigator.of(sheetContext).pop(),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _editing = false);
  }

  /// Retry after a failed "Free cancellation only" re-search: focus goes
  /// back to the chip, whose state the new search answers.
  void _retryFilter(bool value) {
    focusChipInView(_freeFocus);
    widget.search.toggleFreeOnly(value, announceFrom: context);
  }

  // The results are rebuilt when a card's deadline passes, also while the
  // page is covered by the car's details: a list read before the deadline
  // and shown again after it (Back from the details) reads "Free
  // cancellation has ended." instead of the free promise (PM decision 19),
  // and "Free cancellation only" no longer keeps that car.
  @override
  Widget build(BuildContext context) {
    final search = widget.search;
    return Scaffold(
      backgroundColor: DjlColor.desk,
      body: ListenableBuilder(
        listenable: search,
        builder: (context, _) {
          _track(search);
          final offers = search.offers;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // From the unpin size the capsule scrolls with the list, Back
              // staying in the bar (PM decision 124).
              DjlNavBar(
                middle: SearchStub.scrolls(context) ? null : _stub(search),
              ),
              Expanded(
                child: DeadlineWatch(
                  clock: search.clock,
                  instants: [
                    for (final offer in offers ?? const <Offer>[])
                      cardDeadline(offer),
                  ],
                  builder: (context) => _page(context, offers),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  SearchStub _stub(CarSearchController search) {
    final request = search.sent ?? search.request;
    final route = request.dropoff.code == request.pickup.code
        ? request.pickup.code
        : '${request.pickup.code} → ${request.dropoff.code}';
    final from = '${shortDay(request.pickupDate)}, ${request.pickupTime}';
    final to = '${shortDay(request.dropoffDate)}, ${request.dropoffTime}';
    return SearchStub(
      title: route,
      subtitle: '${carStubStamp(from)} → ${carStubStamp(to)}',
      semanticLabel: 'Edit search: $route, $from to $to',
      onTap: _editSearch,
    );
  }

  Widget _page(BuildContext context, List<Offer>? offers) {
    final search = widget.search;
    final shown = offers == null
        ? null
        : search.filters.apply(
            offers,
            now: effectiveNow(context, search.clock()),
          );
    // Set again by _results when the count is on screen.
    search.countShown = null;
    final searchingAnew = search.searching && !search.refining;
    // A new search that failed, or that the server refused for a field of
    // the ticket: its message stays in the sheet while it is open, and
    // shows here once it is closed.
    final settled = !_editing && offers == null && !search.searching;
    final failed = settled && search.message != null;
    final refusal = settled ? search.refusal : null;
    // The class row, the chips and the reserved slot stay through a new
    // search, its answer and its failure, as on the hotel results, so
    // nothing under them moves.
    final filters = offers != null || search.searching || failed;
    // Inset child by child: the class rail and the chip row run to the
    // edges.
    return TravelScroll(
      bleed: true,
      children: [
        if (SearchStub.scrolls(context)) _stub(search).inList(),
        // While a Retry-After wait holds the search (a failed next page),
        // the reason shows right under the search stub, above the results,
        // as it did beside the Search button; the copy under Show more
        // announces it. A failed filter re-search shows its wait beside its
        // own Retry, and this copy stays out, so nothing above the chips
        // grows (PM decision 46).
        if (offers != null && search.filterFailure == null)
          RetryWait(search.retry, announce: false),
        _heading(context),
        if (filters || refusal != null)
          ..._filters(context, offers, searchingAnew: searchingAnew),
        // A failed re-search sits under the filter row, never above it, so
        // the chip does not move when it appears or goes (PM decision 46).
        // A lost connection reads in the Warning tone with the wifi-off
        // glyph, as every offline region does (mobile.md 6.15).
        if (search.filterFailure case final failure?)
          FilterSearchFailure(
            message: failure.message,
            offline: failure.offline,
            wait: search.retry,
            onRetry: failure.retry == null
                ? null
                : () => _retryFilter(failure.retry!),
          ),
        if (failed) _failure(search),
        if (refusal != null) _Refusal(message: refusal, onChange: _editSearch),
        if (searchingAnew)
          ..._searching(context)
        // A "Free cancellation only" re-search keeps the previous count,
        // filters and list on screen until it answers (PM decision 30).
        else if (offers != null && shown != null)
          // Over the first answer after the skeletons, the skeletons fade
          // out where they were while the cars rise in under them, so no
          // frame between them is empty (PM decision 132 (15)).
          Stack(
            key: const ValueKey('car-shown'),
            clipBehavior: Clip.none,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Each part stays its own node for screen readers, as it
                  // was as its own list item (the count, the cars, the
                  // "Loading more cars" line).
                  for (final part in _results(context, offers, shown))
                    Semantics(container: true, child: part),
                ],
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _searching(context),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  /// A new search that failed, in the notice slot under the chips: Retry
  /// inside unless the server refused the request itself, held with the
  /// countdown while a Retry-After wait runs (mobile.md 6.6 and 6.9).
  Widget _failure(CarSearchController search) {
    final offline = search.messageOffline;
    final retryable = search.messageRetryable;
    return Padding(
      padding: const EdgeInsets.only(top: DjlSpace.sm),
      child: ListenableBuilder(
        listenable: search.retry,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InlineNotice(
              search.message!,
              tone: offline ? DjlTone.warning : DjlTone.error,
              icon: offline ? TravelIcons.offline : null,
              retryHeld: retryable,
              onRetry: retryable && !search.retry.waiting
                  ? search.search
                  : null,
              footer: retryable ? RetryWait(search.retry) : null,
            ),
            if (!retryable) RetryWait(search.retry),
          ],
        ),
      ),
    );
  }

  /// "Rental cars at Toronto Pearson Airport": the pick-up of the listed
  /// cars, or, while a new search from the sheet runs, of that search (as
  /// the search stub shows it).
  String _title() {
    final search = widget.search;
    final newSearch = search.searching && !search.refining;
    final request = newSearch
        ? search.sent ?? search.request
        : search.searched ?? search.sent ?? search.request;
    return 'Rental cars at ${request.pickup.label}';
  }

  /// The results title: the screen's heading and the route's name, read
  /// after Back and the search stub.
  Widget _heading(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DjlSpace.xs),
    child: Semantics(
      header: true,
      namesRoute: true,
      child: FitText.title(
        trCopy(context, _title()),
        style: DjlType.of(context).title1,
      ),
    ),
  );

  /// The filters under the title, in reading order: the class rail and the
  /// chips, then the reserved 2 pt slot where a "Free cancellation only"
  /// re-search runs its Ink line, as on the hotel results (PM decision
  /// 125). The rail lists the classes of the loaded cars. While no list is
  /// shown the Filters chip is held: its sheet counts the loaded cars.
  List<Widget> _filters(
    BuildContext context,
    List<Offer>? offers, {
    required bool searchingAnew,
  }) {
    final search = widget.search;
    final filters = search.filters;
    final details = [
      for (final offer in offers ?? const <Offer>[])
        carDetailsOf(offer.details),
    ].whereType<CarDetails>().toList();
    final options = CarFilterOptions.of(details, filters);
    return [
      const SizedBox(height: DjlSpace.md),
      FullBleed(
        child: _ClassRail(
          classes: options.classes,
          selected: filters.vehicleClass,
          onSelected: (value) =>
              search.setFilters(filters.copyWith(vehicleClass: () => value)),
        ),
      ),
      const SizedBox(height: DjlSpace.xs),
      // The chips stay on screen (keyed, so the same controls) while "Free
      // cancellation only" searches again: a screen reader keeps its focus
      // on the chip it just toggled instead of losing it with the list.
      // Nothing above them changes height meanwhile, so the chip keeps its
      // place on screen too (PM decision 46). One row that scrolls sideways
      // at a fixed height (PM decision 108): the toggles, Sort, then
      // Filters.
      FullBleed(
        key: const ValueKey('car-filters'),
        child: ChipRow(
          chips: [
            DjlChip(
              label: trCopy(context, 'Free cancellation only'),
              focusNode: _freeFocus,
              selected: search.freeOnly,
              held: search.searching,
              onSelected: (value) =>
                  search.toggleFreeOnly(value, announceFrom: context),
            ),
            for (final (value, label) in const [
              ('automatic', 'Automatic'),
              ('manual', 'Manual'),
            ])
              // One single-choice pair: choosing the selected one again
              // means any transmission.
              DjlChip(
                label: trCopy(context, label),
                selected: filters.transmission == value,
                onSelected: (_) => search.setFilters(
                  filters.copyWith(
                    transmission: () =>
                        filters.transmission == value ? null : value,
                  ),
                ),
              ),
            DjlChip(
              label: trCopy(context, 'Sort'),
              selected: filters.sort != CarSort.recommended,
              onSelected: (_) => showCarSortSheet(context, search),
            ),
            DjlChip(
              label: trCopy(context, 'Filters'),
              selected:
                  filters.vehicleClass != null ||
                  filters.supplier != null ||
                  filters.minSeats != null,
              held: searchingAnew || offers == null,
              onSelected: (_) => showCarFiltersSheet(context, search),
            ),
          ],
        ),
      ),
      // The reserved slot under the chips (mobile.md 4.6, 6.6): the 2 pt Ink
      // line runs in it while "Free cancellation only" searches again, and
      // it keeps its height at rest, so nothing moves when it starts or
      // ends.
      const SizedBox(height: DjlSpace.sm),
      UpdatingLine(updating: search.refining),
    ];
  }

  /// A new search: three card-shaped skeletons hold the list's place under
  /// the header from the pushed page's first frame, read once as "Searching
  /// cars", as the hotel and flight ones are (PM decisions 125 and 132
  /// (15)).
  ///
  /// The count line's room ("000 cars · YYZ · 3 days", as it will wrap) is
  /// kept empty above them, so the first car lands where the first
  /// skeleton was (PM decision 134 (2)).
  List<Widget> _searching(BuildContext context) => [
    const SizedBox(height: DjlSpace.lg),
    ReserveRoom(
      reserve: _countLine(
        context,
        count: _skeletonCount,
        basis: _basis(widget.search.sent ?? widget.search.request),
        refining: false,
      ),
      child: const SizedBox(width: double.infinity),
    ),
    const SizedBox(height: 14),
    const _SearchingCars(),
  ];

  /// "YYZ · 3 days" for a same-location rental, "YYZ to YVR · 3 days" for
  /// a one-way one (PM decision 129 (6)); null while the days are unknown.
  static String? _basis(RentalRequest? request) =>
      request != null && request.rentalDays != null
      ? '${carResultsPlace(request)} · '
            '${CarLabels.days(request.rentalDays!)}'
      : null;

  /// The count line: the count and, sharing one slot sized to the longer
  /// of the two so the line never reflows (as on the hotel results), the
  /// basis and the visible "Updating results" while a filter re-search
  /// runs. The caption is the page's one "Updating results" node; the
  /// basis keeps its place in the reading order meanwhile.
  static Widget _countLine(
    BuildContext context, {
    required String count,
    required String? basis,
    required bool refining,
  }) {
    final t = DjlType.of(context);
    return Wrap(
      spacing: DjlSpace.xs,
      runSpacing: 2,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        // The count is a polite live region: it is read once a search
        // answers, without moving focus.
        Semantics(
          liveRegion: true,
          child: Text(
            trCopy(context, count),
            style: t.geist(17, 700, height: 1.3),
          ),
        ),
        Stack(
          children: [
            if (basis != null)
              Visibility(
                visible: !refining,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                maintainSemantics: true,
                child: KeptText(
                  trCopy(context, basis),
                  style: t.geist(15, 450, height: 1.35, color: t.secondary),
                  plainWhenSafe: true,
                ),
              ),
            UpdatingCaption(updating: refining),
          ],
        ),
      ],
    );
  }

  List<Widget> _results(
    BuildContext context,
    List<Offer> offers,
    List<Offer> shown,
  ) {
    final search = widget.search;
    final searched = search.searched;
    final count = shown.length == 1 ? '1 car' : '${shown.length} cars';
    search.countShown = count;
    final animate = !_entered;
    if (animate) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _entered = true;
      });
    }
    return [
      const SizedBox(height: DjlSpace.lg),
      // As tall as the widest count's line, whatever this count reads, so
      // the first car lands where the first skeleton was (PM decision 134
      // (2)).
      ReserveRoom(
        reserve: _countLine(
          context,
          count: _skeletonCount,
          basis: _basis(searched),
          refining: false,
        ),
        child: _countLine(
          context,
          count: count,
          basis: _basis(searched),
          refining: search.refining,
        ),
      ),
      UpdatingResults(
        key: const ValueKey('car-results'),
        updating: search.refining,
        // The line and the caption above say it; the list only dims.
        indicator: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (shown.isEmpty) ...[
              const SizedBox(height: 14),
              _NoMatch(onChange: _editSearch),
            ],
            for (final (index, offer) in shown.indexed) ...[
              const SizedBox(height: 14),
              _Rise(
                key: ValueKey('rise-${offer.id}'),
                index: index,
                animate: animate && index < DjlMotion.staggerMax,
                child: CarResult(
                  key: ValueKey(offer.id),
                  offer: offer,
                  onTap: () => openCarDetails(context, offer),
                ),
              ),
            ],
            ..._more(),
          ],
        ),
      ),
    ];
  }

  /// The next-page control under the results, and a failed page's message.
  List<Widget> _more() {
    final search = widget.search;
    return [
      if (search.message != null) ...[
        const SizedBox(height: 14),
        carFailureNotice(search),
      ],
      if (search.loadingMore) ...[
        const SizedBox(height: DjlSpace.lg),
        const LinearProgressIndicator(
          semanticsLabel: 'Loading more cars',
          minHeight: 2,
          color: DjlColor.ink,
          backgroundColor: DjlColor.hairline,
        ),
      ] else if (search.nextCursor != null) ...[
        const SizedBox(height: DjlSpace.lg),
        ListenableBuilder(
          listenable: search.retry,
          builder: (context, _) => DjlPill(
            'Show more cars',
            tone: PillTone.outline,
            expand: true,
            onPressed: search.retry.waiting ? null : search.loadMore,
          ),
        ),
        // A failed filter re-search shows the wait beside its own Retry.
        if (search.filterFailure == null) RetryWait(search.retry),
      ],
    ];
  }
}

/// A count as wide as any answer's (three digits): a new search's
/// skeletons keep the room of the count line it makes ([ReserveRoom]), and
/// the count line keeps it too, so the line takes as many lines whatever
/// the count reads and the first car lands where the first skeleton was
/// (PM decision 134 (2)).
const _skeletonCount = '000 cars';

/// A pick-up or drop-off stamp as the search stub draws it, "Wed, Jan 13,
/// 10:00", its words bound with no-break spaces so it wraps whole: a time
/// never takes a line alone (PM decision 134 (1)). The arrow between the
/// two stamps keeps an ordinary space on each side, so the line may break
/// after it, the drop-off moving to the next line whole; the arrow itself
/// never starts a line ([RouteText]). It reads as the plain words.
String carStubStamp(String stamp) => stamp.replaceAll(' ', '\u00A0');

/// The place on the results' count line: the pick-up code for a
/// same-location rental ("YYZ"), both codes for a one-way one ("YYZ to
/// YVR").
String carResultsPlace(RentalRequest request) => request.oneWay
    ? '${request.pickup.code} to ${request.dropoff.code}'
    : request.pickup.code;

/// The class rail: "Any class" (as in Filters and on the web, PM decision
/// 129 (6)) and each class in the loaded results (a
/// class kept from an earlier search stays listed), a client-side filter.
/// The chosen class sits on the Lemon pill. One row that scrolls sideways
/// and never changes height with its content, so the chips under it never
/// move (PM decision 46).
class _ClassRail extends StatelessWidget {
  const _ClassRail({
    required this.classes,
    required this.selected,
    required this.onSelected,
  });

  final List<String> classes;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(15, 600, height: 1.2);
    final height =
        DjlSpace.target(context) +
        MediaQuery.textScalerOf(context).scale(15 * 1.2) -
        18;
    final items = <(String?, String)>[
      (null, 'Any class'),
      for (final value in classes) (value, CarLabels.vehicleClass(value)),
    ];
    final railHeight = height < DjlSpace.target(context)
        ? DjlSpace.target(context)
        : height;
    // The rail runs to the screen's edges, its first pill on the gutter, and
    // fades at its trailing edge, as the chip row under it does (PM
    // decision 108).
    return SizedBox(
      height: railHeight,
      child: ChipRow(
        key: const ValueKey('car-class-rail'),
        gap: DjlSpace.xxs,
        chips: [
          for (final (value, label) in items)
            SizedBox(
              height: railHeight,
              child: Pressable(
                onTap: () => onSelected(value),
                selected: value == selected,
                selectionClick: true,
                child: AnimatedContainer(
                  duration: DjlMotion.of(context, DjlMotion.state),
                  curve: DjlMotion.ease,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: value == selected
                        ? DjlColor.lemon
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(DjlRadius.pill),
                  ),
                  child: Text(
                    trCopy(context, label),
                    style: style.copyWith(
                      color: value == selected ? DjlColor.onLemon : t.secondary,
                      fontVariations: [
                        FontVariation(
                          'wght',
                          t.weightFor(value == selected ? 680 : 600),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// No car passes the filters: the exact sentence and one way on.
class _NoMatch extends StatelessWidget {
  const _NoMatch({required this.onChange});

  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.document),
        boxShadow: DjlShadow.ring(),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: DjlColor.desk,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const ExcludeSemantics(
              child: TravelIcon(
                TravelIcons.search,
                size: 22,
                color: DjlColor.ink,
                strokeWidth: 1.7,
              ),
            ),
          ),
          const SizedBox(height: DjlSpace.sm),
          Semantics(
            liveRegion: true,
            child: Text(
              trCopy(
                context,
                'No cars match. Remove a filter or change the pick-up details.',
              ),
              textAlign: TextAlign.center,
              style: t.geist(16, 560, height: 1.4),
            ),
          ),
          const SizedBox(height: DjlSpace.md),
          DjlPill(
            'Change search',
            tone: PillTone.outline,
            icon: TravelIcons.edit,
            onPressed: onChange,
          ),
        ],
      ),
    );
  }
}

/// A new search's placeholder, as the hotel and flight ones are (PM
/// decision 125): three cards shaped like the car cards, there from the
/// first frame of the pushed page, so its body is never blank during the
/// push (PM decision 132 (15)); one polite status ("Searching cars"). Only
/// the blocks sweep; static under reduced motion.
class _SearchingCars extends StatelessWidget {
  const _SearchingCars();

  @override
  Widget build(BuildContext context) => SkeletonGroup(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // One status for the three cards: the first carries the label.
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _CardSkeleton(label: i == 0 ? 'Searching cars' : null),
        ],
      ],
    ),
  );
}

/// A car card's shape: the white document with Desk blocks where the class
/// panel, the vehicle, the specs and the money stub will be. Only the
/// blocks sweep; the document keeps its own ground. Below the class panel
/// it uses the hotel and flight skeletons' tokens (PM decision 132 (20)):
/// the same document, the same Desk blocks on Paper with the same sweep,
/// the same title, detail and line blocks and insets, and the same money
/// block.
class _CardSkeleton extends StatelessWidget {
  const _CardSkeleton({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => DjlDocument(
    padding: const EdgeInsets.all(DjlSpace.xs),
    child: Skeleton(
      label: label,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SkeletonBlock(height: 98, radius: DjlRadius.inner),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 16, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 190, height: 20, radius: 6),
                SizedBox(height: 12),
                Wrap(
                  spacing: 14,
                  runSpacing: 8,
                  children: [
                    SkeletonBlock(width: 62, height: 16),
                    SkeletonBlock(width: 54, height: 16),
                    SkeletonBlock(width: 65, height: 16),
                    SkeletonBlock(width: 109, height: 16),
                  ],
                ),
                SizedBox(height: 10),
                SkeletonBlock(width: 140),
                SizedBox(height: 12),
                SkeletonBlock(width: 230),
                SizedBox(height: 10),
                SkeletonBlock(width: 153, height: 16),
              ],
            ),
          ),
          SkeletonBlock(height: 68, radius: DjlRadius.inner),
        ],
      ),
    ),
  );
}

/// A refusal of a new search that names a field of the ticket (a rental
/// rule the server applies): its exact sentence, which the ticket also
/// shows under that field, and "Change search", which opens the ticket.
/// Retrying the same search would meet it again, so there is no Retry.
class _Refusal extends StatelessWidget {
  const _Refusal({required this.message, required this.onChange});

  final String message;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DjlSpace.sm),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InlineNotice(message, tone: DjlTone.error),
        const SizedBox(height: DjlSpace.sm),
        DjlPill(
          'Change search',
          tone: PillTone.outline,
          icon: TravelIcons.edit,
          onPressed: onChange,
        ),
      ],
    ),
  );
}

/// The first results rise 8 pt and fade in, 50 ms apart (mobile.md 4.6);
/// under reduced motion they fade without the rise or the stagger. Later
/// lists and pages appear at once.
class _Rise extends StatelessWidget {
  const _Rise({
    required this.index,
    required this.animate,
    required this.child,
    super.key,
  });

  final int index;
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final reduced = DjlMotion.reduced(context);
    final delay = reduced ? Duration.zero : DjlMotion.stagger * index;
    final run = reduced ? DjlMotion.fast : DjlMotion.enter;
    final total = delay + run;
    return TweenAnimationBuilder<double>(
      // A list built after the first one starts at the end: nothing moves.
      tween: Tween(begin: animate ? 0 : 1, end: 1),
      duration: total,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: DjlMotion.ease,
      ),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, reduced ? 0 : (1 - value) * DjlMotion.rise),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Opens [offer]'s vehicle detail above the shell through the router's
/// [OfferDetailsRoute], which builds the car kind's page ([CarOfferDetails],
/// with the price stub) from every entry point (PM decision 88).
Future<void> openCarDetails(BuildContext context, Offer offer) =>
    AppNavigator.push(context, OfferDetailsRoute(offer));
