import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../shared/widgets/travel_widgets.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import 'hotel_search_controller.dart' show hotelsNotEnabledMessage;
import 'hotels_page.dart';

/// The stays a hotel search answered, pushed from Explore
/// (`HotelResultsRoute`, `/hotels/results`, docs/design/mobile.md 6.6).
///
/// On the Desk: the back control and the search stub (it opens the same
/// ticket as a sheet, prefilled, so editing the search never resets it);
/// the title "Stays in Belize", which never changes with state; the chips
/// "Refundable only" (a server re-search, PM decisions 21, 30, 46, 47) and
/// "Lowest total" (a client sort), which never move; the reserved progress
/// slot and the notice slot under them; the count ("2 stays", the polite
/// live region) with "Totals for 2 nights, taxes included"; the stay cards;
/// and the end of the list.
///
/// States: a new search (from Explore's ticket or a board row, which open
/// the results at once, PM decision 121, or from the sheet) shows the
/// header and the held chips over three card-shaped skeletons ("Searching
/// hotels"), and the cards rise in when the answer lands; a failed new
/// search shows its notice under the chips, with Retry unless the server
/// refused the request, the countdown while a Retry-After wait holds it,
/// and the Warning tone when the connection was lost; a filter re-search
/// keeps the list dimmed, runs the 2 pt Ink line in the reserved slot under
/// the chips and shows "Updating results" beside the count, with nothing
/// moving; a failed re-search
/// shows its notice with Retry under the chips and reverts the chip; a
/// Retry-After holds Retry, the chips and Search with the countdown; an
/// empty answer says so with "Change search" and, while the filter is on,
/// "Show all stays". Back returns to Explore with the ticket unchanged, and
/// the results keep their state, scroll and focus while detail is open.
class HotelResultsPage extends StatefulWidget {
  const HotelResultsPage({required this.search, super.key});

  final HotelSearchController search;

  @override
  State<HotelResultsPage> createState() => _HotelResultsPageState();
}

class _HotelResultsPageState extends State<HotelResultsPage> {
  final _refundableFocus = FocusNode();

  /// The search sheet is open over the results: a failed new search then
  /// shows its message in the sheet only.
  bool _editing = false;

  /// Cards rise in on the first list this page shows, never again (a filter
  /// re-search or a new search swaps them in place).
  bool _firstList = true;

  /// Whether the skeletons showed at the last build, and whether they are
  /// fading out over the first answer that replaced them (PM decision 132
  /// (15)).
  bool _skeletons = false;
  bool _handOff = false;

