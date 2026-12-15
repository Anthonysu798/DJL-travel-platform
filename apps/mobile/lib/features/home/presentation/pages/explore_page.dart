import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:intl/intl.dart';
import '../../../../core/app_config.dart';
import '../../../../core/app_router.dart';
import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/feedback.dart';
import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/travel_palette.g.dart';
import '../../../../core/travel_navigation.dart';
import '../../../../ui/ui.dart';
import '../../../cars/presentation/pages/supplier_rentals.dart';
import '../../../cars/domain/rental_counters.dart' show rentalLocation;
import '../../../flights/data/flights_repository.dart';
import '../../data/explore_guide.dart';
import '../../data/guide_repository.dart';
import '../../data/guide_saves.dart';
import '../../data/home_browse.dart';
import '../widgets/explore_boards.dart';
import 'booking_searches.dart';
export 'booking_searches.dart';
part 'guide_cards.dart';
part 'guide_library.dart';
part 'guide_world.dart';
part 'guide_collections.dart';
part 'guide_heart.dart';
part 'guide_tickets.dart';
part 'guide_sheets.dart';
part 'guide_detail.dart';
part 'trip_dates.dart';
part 'trip_actions.dart';

class ExplorePage extends StatefulWidget {
  const ExplorePage({
    required this.services,
    this.boards,
    this.placeRequests,
    super.key,
  });
  final AppServices services;
  final HomeBoardsSource? boards;
  final PlaceRequests? placeRequests;
  @override
  State<ExplorePage> createState() => _ExplorePageState();
}

