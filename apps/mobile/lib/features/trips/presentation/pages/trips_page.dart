import '../widgets/trip_timeline.dart';
import '../widgets/trip_scene.dart';
import '../../../../core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show OrdinalSortKey;

import '../../../../core/app_router.dart';
import '../../../../core/app_config.dart';
import '../../../cars/presentation/pages/supplier_rentals.dart';
import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_failure.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/traveler_session.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../../account/presentation/pages/sign_in_page.dart';
import '../../../flights/presentation/widgets/destination.dart';
import '../../../home/data/home_boards.dart' show PlaceEntry;
import '../../../home/presentation/widgets/explore_boards.dart';
import '../../data/trips_repository.dart';
import '../view_models/trip_groups.dart';
import '../widgets/receipt_parts.dart' show FailureNotice, QuietLine;
import '../widgets/next_trip_hero.dart';
import '../widgets/trip_stub.dart';
import '../widgets/trips_signed_out.dart';
import '../widgets/trips_states.dart';
import 'receipt_page.dart' show titleTextScaleCap;

/// The key of the Android bar's title node, which TalkBack reads before
/// "Refresh trips" (PM decision 129 (10)).
const myTripsBarTitleKey = ValueKey('my-trips-bar-title');

/// Guest planning shortcuts and the account's paginated trip organizer.
/// Returning from a receipt refreshes every loaded page. Pending purchases
/// and notices always stay above the filters.
class TripsPage extends StatefulWidget {
  const TripsPage({
    required this.session,
    required this.repository,
    required this.displayed,
    this.showDemoProfiles = false,
    this.onExplore,
    this.onProduct,
    this.boards,
    this.onPlace,
    this.onFlight,
    super.key,
  });
  final TravelerSession session;
  final TripsRepository repository;
  final bool displayed;
  final bool showDemoProfiles;

  /// Opens Explore from the empty state ("Start a search"). Without it the
  /// empty state offers no action.
  final VoidCallback? onExplore;
  final ValueChanged<int>? onProduct;

  /// Retained for hosts that still supply the legacy board callbacks.
  final HomeBoardsSource? boards;

  /// Opens a place's hotel results on Explore, as its row there does.
  final ValueChanged<PlaceEntry>? onPlace;
  final ValueChanged<FlightIdea>? onFlight;

  @override
  State<TripsPage> createState() => _TripsPageState();
}