  /// Follows a new search's skeletons, so they hand over to its first
  /// cards.
  void _track(HotelSearchController search) {
    final skeletons = search.searching && !search.refining;
    if (skeletons) {
      _handOff = false;
    } else if (_skeletons && search.shown) {
      _handOff = true;
    }
    _skeletons = skeletons;
  }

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
          HotelSearchForm(
            search: widget.search,
            onListed: () => Navigator.of(sheetContext).pop(),
          ),
        ],
      ),
    );
    if (mounted) setState(() => _editing = false);
  }

  /// Retry after a failed "Refundable only" re-search: focus goes back to
  /// the chip, whose state the new search answers, and the chip is set to
  /// the value that failed.
  void _retryFilter(bool value) {
    focusChipInView(_refundableFocus);
    widget.search.toggleRefundable(value, announceFrom: context);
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
              // The list runs under the floating iOS tab capsule and fades
              // into the Desk behind it (mobile.md 3.1, 7.3): TravelScroll
              // keeps the bottom inset as room at the end of the list, not
              // a band the list stops above.
              // Inset child by child: the chip row runs to the edges.
              Expanded(
                child: TravelScroll(
                  bleed: true,
                  children: [
                    if (SearchStub.scrolls(context)) _stub(search).inList(),
                    ..._results(context, search),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  SearchStub _stub(HotelSearchController search) {
    final checkIn = search.sent?.checkIn ?? search.checkIn;
    final checkOut = search.sent?.checkOut ?? search.checkOut;
    final guests = search.sent?.guests ?? search.guests;
    final place = _place(search);
    final party = guestsLabel(guests);
    final dates = dayRange(checkIn, checkOut);
    return SearchStub(
      title: place,
      subtitle: '$dates · $party',
      semanticLabel:
          'Edit search: $place, ${dates.replaceAll(' – ', ' to ')}, $party',
      onTap: _editSearch,
    );
  }

  static String _place(HotelSearchController search) =>
      (search.sent?.destination ?? search.destination.text).trim();

  List<Widget> _results(BuildContext context, HotelSearchController search) {
    final t = DjlType.of(context);
    final sorted = search.sorted;
    final shown = search.shown;
    final sent = search.sent;
    final nights = sent == null
        ? search.nights
        : daysBetween(sent.checkIn, sent.checkOut);
    final failure = search.failure;
    final offline = failure is TravelFailure && failure.code == 'offline';
    // A new search that failed: its message stays in the sheet while it is
    // open, and shows here once it is closed.
    final unsupported =
        !_editing && search.offers == null && search.unsupported;
    final failed =
        !_editing &&
        search.offers == null &&
        search.message != null &&
        !unsupported;
    // The chips and the reserved slot stay through a new search, its
    // answer and its failure, so nothing under them moves.
    final filters =
        (sorted != null || search.searching || failed) && !unsupported;
    if (shown && sorted!.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _firstList) _firstList = false;
      });
    }
    return [
      // The results title (the web's wording): the screen's heading, read
      // first after Back and the stub; it never changes with state.
      Semantics(
        header: true,
        namesRoute: true,
        child: FitText.title(
          trCopy(context, 'Stays in ${_place(search)}'),
          style: t.title1,
        ),
      ),
      const SizedBox(height: DjlSpace.sm),
      // The filters stay on screen (keyed, so the same chips) while
      // "Refundable only" searches again: a screen reader keeps its focus
      // on the chip it just toggled instead of losing it with the list.
      // Nothing above them changes height meanwhile, so the chip keeps its
      // place on screen too (PM decision 46). They are there, held, over a
      // first search's skeletons too (a board's place opens the results as
      // its search is sent). One row that scrolls sideways at a fixed
      // height (PM decision 108): the toggle, then the sort.
      if (filters && !unsupported)
        FullBleed(
          key: const ValueKey('hotel-filters'),
          child: ChipRow(
            chips: [
              DjlChip(
                focusNode: _refundableFocus,
                label: trCopy(context, 'Refundable only'),
                selected: search.refundable,
                held: search.searching || search.retry.waiting,
                onSelected: (value) =>
                    search.toggleRefundable(value, announceFrom: context),
              ),
              DjlChip(
                label: trCopy(context, 'Lowest total'),
                selected: search.lowestFirst,
                onSelected: search.setLowestFirst,
              ),
            ],
          ),
        ),
      // The reserved slot under the chips (mobile.md 4.6, 6.6): the 2 pt Ink
      // line runs in it while "Refundable only" searches again, and it
      // keeps its height at rest, so nothing moves when it starts or ends.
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
      // No hotel inventory on this account (NOT_SUPPORTED): a calm state
      // with the way back to the search, no chips, no Retry.
      if (unsupported)
        Padding(
          padding: const EdgeInsets.only(top: DjlSpace.sm),
          child: _StaysNotEnabled(onChangeSearch: _editSearch),
        ),
      // A new search that failed, in the notice slot under the chips: Retry
      // inside unless the server refused the request itself, held with the
      // countdown while a Retry-After wait runs (mobile.md 6.6).
      if (failed)
        Padding(
          padding: const EdgeInsets.only(top: DjlSpace.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InlineNotice(
                search.message!,
                tone: offline ? DjlTone.warning : DjlTone.error,
                icon: offline ? TravelIcons.offline : null,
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
      // The result count is a polite live region: it is read once the new
      // search answers, without moving focus. A filter re-search keeps the
      // previous count and list on screen until it answers (PM decision
      // 30).
      if (shown)
        // The count and the cards; over the first answer after the
        // skeletons, the skeletons fade out where they were while the cards
        // rise in under them (PM decision 132 (15)).
        Stack(
          key: const ValueKey('hotel-shown'),
          clipBehavior: Clip.none,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: _shown(context, search, sorted!, nights),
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
                    children: _searching(context, search, nights),
                  ),
                ),
              ),
          ],
        ),
      if (search.searching && !search.refining)
        ..._searching(context, search, nights),
    ];
  }

  /// A new search's skeletons where the count and the cards will be: the
  /// count line's room ("2 stays · Totals for 2 nights, taxes included",
  /// as it will wrap) kept empty above them, so the first card lands where
  /// the first skeleton was (PM decision 134 (2)).
  List<Widget> _searching(
    BuildContext context,
    HotelSearchController search,
    int nights,
  ) => [
    const SizedBox(height: DjlSpace.lg),
    ReserveRoom(
      reserve: _countLine(
        context,
        count: _skeletonCount,
        nights: nights,
        refining: false,
      ),
      child: const SizedBox(width: double.infinity),
    ),
    const SizedBox(height: DjlSpace.sm),
    const _SearchingStays(),
  ];

  /// The count line: the count ([count]) and, sharing one slot sized to the
  /// longer of the two so the line never reflows, the totals' basis and the
  /// visible "Updating results" while a filter re-search runs.
  static Widget _countLine(
    BuildContext context, {
    required String count,
    required int nights,
    required bool refining,
  }) {
    final t = DjlType.of(context);
    return Wrap(
      spacing: DjlSpace.xs,
      crossAxisAlignment: WrapCrossAlignment.end,
      children: [
        Text(trCopy(context, count), style: t.geist(17, 700, height: 1.3)),
        // The caption is the page's one "Updating results" node; the basis
        // keeps its place in the reading order meanwhile (it still holds),
        // so the count's live region does not change until the answer.
        Stack(
          children: [
            if (nights > 0)
              Visibility(
                visible: !refining,
                maintainSize: true,
                maintainAnimation: true,
                maintainState: true,
                maintainSemantics: true,
                child: KeptText(
                  trCopy(
                    context,
                    'Totals for ${nightsLabel(nights)}, taxes included',
                  ),
                  style: t.geist(15, 450, height: 1.3, color: t.secondary),
                  plainWhenSafe: true,
                ),
              ),
            UpdatingCaption(updating: refining),
          ],
        ),
      ],
    );
  }

  /// The count with its basis, then the stays (or the empty answer).
  List<Widget> _shown(
    BuildContext context,
    HotelSearchController search,
    List<Offer> sorted,
    int nights,
  ) {
    return [
      const SizedBox(height: DjlSpace.lg),
      Semantics(
        container: true,
        liveRegion: true,
        child: _countLine(
          context,
          count: search.countLabel!,
          nights: nights,
          refining: search.refining,
        ),
      ),
      const SizedBox(height: DjlSpace.sm),
      UpdatingResults(
        key: const ValueKey('hotel-results'),
        updating: search.refining,
        // The line and the caption above say it; the list only dims.
        indicator: false,
        // A change of order or filter fades the new list in over the old.
        child: AnimatedSwitcher(
          duration: DjlMotion.of(context, DjlMotion.state),
          switchInCurve: DjlMotion.ease,
          child: Column(
            key: ValueKey('${search.lowestFirst}-${sorted.length}'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sorted.isEmpty)
                _NoStays(
                  filtered: search.refundable,
                  onChangeSearch: _editSearch,
                  onShowAll: () =>
                      search.toggleRefundable(false, announceFrom: context),
                ),
              for (final (index, offer) in sorted.indexed)
                _Rise(
                  key: ValueKey(offer.id),
                  index: index,
                  animate: _firstList,
                  child: Padding(
                    padding: const EdgeInsets.only(top: DjlSpace.sm),
                    child: HotelResult(
                      offer: offer,
                      // The photo flies to the detail (mobile.md 4.6).
                      heroTag: stayPhotoHeroTag(offer.id),
                      onTap: () => _open(context, offer),
                    ),
                  ),
                ),
              if (sorted.isNotEmpty) _EndOfList(onChangeSearch: _editSearch),
            ],
          ),
        ),
      ),
    ];
  }

  void _open(BuildContext context, Offer offer) =>
      AppNavigator.push(context, OfferDetailsRoute(offer));
}