class _ExplorePageState extends State<ExplorePage> {
  late final searches = ExploreSearches(widget.services, boards: widget.boards);
  late final saves = GuideSaves.of(widget.services);
  late final catalog = GuideRepository.of(widget.services);
  final draw = GuideDraw();
  GuideFilter filter = GuideFilter();
  late final signals = Listenable.merge([saves, searches.fares]);
  DateTime get now => widget.services.clock();
  Map<String, GuideFare> fares(GuideFilter f) => f.window == 'Anytime'
      ? guideFares(searches.fares.fares, f.origin, now)
      : {};
  List<GuidePlace> results(GuideFilter f) =>
      f.results(fares(f), saves.ids, catalog.items);
  Timer? expiry;
  @override
  void initState() {
    super.initState();
    _generation = widget.services.session.generation;
    widget.services.session.addListener(_accountChanged);
    widget.placeRequests?.addListener(external);
    searches.fares.addListener(scheduleExpiry);
    scheduleExpiry();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(catalog.load(preview: true));
      unawaited(restoreFilter());
      if (widget.boards == null) unawaited(searches.fares.load());
      if (providerSandbox && widget.services.flights is ApiFlightsRepository) {
        unawaited(
          (widget.services.flights as ApiFlightsRepository)
              .loadDirectory()
              .catchError((Object _) {}),
        );
      }
    });
  }

  void scheduleExpiry() {
    expiry?.cancel();
    final times =
        searches.fares.fares
            .map((o) => DateTime.tryParse('${o.details["expiresAt"]}'))
            .whereType<DateTime>()
            .where((d) => d.isAfter(now))
            .toList()
          ..sort();
    if (times.isNotEmpty) {
      expiry = Timer(times.first.difference(now), () {
        if (mounted) {
          setState(() {});
          scheduleExpiry();
        }
      });
    }
  }

  @override
  void dispose() {
    expiry?.cancel();
    widget.services.session.removeListener(_accountChanged);
    widget.placeRequests?.removeListener(external);
    searches.fares.removeListener(scheduleExpiry);
    searches.dispose();
    super.dispose();
  }

  void external() {
    final req = widget.placeRequests!;
    final flight = req.takeFlight();
    if (flight != null) {
      fly(
        context,
        flight.from,
        flight.to,
        DateTime.tryParse(
              widget.services.discovery?.home?.defaults.flightDate ?? '',
            ) ??
            HomeSamples.fareDate,
      );
      return;
    }
    final p = req.take();
    if (p == null) return;
    final d = widget.services.discovery?.home?.defaults;
    stay(
      context,
      p.place.city,
      d == null ? HomeSamples.stayCheckIn : DateTime.parse(d.stayStart),
      d == null ? HomeSamples.stayCheckOut : DateTime.parse(d.stayEnd),
      d?.guests ?? HomeSamples.stayGuests,
    );
  }

  late int _generation;

  void _accountChanged() {
    final session = widget.services.session;
    if (!mounted || session.generation == _generation) return;
    _generation = session.generation;
    _changes++;
    setState(() => filter = GuideFilter());
    unawaited(restoreFilter());
  }

  String get _filterKey => widget.services.preferenceKey(
    'guide.filters.${widget.services.session.api.origin}',
  );
  int _changes = 0;
  Future<void> restoreFilter() async {
    final pending = _changes;
    try {
      final session = widget.services.session;
      final owner = session.alias;
      final raw = owner == null
          ? await SharedPreferencesAsync().getString(_filterKey)
          : await session.storage.read(key: '$_filterKey.$owner');
      if (raw == null || !mounted || pending != _changes) return;
      final data = jsonDecode(raw) as Map;
      final f = GuideFilter();
      if (gateways.containsKey(data['origin'])) f.origin = data['origin'];
      if (moods.contains(data['mood'])) f.mood = data['mood'];
      if (scopes.contains(data['scope'])) f.scope = data['scope'];
      if (windows.contains(data['window'])) f.window = data['window'];
      if ([2, 4, 6].contains(data['nights'])) f.nights = data['nights'];
      if (data['region'] is String) f.region = data['region'];
      if ([300, 500, 800, 1200].contains(data['budget'])) {
        f.budget = data['budget'];
        f.currency = data['currency'];
      }
      if (f.region.isNotEmpty ||
          f.scope != 'Anywhere' ||
          f.mood != 'All' ||
          f.nights != null ||
          f.budget != null) {
        unawaited(catalog.load());
      }
      setState(() => filter = f);
    } catch (_) {}
  }

  void apply(GuideFilter next) {
    unawaited(catalog.load());
    _changes++;
    _persist(next);
    TravelFeedback.selectionClick();
    setState(() => filter = next);
  }

  Future<void> _persist(GuideFilter f) async {
    try {
      final session = widget.services.session;
      final owner = session.alias;
      final value = jsonEncode({
        'origin': f.origin,
        'mood': f.mood,
        'scope': f.scope,
        'region': f.region,
        'window': f.window,
        'nights': f.nights,
        'currency': f.currency,
        'budget': f.budget,
      });
      if (owner == null) {
        await SharedPreferencesAsync().setString(_filterKey, value);
      } else {
        await session.storage.write(key: '$_filterKey.$owner', value: value);
      }
    } catch (_) {}
  }

  Future<void> options([String? section]) async {
    unawaited(catalog.load());
    final next = await _sheet<GuideFilter>(context, _Options(this, section));
    if (mounted && next != null) apply(next);
  }

  Future<void> surprise() async {
    await catalog.load();
    if (!mounted) return;
    final pool = results(filter);
    if (pool.isEmpty) return;
    TravelFeedback.mediumImpact();
    final p = await _sheet<GuidePlace>(context, _Surprise(this, pool));
    if (p != null && mounted) open(p, null);
  }

  void open(GuidePlace place, String? tag) {
    TravelFeedback.lightImpact();
    final duration = DjlMotion.of(context, DjlMotion.enter);
    travelNavigator(context).push(
      PageRouteBuilder<void>(
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (_, a, b) => _Detail(this, place, tag),
        transitionsBuilder: (_, a, b, child) =>
            FadeTransition(opacity: a, child: child),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: signals,
    builder: (c, _) {
      final pool = results(filter);
      final prices = fares(filter);
      final pad = MediaQuery.paddingOf(c);
      final picks = pool.take(pool.length <= 4 ? 1 : 4).toList();
      final rest = pool.skip(picks.length);
      final weekend = rest.where((p) => p.nights == 2).toList();
      final longer = rest.where((p) => p.nights > 2).take(3).toList();
      final world = rest
          .where((p) => p.nights > 2 && !longer.contains(p))
          .toList();
      final unavailable = filter.budget != null && prices.isEmpty;
      return ColoredBox(
        color: DjlColor.paper,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: RefreshIndicator(
              onRefresh: () => catalog.load(force: true),
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (e) {
                  if (e.metrics.axis == Axis.vertical &&
                      e.metrics.pixels > 24 &&
                      catalog.hasMore &&
                      !catalog.loading &&
                      !catalog.failed) {
                    unawaited(catalog.load());
                  }
                  return false;
                },
                child: CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  primary: true,
                  slivers: [
                    _GuideBar(this),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TripControls(this),
                            if (filter.scope != 'Anywhere' ||
                                filter.nights != null ||
                                filter.region.isNotEmpty ||
                                filter.budget != null ||
                                filter.window != 'Anytime')
                              Wrap(
                                spacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  for (final (label, clear)
                                      in <(String, void Function(GuideFilter))>[
                                        if (filter.region.isNotEmpty)
                                          (filter.region, (f) => f.region = ''),
                                        if (filter.scope != 'Anywhere')
                                          (
                                            filter.scope,
                                            (f) => f.scope = 'Anywhere',
                                          ),
                                        if (filter.window != 'Anytime')
                                          (
                                            filter.window,
                                            (f) => f.window = 'Anytime',
                                          ),
                                        if (filter.nights != null)
                                          (
                                            _length(c, filter.nights!),
                                            (f) => f.nights = null,
                                          ),
                                        if (filter.budget != null)
                                          (
                                            '${trCopy(c, 'Test fare')} ≤ ${filter.currency} ${filter.budget}',
                                            (f) => f.budget = null,
                                          ),
                                      ])
                                    Pressable(
                                      minSize: 48,
                                      semanticLabel: trCopy(c, label),
                                      semanticHint: MaterialLocalizations.of(
                                        c,
                                      ).deleteButtonTooltip,
                                      onTap: () {
                                        final next = filter.copy();
                                        clear(next);
                                        apply(next);
                                      },
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          border: Border.all(
                                            color: DjlColor.hairline,
                                          ),
                                        ),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 9,
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  trCopy(c, label),
                                                  style: DjlType.of(
                                                    c,
                                                  ).geist(16, 560),
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              const TravelIcon(
                                                TravelIcons.close,
                                                size: 16,
                                                strokeWidth: 2,
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  TextButton(
                                    style: TextButton.styleFrom(
                                      minimumSize: const Size(48, 48),
                                    ),
                                    onPressed: () =>
                                        apply(filter.copy()..reset()),
                                    child: Text(trCopy(c, 'Reset')),
                                  ),
                                ],
                              ),
                            const SizedBox(height: 4),
                          ],
                        ),
                      ),
                    ),
                    SliverToBoxAdapter(
                      child: RepaintBoundary(child: _MoodStrip(this)),
                    ),
                    if (catalog.awaitingFirstPage)
                      const SliverToBoxAdapter(child: _GuideLoading()),
                    if (picks.isNotEmpty)
                      SliverToBoxAdapter(
                        child: RepaintBoundary(
                          child: _Showcase(
                            this,
                            picks,
                            key: ValueKey(picks.map((p) => p.id).join(',')),
                          ),
                        ),
                      ),
                    if (catalog.awaitingFirstPage)
                      const SliverToBoxAdapter(child: _CollectionLoading()),
                    if (catalog.failed)
                      SliverToBoxAdapter(
                        child: ListTile(
                          title: Text(
                            trCopy(
                              c,
                              catalog.cached
                                  ? 'Offline guide'
                                  : 'Could not refresh places',
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: () => catalog.load(force: true),
                            child: Text(trCopy(c, 'Retry')),
                          ),
                        ),
                      ),
                    if (pool.isEmpty &&
                        !catalog.awaitingFirstPage &&
                        !catalog.loading &&
                        !catalog.failed)
                      SliverToBoxAdapter(child: _EmptyGuide(this, unavailable)),
                    if (weekend.isNotEmpty)
                      SliverToBoxAdapter(
                        child: RepaintBoundary(
                          child: _Weekends(
                            this,
                            weekend,
                            key: ValueKey(weekend.map((p) => p.id).join(':')),
                          ),
                        ),
                      ),
                    if (longer.isNotEmpty)
                      SliverToBoxAdapter(
                        child: RepaintBoundary(
                          child: _Longer(
                            this,
                            longer,
                            key: ValueKey(longer.map((p) => p.id).join(':')),
                          ),
                        ),
                      ),
                    if (filter.window == 'Anytime' && pool.isNotEmpty)
                      SliverToBoxAdapter(
                        child: _FareCollection(this, pool, prices),
                      ),
                    if (world.isNotEmpty) ..._worldSlivers(this, c, world),
                    SliverToBoxAdapter(
                      child: SizedBox(height: pad.bottom + 50),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
  Future<void> library({required bool saved}) async {
    TravelFeedback.selectionClick();
    unawaited(catalog.load());
    await _sheet<void>(context, _Library(this, saved: saved));
  }

  void refused(BuildContext c) {
    ScaffoldMessenger.of(c).showSnackBar(
      SnackBar(
        content: Text(trCopy(c, 'Search unavailable. Try again shortly.')),
      ),
    );
  }

  void fly(BuildContext c, String from, String to, DateTime day) {
    final s = searches.flights;
    if (s.searching || s.retry.waiting || s.opening) return refused(c);
    s
      ..setRoundTrip(false)
      ..nonstop = false
      ..refundable = false
      ..chooseAirport(outbound: true, code: from)
      ..chooseAirport(outbound: false, code: to)
      ..chooseDates(depart: day)
      ..chooseParty(passengers: 1, cabin: 'Economy');
    unawaited(s.search());
    if (s.searching) {
      unawaited(
        searches.openResults(c, FlightResultsRoute(s), s.holdWhileOpening),
      );
    } else {
      refused(c);
    }
  }

  void stay(
    BuildContext c,
    String city,
    DateTime start,
    DateTime end,
    int guests,
  ) {
    if (!staysEnabled) return refused(c);
    final s = searches.hotels;
    if (s.searching || s.retry.waiting || s.opening) return refused(c);
    s.restore(destination: city, checkIn: start, checkOut: end, guests: guests);
    unawaited(s.search());
    if (s.searching) {
      unawaited(
        searches.openResults(c, HotelResultsRoute(s), s.holdWhileOpening),
      );
    } else {
      refused(c);
    }
  }

  void drive(BuildContext c, String code, DateTime start, DateTime end) {
    if (providerSandbox) {
      if (rentalLocation(code) == null) return refused(c);
      _sheet<void>(
        c,
        SingleChildScrollView(
          child: RentalSearch(plan: (code: code, start: start, end: end)),
        ),
      );
      return;
    }
    final s = searches.cars;
    if (s.searching || s.retry.waiting || s.opening) return refused(c);
    s.restore(pickup: code, pickupDate: start, dropoffDate: end);
    unawaited(s.search());
    if (s.searching) {
      unawaited(
        searches.openResults(c, CarResultsRoute(s), s.holdWhileOpening),
      );
    } else {
      refused(c);
    }
  }
}