class _TripsPageState extends State<TripsPage>
    with SingleTickerProviderStateMixin {
  /// The trips read so far, each once; null until the first page answers.
  List<Trip>? _trips;
  String period = 'All', kind = 'All', query = '';
  bool searching = false;
  String? _nextCursor;

  /// How many pages [_trips] holds: a reload reads that many again, so a
  /// trip from a later page stays listed (PM decision 129 (9)).
  int _pages = 0;
  bool _loading = false;
  bool _loadingMore = false;
  bool _retrying = false;

  /// The last list read's failure, shown under the title with Retry.
  Object? _loadProblem;

  /// The sentence a purchase retry ended with when its key was released
  /// (PM decision 29); it stays under the title after the list reloads.
  String? _conflict;

  /// A purchase retry's failure, shown with the pending panel.
  Object? _retryProblem;

  /// When the list was last read successfully ("Updated 09:41").
  DateTime? _updated;
  String? _alias;

  /// Counts account changes: a read sent for an account that has since
  /// left answers into nothing, so its trips never show for the next one.
  int _generation = 0;

  /// Whether a receipt is being opened or is open: a second tap on a stub
  /// (a double tap, or TalkBack's double click) opens nothing more, so the
  /// list reloads once on return.
  bool _opening = false;
  Clock _clock = systemClock;

  late final _listGate = RetryGate(clock: () => _clock());
  late final _purchaseGate = RetryGate(clock: () => _clock());

  /// The first load's entrance: stubs rise 8 pt and fade in, 50 ms apart,
  /// at most six of them (mobile.md 4.6); never on a refresh.
  late final AnimationController _enter;
  bool _entered = false;

  bool get _busy => _loading || _retrying;

  @override
  void initState() {
    super.initState();
    _enter = AnimationController(
      vsync: this,
      duration:
          DjlMotion.enter + DjlMotion.stagger * (DjlMotion.staggerMax - 1),
    );
    _alias = widget.session.alias;
    widget.session.addListener(_sessionChanged);
    if (widget.displayed && _alias != null) unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _clock = clockIn(context);
  }

  @override
  void didUpdateWidget(covariant TripsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.displayed &&
        !oldWidget.displayed &&
        widget.session.alias != null) {
      unawaited(_load());
    }
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    _listGate.dispose();
    _purchaseGate.dispose();
    _enter.dispose();
    super.dispose();
  }

  /// A traveler who signs in here sees their trips; one who leaves sees
  /// none of the previous account's.
  void _sessionChanged() {
    final alias = widget.session.alias;
    if (alias == _alias) {
      if (mounted) setState(() {});
      return;
    }
    _alias = alias;
    period = kind = "All";
    query = "";
    searching = false;
    _generation++;
    if (!mounted) return;
    setState(() {
      _trips = null;
      _nextCursor = null;
      _pages = 0;
      _loadProblem = null;
      _conflict = null;
      _retryProblem = null;
      _updated = null;
      // A read still on its way belongs to the account that left.
      _loading = false;
      _loadingMore = false;
    });
    if (alias != null && widget.displayed) unawaited(_load(fresh: true));
  }

  /// Reads the list again (or, with [more], the next page). A reload
  /// (Refresh, pull to refresh, Retry, the return from a receipt or to the
  /// tab) reads as many pages as the list had loaded, in order, so every
  /// trip from a later page keeps its group and "Load more trips" comes
  /// back only while the server has more (PM decision 129 (9)); each trip
  /// is still listed once, in its newest copy. The list shown changes only
  /// once every page has answered: a failed page keeps the last list, with
  /// its notice. A Retry-After wait holds every read of the list, not only
  /// Retry and Refresh: a return to the tab or from a receipt, and "Load
  /// more trips", send nothing until it is over. A newly signed-in account
  /// ([fresh]) reads its own trips at once.
  Future<void> _load({bool more = false, bool fresh = false}) async {
    if (_busy || widget.session.alias == null) return;
    if (_listGate.waiting && !fresh) return;
    final generation = _generation;
    setState(() {
      _loading = true;
      _loadingMore = more;
      _loadProblem = null;
    });
    try {
      var trips = more ? _trips ?? const <Trip>[] : const <Trip>[];
      var cursor = more ? _nextCursor : null;
      var pages = more ? _pages : 0;
      final want = more ? _pages + 1 : math.max(1, _pages);
      do {
        final page = await widget.repository.list(cursor: cursor);
        if (!mounted || generation != _generation) return;
        trips = mergeTrips(trips, page.items);
        cursor = page.nextCursor;
        pages++;
      } while (cursor != null && pages < want);
      final first = _trips == null;
      // The list answered: an ended wait's room goes with its notice (PM
      // decision 134 (1)).
      _listGate.release();
      setState(() {
        _trips = trips;
        _nextCursor = cursor;
        _pages = pages;
        _updated = _clock();
      });
      if (first && !_entered) {
        _entered = true;
        unawaited(_enter.forward(from: 0));
      }
    } on Object catch (problem) {
      if (generation != _generation) return;
      _listGate.holdFor(problem);
      if (mounted) setState(() => _loadProblem = problem);
    } finally {
      if (mounted && generation == _generation) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  /// "Refresh trips", pull to refresh and Retry: every loaded page again.
  Future<void> _refresh() async {
    if (_busy || _listGate.waiting) return;
    setState(() => _conflict = null);
    await _load();
  }

  Future<void> _open(Trip trip) async {
    if (_opening) return;
    _opening = true;
    unawaited(TravelFeedback.selectionClick());
    try {
      await AppNavigator.push(context, ReceiptRoute(trip));
    } finally {
      _opening = false;
    }
    if (mounted && widget.session.alias != null) unawaited(_load());
  }

  Future<void> _retry(SubmittedPurchase pending) async {
    if (_busy || _purchaseGate.waiting) return;
    setState(() {
      _retrying = true;
      _retryProblem = null;
      _conflict = null;
    });
    Trip? trip;
    String? conflict;
    try {
      trip = await widget.session.submit(pending);
      if (mounted) _purchaseGate.release();
    } on Object catch (problem) {
      _purchaseGate.holdFor(problem);
      if (problem is TravelFailure &&
          purchaseConflictCodes.contains(problem.code)) {
        conflict = problem.message;
      } else if (mounted) {
        setState(() => _retryProblem = problem);
      }
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
    if (mounted && trip != null) await _open(trip);
    // A conflict (PM decision 29) released the key: the booking it belongs
    // to is listed here, so the trips are read again and the message stays.
    if (mounted && conflict != null && widget.session.alias != null) {
      setState(() => _conflict = conflict);
      await _load();
    }
  }

  /// The sign-in sheet over My Trips, in [mode]: the app's one sign-in sheet
  /// (mobile.md 6.2, PM decision 81). A session that opens there reloads My
  /// Trips through the shell, which keys this page by the session.
  Future<void> _openSignIn(AuthMode mode) => showSignIn(context, mode: mode);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_listGate, _purchaseGate]),
      builder: (context, _) => _page(context),
    );
  }

  Widget _page(BuildContext context) {
    final ios = djlCupertino(context);
    final signedIn = widget.session.alias != null;
    final width = MediaQuery.sizeOf(context).width;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // "Refresh trips" keeps keyboard focus while the list is read again
    // (mobile.md 6.12): it stays enabled and a second press is ignored
    // (single flight in [_refresh]). A purchase retry, which holds every
    // other action, and a Retry-After wait disable it.
    final refresh = _retrying || _listGate.waiting ? null : _refresh;
    final landing =
        !signedIn ||
        (_trips?.isEmpty == true &&
            _loadProblem == null &&
            widget.session.pendingPurchase == null);
    final height = MediaQuery.sizeOf(context).height;
    final reveal = landing ? (height * .18).clamp(96.0, 196.0) : 0.0;
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.only(top: 8, bottom: DjlSpace.xxl + bottom),
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(minHeight: reveal),
          child: _header(
            context,
            ios: ios,
            signedIn: signedIn,
            onRefresh: refresh,
          ),
        ),
        if (signedIn && providerSandbox)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
            child: TripsLinkRow(
              icon: TravelIcons.car,
              label: trCopy(context, 'My car reservations'),
              onTap: () {
                final services = AppScope.of(context);
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => RentalPage(services: services),
                  ),
                );
              },
            ),
          ),
        if (signedIn) ..._signedIn(context) else _signedOut(),
      ],
    );
    return TripScene(
      reveal: reveal,
      displayed: widget.displayed,
      child: RefreshIndicator.adaptive(
        notificationPredicate: (n) => signedIn && n.depth == 0,
        onRefresh: () async {
          unawaited(TravelFeedback.lightImpact());
          await _refresh();
        },
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: width >= 840 ? 720 : 640),
            child: list,
          ),
        ),
      ),
    );
  }

  Widget _header(
    BuildContext context, {
    required bool ios,
    required bool signedIn,
    required VoidCallback? onRefresh,
  }) {
    final t = DjlType.of(context);
    final showLine = signedIn && _trips != null && _loading && !_retrying;
    final title = Text(
      trCopy(context, 'My Trips'),
      textScaler: MediaQuery.textScalerOf(
        context,
      ).clamp(maxScaleFactor: titleTextScaleCap),
      style: t.geist(42, 830, height: 1.15, trackingEm: -.03),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(DjlSpace.gutter, 0, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            container: true,
            explicitChildNodes: true,
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    key: signedIn && !ios ? myTripsBarTitleKey : null,
                    container: true,
                    sortKey: const OrdinalSortKey(0),
                    header: true,
                    namesRoute: true,
                    child: title,
                  ),
                ),
                if (signedIn)
                  Semantics(
                    container: true,
                    sortKey: const OrdinalSortKey(1),
                    child: ios
                        ? FrostedCircle(
                            icon: TravelIcons.refresh,
                            label: 'Refresh trips',
                            onPressed: onRefresh,
                          )
                        : IconButton(
                            tooltip: trCopy(context, 'Refresh trips'),
                            onPressed: onRefresh,
                            style: IconButton.styleFrom(
                              backgroundColor: DjlColor.paper,
                              fixedSize: const Size.square(48),
                            ),
                            icon: const TravelIcon(
                              TravelIcons.refresh,
                              size: 23,
                            ),
                          ),
                  ),
              ],
            ),
          ),
          if (signedIn && _updated != null)
            QuietLine(
              trCopy(context, 'Updated {0}').replaceFirst(
                '{0}',
                MaterialLocalizations.of(context).formatTimeOfDay(
                  TimeOfDay.fromDateTime(_updated!.toLocal()),
                  alwaysUse24HourFormat: true,
                ),
              ),
              live: true,
            )
          else if (signedIn && _loading)
            const ExcludeSemantics(child: QuietLine(' ')),
          const SizedBox(height: DjlSpace.sm),
          // The reserved slot of the refresh line: the list never moves when
          // it appears.
          SizedBox(
            height: 2,
            child: showLine
                ? Semantics(
                    container: true,
                    liveRegion: true,
                    child: LinearProgressIndicator(
                      minHeight: 2,
                      color: DjlColor.ink,
                      backgroundColor: DjlColor.hairline,
                      semanticsLabel: trCopy(context, 'Loading trips'),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _signedOut() => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TripsSignedOut(
          onSignIn: () => _openSignIn(AuthMode.signIn),
          onCreateAccount: () => _openSignIn(AuthMode.create),
        ),
        SizedBox(height: MediaQuery.sizeOf(context).height <= 700 ? 18 : 28),
        TripShortcuts(onExplore: widget.onExplore, onProduct: widget.onProduct),
      ],
    ),
  );
  Widget _navigation(BuildContext c, List<Trip> matches, DateTime today) {
    final t = DjlType.of(c);
    final day = calendarDate(today.toLocal());
    final events = itinerary(matches, today: day);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Expanded(
                child: FitText.title(
                  trCopy(c, 'Reservations'),
                  style: t.geist(25, 750, trackingEm: -.022),
                ),
              ),
              IconButton(
                style: IconButton.styleFrom(fixedSize: const Size.square(48)),
                tooltip: trCopy(c, 'Search bookings'),
                onPressed: () {
                  TravelFeedback.selectionClick();
                  setState(() {
                    searching = !searching;
                    query = '';
                  });
                },
                icon: TravelIcon(
                  searching ? TravelIcons.close : TravelIcons.search,
                ),
              ),
              if (events.isNotEmpty)
                IconButton(
                  tooltip: trCopy(c, 'Itinerary'),
                  icon: const TravelIcon(TravelIcons.calendar),
                  onPressed: () async {
                    TravelFeedback.selectionClick();
                    FocusScope.of(c).unfocus();
                    final selected = await showTaskSheet<Trip>(
                      c,
                      size: events.length <= 6
                          ? DjlSheetSize.medium
                          : DjlSheetSize.large,
                      title: events.length <= 6 ? null : 'Itinerary',
                      builder: (_) => TripTimeline(events, today: day),
                    );
                    if (mounted && selected != null) await _open(selected);
                  },
                ),
              IconButton(
                tooltip: trCopy(c, 'Booking type'),
                style: IconButton.styleFrom(fixedSize: const Size.square(48)),
                icon: AnimatedContainer(
                  duration: DjlMotion.of(c, DjlMotion.fast),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: kind == 'All'
                        ? Colors.transparent
                        : TravelPalette.travelYellow,
                  ),
                  child: Center(
                    child: TravelIcon(switch (kind) {
                      'hotel' => TravelIcons.hotel,
                      'car' => TravelIcons.car,
                      'flight' => TravelIcons.flight,
                      _ => TravelIcons.trips,
                    }, size: 23),
                  ),
                ),
                onPressed: () async {
                  FocusScope.of(c).unfocus();
                  TravelFeedback.selectionClick();
                  final picked = await showTaskSheet<String>(
                    c,
                    size: DjlSheetSize.medium,
                    builder: (_) => TripKindPicker(selected: kind),
                  );
                  if (mounted && picked != null) setState(() => kind = picked);
                },
              ),
            ],
          ),
        ),
        SizeMotion(
          child: searching
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                  child: TextField(
                    autofocus: true,
                    decoration: InputDecoration(
                      hintText: trCopy(c, 'Search bookings'),
                      prefixIcon: const Center(
                        widthFactor: 1,
                        child: TravelIcon(TravelIcons.search, size: 22),
                      ),
                      filled: true,
                      fillColor: DjlColor.paper,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                    ),
                    onChanged: (v) => setState(() => query = v),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final label in [
                'All',
                'Upcoming',
                'In progress',
                'Past',
                'Cancelled',
                'Other bookings',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Builder(
                    builder: (ctx) => Pressable(
                      minSize: 48,
                      selectionClick: true,
                      selected: period == label,
                      onTap: () {
                        setState(() => period = label);
                        Scrollable.of(ctx).position.ensureVisible(
                          ctx.findRenderObject()!,
                          alignment: .5,
                          duration: DjlMotion.of(ctx, DjlMotion.state),
                          curve: DjlMotion.ease,
                        );
                      },
                      child: AnimatedContainer(
                        duration: DjlMotion.of(c, DjlMotion.state),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: period == label
                              ? TravelPalette.travelYellow
                              : DjlColor.paper,
                          borderRadius: BorderRadius.circular(28),
                        ),
                        child: Text(
                          trCopy(c, label),
                          style: t.geist(15, period == label ? 720 : 570),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _signedIn(BuildContext context) {
    const blockPadding = EdgeInsets.fromLTRB(
      DjlSpace.document,
      DjlSpace.sm,
      DjlSpace.document,
      0,
    );
    final trips = _trips;
    final pending = widget.session.pendingPurchase;
    return [
      if (_conflict case final String sentence)
        Padding(padding: blockPadding, child: InlineNotice(sentence)),
      if (_loadProblem case final Object problem)
        Padding(
          padding: blockPadding,
          child: FailureNotice(problem, gate: _listGate, onRetry: _refresh),
        ),
      if (pending != null)
        Padding(padding: blockPadding, child: _pendingPanel(pending)),
      AnimatedSwitcher(
        duration: DjlMotion.of(context, DjlMotion.state),
        switchInCurve: DjlMotion.ease,
        switchOutCurve: DjlMotion.ease,
        layoutBuilder: (current, previous) => Stack(
          alignment: Alignment.topCenter,
          fit: StackFit.passthrough,
          children: [...previous, ?current],
        ),
        child: KeyedSubtree(
          key: ValueKey(
            trips == null
                ? (_loading ? 'loading' : 'idle')
                : trips.isEmpty
                ? 'empty'
                : 'list',
          ),
          child: _body(context, trips),
        ),
      ),
      if (_nextCursor != null && trips != null && trips.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: DjlSpace.md),
          child: Center(
            child: DjlPill(
              'Load more trips',
              tone: PillTone.outline,
              busy: _loadingMore,
              onPressed: _busy || _listGate.waiting
                  ? null
                  : () => _load(more: true),
            ),
          ),
        ),
    ];
  }

  Widget _body(BuildContext context, List<Trip>? trips) {
    if (trips == null) {
      return _loading
          ? const SkeletonGroup(child: TripsSkeleton())
          : const SizedBox.shrink();
    }
    if (trips.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: DjlSpace.document),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TripsEmpty(onExplore: widget.onExplore),
            const SizedBox(height: 24),
            TripShortcuts(onProduct: widget.onProduct),
          ],
        ),
      );
    }
    final today = _clock();
    final matching = trips
        .where(
          (e) =>
              (kind == 'All' || kind == e.kind) &&
              (period == 'All' || organizerGroup(e, today) == period) &&
              matchesReservation(e, query),
        )
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _navigation(context, matching, today),
        ..._groups(context, matching, today),
      ],
    );
  }

  Widget _pendingPanel(SubmittedPurchase pending) {
    final held = _purchaseGate.waiting;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatusCard(
          message:
              'Payment confirmation is pending. Retry to check the same purchase.',
          tone: DjlTone.warning,
          children: [
            const SizedBox(height: DjlSpace.sm),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: DjlPill(
                'Retry same purchase',
                busy: _retrying,
                onPressed: _busy || held ? null : () => _retry(pending),
              ),
            ),
            RetryWait(_purchaseGate),
          ],
        ),
        if (_retryProblem case final Object problem) ...[
          const SizedBox(height: DjlSpace.xs),
          FailureNotice(problem),
        ],
      ],
    );
  }

  List<Widget> _groups(
    BuildContext context,
    List<Trip> matching,
    DateTime today,
  ) {
    final t = DjlType.of(context);
    final groups = <String, List<Trip>>{};
    for (final label in [
      'In progress',
      'Upcoming',
      'Other bookings',
      'Past',
      'Cancelled',
    ]) {
      final items = matching
          .where((e) => organizerGroup(e, today) == label)
          .toList();
      if (items.isEmpty) continue;
      items.sort(
        (a, b) =>
            tripStartDate(a).compareTo(tripStartDate(b)) *
            (label == 'Past' || label == 'Cancelled' ? -1 : 1),
      );
      groups[label] = items;
    }
    if (groups.isEmpty) {
      return [
        Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Text(trCopy(context, 'No matching bookings'), style: t.title2),
              TextButton(
                onPressed: () => setState(() {
                  period = kind = 'All';
                  query = '';
                  searching = false;
                }),
                child: Text(trCopy(context, 'Reset filters')),
              ),
            ],
          ),
        ),
      ];
    }
    final next =
        groups['In progress']?.firstOrNull ?? groups['Upcoming']?.firstOrNull;
    final reduced = DjlMotion.reduced(context);
    // From 175% text the gutter becomes a dated line above each stub, which
    // then takes the documents' full width.
    final entryPadding = djlTextScale(context) >= 1.75
        ? const EdgeInsets.fromLTRB(DjlSpace.document, 0, DjlSpace.document, 14)
        : const EdgeInsets.fromLTRB(10, 0, 16, 14);
    var index = 0;
    final firstGroup = groups.keys.first;
    return [
      for (final MapEntry(key: group, value: entries) in groups.entries) ...[
        Padding(
          padding: EdgeInsets.fromLTRB(
            DjlSpace.gutter,
            // More room above a group than under it; the first sits closer
            // to the title it follows.
            group == firstGroup ? DjlSpace.md : DjlSpace.xxl,
            DjlSpace.gutter,
            DjlSpace.sm,
          ),
          child: Semantics(
            container: true,
            header: true,
            child: Text(
              trCopy(context, group),
              style: t.geist(20, 720, height: 1.25),
            ),
          ),
        ),
        for (final trip in entries)
          _Rise(
            animation: _enter,
            index: index++,
            reduced: reduced,
            child: Padding(
              padding: identical(trip, next)
                  ? const EdgeInsets.fromLTRB(
                      DjlSpace.document,
                      0,
                      DjlSpace.document,
                      14,
                    )
                  : entryPadding,
              child: identical(trip, next)
                  ? NextTripHero(
                      key: ValueKey('trip-${trip.id}'),
                      trip: trip,
                      countdown: daysToGo(trip, today),
                      onTap: _retrying ? null : () => _open(trip),
                    )
                  : TripStub(
                      key: ValueKey('trip-${trip.id}'),
                      trip: trip,
                      next: false,
                      onTap: _retrying ? null : () => _open(trip),
                    ),
            ),
          ),
      ],
    ];
  }
}

class _Rise extends StatelessWidget {
  const _Rise({
    required this.animation,
    required this.index,
    required this.reduced,
    required this.child,
  });

  final AnimationController animation;
  final int index;
  final bool reduced;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (index >= DjlMotion.staggerMax) return child;
    final total = animation.duration!.inMilliseconds;
    final start = reduced ? 0 : index * DjlMotion.stagger.inMilliseconds;
    final end = math.min(total, start + DjlMotion.enter.inMilliseconds);
    final interval = Interval(
      start / total,
      end / total,
      curve: DjlMotion.ease,
    );
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        // Before the entrance starts (or once it is done) the stub is
        // simply there.
        if (animation.isDismissed || animation.isCompleted) return child!;
        final value = interval.transform(animation.value);
        return Opacity(
          opacity: value,
          child: reduced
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