/// The first list's entrance (mobile.md 4.6): each of the first six cards
/// rises 8 pt and fades in over 320 ms, 50 ms after the one above; later
/// cards and later lists appear at once. Under reduced motion the cards
/// fade without the rise or the stagger.
class _Rise extends StatefulWidget {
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
  State<_Rise> createState() => _RiseState();
}

class _RiseState extends State<_Rise> with SingleTickerProviderStateMixin {
  AnimationController? _controller;
  late Animation<double> _progress;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null ||
        !widget.animate ||
        widget.index >= DjlMotion.staggerMax) {
      return;
    }
    final reduce = DjlMotion.reduced(context);
    final delay = reduce ? Duration.zero : DjlMotion.stagger * widget.index;
    final total = delay + DjlMotion.enter;
    final controller = AnimationController(vsync: this, duration: total);
    _progress = CurvedAnimation(
      parent: controller,
      curve: Interval(
        delay.inMicroseconds / total.inMicroseconds,
        1,
        curve: DjlMotion.ease,
      ),
    );
    _controller = controller..forward();
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_controller == null) return widget.child;
    final reduce = DjlMotion.reduced(context);
    return AnimatedBuilder(
      animation: _progress,
      child: widget.child,
      builder: (context, child) {
        final value = _progress.value;
        return Opacity(
          opacity: value,
          child: reduce
              ? child
              : Transform.translate(
                  offset: Offset(0, DjlMotion.rise * (1 - value)),
                  child: child,
                ),
        );
      },
    );
  }
}

/// A count as wide as a first answer's usually is, which a new search's
/// skeletons keep the count line's room for ([ReserveRoom]): it wraps as
/// the count line will.
const _skeletonCount = '2 stays';

/// The first search's placeholder: three cards shaped like the stay cards,
/// there from the first frame of the pushed page, so its body is never
/// blank during the push (PM decision 132 (15)); one polite status
/// ("Searching hotels"). Only the blocks sweep; static under reduced
/// motion.
class _SearchingStays extends StatelessWidget {
  const _SearchingStays();

  @override
  Widget build(BuildContext context) => SkeletonGroup(
    child: Column(
      children: [
        // One status for the three cards: the first carries the label.
        // Each with the gap above it, as each stay card has, so card and
        // skeleton share their tops.
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.only(top: DjlSpace.sm),
            child: _StaySkeleton(label: i == 0 ? 'Searching hotels' : null),
          ),
      ],
    ),
  );
}

/// A stay card's shape: the white document with Desk blocks where the
/// photo, the name, the place, the room line and the money stub will be.
/// Only the blocks sweep.
class _StaySkeleton extends StatelessWidget {
  const _StaySkeleton({this.label});

  final String? label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(DjlSpace.xs),
    decoration: BoxDecoration(
      color: DjlColor.paper,
      borderRadius: BorderRadius.circular(DjlRadius.document),
      boxShadow: DjlShadow.rest,
    ),
    child: Skeleton(
      label: label,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: StayStubCard.photoAspectRatio,
            child: SkeletonBlock(radius: DjlRadius.inner),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(12, 16, 12, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBlock(width: 190, height: 20, radius: 6),
                SizedBox(height: 10),
                SkeletonBlock(width: 140),
                SizedBox(height: 12),
                SkeletonBlock(width: 230),
              ],
            ),
          ),
          SkeletonBlock(height: 68, radius: DjlRadius.inner),
        ],
      ),
    ),
  );
}

/// An empty answer, in its region (mobile.md 6.15): a Desk disc, the exact
/// sentence and what to do next.
class _NoStays extends StatelessWidget {
  const _NoStays({
    required this.filtered,
    required this.onChangeSearch,
    required this.onShowAll,
  });

  final bool filtered;
  final VoidCallback onChangeSearch;
  final VoidCallback onShowAll;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Container(
      margin: const EdgeInsets.only(top: DjlSpace.sm),
      padding: const EdgeInsets.all(DjlSpace.lg),
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(DjlRadius.card),
        boxShadow: DjlShadow.rest,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: DjlColor.desk,
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: const TravelIcon(
              TravelIcons.hotel,
              size: 22,
              color: DjlColor.ink,
              strokeWidth: TravelIcons.restStroke,
            ),
          ),
          const SizedBox(height: DjlSpace.md),
          Text(
            trCopy(
              context,
              'No stays match. Change the destination or remove the filter.',
            ),
            style: t.body,
          ),
          const SizedBox(height: DjlSpace.md),
          Wrap(
            spacing: DjlSpace.xs,
            runSpacing: DjlSpace.xs,
            children: [
              DjlPill(
                'Change search',
                tone: PillTone.outline,
                icon: TravelIcons.edit,
                onPressed: onChangeSearch,
              ),
              if (filtered)
                DjlPill(
                  'Show all stays',
                  tone: PillTone.outline,
                  onPressed: onShowAll,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Hotel inventory is not enabled on this account (the server's
/// NOT_SUPPORTED answer, the provider sandbox before Stays is granted): a
/// quiet card that says so plainly, with the way back to the search.
class _StaysNotEnabled extends StatelessWidget {
  const _StaysNotEnabled({required this.onChangeSearch});

  final VoidCallback onChangeSearch;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Container(
        key: const ValueKey('hotels-not-enabled'),
        padding: const EdgeInsets.all(DjlSpace.lg),
        decoration: BoxDecoration(
          color: DjlColor.paper,
          borderRadius: BorderRadius.circular(DjlRadius.card),
          boxShadow: DjlShadow.rest,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                color: DjlColor.desk,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: const TravelIcon(
                TravelIcons.hotel,
                size: 20,
                color: DjlColor.ink,
                strokeWidth: TravelIcons.restStroke,
              ),
            ),
            const SizedBox(height: DjlSpace.md),
            Text(
              trCopy(context, 'Hotel stays are not available yet'),
              style: t.headline,
            ),
            const SizedBox(height: DjlSpace.xs),
            Text(
              trCopy(context, hotelsNotEnabledMessage),
              style: t.body.copyWith(color: t.secondary),
            ),
            const SizedBox(height: DjlSpace.md),
            DjlPill(
              'Change search',
              tone: PillTone.outline,
              icon: TravelIcons.edit,
              onPressed: onChangeSearch,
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
          icon: TravelIcons.edit,
          onPressed: onChangeSearch,
        ),
      ],
    ),
  );
}
