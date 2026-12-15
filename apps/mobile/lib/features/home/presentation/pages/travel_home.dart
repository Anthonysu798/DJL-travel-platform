import '../../../account/presentation/pages/profile_editor.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'dart:async';
import 'package:djl_contracts/djl_contracts.dart'
    show DiscoveryHome, DiscoveryImage, Destination, FareWatch;
import '../../../../core/travel_navigation.dart';
import '../widgets/discovery_photo.dart';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../data/guide_saves.dart';

import '../../../../core/app_config.dart';
import '../../../../core/offer_kind.dart';
import '../../../cars/domain/rental_counters.dart' show rentalLocation;
import '../../../../core/app_router.dart';
import '../../data/home_browse.dart';
import '../../../flights/presentation/widgets/destination.dart';
import '../widgets/home_collection_sheet.dart';
import '../widgets/home_card.dart';
import '../widgets/destination_strip.dart';
import '../widgets/home_discovery.dart';
import 'home_inbox.dart';
import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/recent_searches.dart';
import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';
import '../../../cars/presentation/pages/supplier_rentals.dart';
import '../widgets/explore_boards.dart';
import '../widgets/home_art.dart';
import '../widgets/home_stay_form.dart';
import 'explore_page.dart';

const _green = TravelPalette.travelGreen;
const _ink = TravelPalette.headline;
const _cities = [
  'Banff',
  'Toronto',
  'Montréal',
  'Vancouver, BC',
  'Québec City, QC',
];
const _photos = [
  HomeArt.banff,
  HomeArt.toronto,
  HomeArt.montreal,
  HomeArt.vancouver,
  HomeArt.quebec,
];
typedef _Plan = ({
  String city,
  DateTime start,
  DateTime end,
  HomeArt? photo,
  DiscoveryImage? media,
  int guests,
  RecentSearch? recent,
});

String greetingAt(int hour) => hour < 5 || hour >= 22
    ? 'Good night'
    : hour < 12
    ? 'Good morning'
    : hour < 17
    ? 'Good afternoon'
    : 'Good evening';

class TravelHome extends StatefulWidget {
  const TravelHome({
    required this.services,
    required this.boards,
    required this.scroll,
    required this.onProfile,
    required this.onTrips,
    super.key,
  });
  final AppServices services;
  final HomeBoardsSource boards;
  final ScrollController scroll;
  final VoidCallback onProfile, onTrips;
  @override
  State<TravelHome> createState() => TravelHomeState();
}

class TravelHomeState extends State<TravelHome> with WidgetsBindingObserver {
  bool _initialized = false;
  String? _locale;
  DiscoveryHome? get catalog => widget.services.discovery?.home;
  List<Destination> get _supportedDestinations => [
    for (final d in catalog?.destinations ?? const <Destination>[])
      if ((d.action == 'search_hotels' && staysEnabled) ||
          d.action == 'search_flights' ||
          (d.action == 'search_cars' &&
              (!providerSandbox || rentalLocation(d.code) != null)))
        d,
  ];
  List<String> get _names => widget.services.discovery == null
      ? [
          if (staysEnabled) ..._cities,
          if (savedOnly && staysEnabled)
            ...saved.where((name) => !_cities.contains(name)),
        ]
      : [
          for (final d in _supportedDestinations) d.name,
          if (savedOnly && staysEnabled)
            ...saved.where(
              (name) => widget.services.discovery?.destination(name) == null,
            ),
        ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final locale = Localizations.localeOf(context).toLanguageTag();
    if (locale != _locale) {
      _locale = locale;
      unawaited(widget.services.discovery?.loadCatalog(locale: locale));
    }
  }

  void _changed() {
    final api = widget.services.discovery;
    if (!mounted || api == null) return;
    if (api.favoriteIds.isNotEmpty &&
        !_guideSaves.catalog.failed &&
        !api.favoriteIds.every(
          (id) => _guideSaves.places.any((p) => p.id == id),
        )) {
      unawaited(_guideSaves.catalog.load());
    }
    final data = api.home;
    if (data != null && !_initialized) {
      _initialized = true;
      final d = data.defaults;
      final weekend = d.weekends.firstOrNull;
      if (weekend != null) {
        rentalPlan = (
          code: d.pickup,
          start: DateTime.parse(weekend.start),
          end: DateTime.parse(weekend.end),
        );
      }
      searches.applyDefaults(data);
    }
    setState(() {});
  }

  void _updateFailure() {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(trCopy(context, 'Couldn’t update. Please retry.')),
      ),
    );
  }

  void _openDestination(String name) {
    final api = widget.services.discovery;
    if (api == null) {
      _plan(name);
      return;
    }
    final item = api.destination(name);
    final data = api.home;
    if (item == null) {
      _plan(name);
      return;
    }
    if (data == null) return;
    switch (item.action) {
      case 'search_hotels':
        _plan(name);
      case 'search_flights':
        final route = data.routes
            .where((r) => r.destination == item.code)
            .firstOrNull;
        final origin = route?.origin ?? data.defaults.origin;
        if (origin == item.code) {
          _updateFailure();
          return;
        }
        _fly(origin, item.code);
      case 'search_cars':
        final weekend = data.defaults.weekends.firstOrNull;
        if (weekend == null) {
          _updateFailure();
          return;
        }
        _drive(
          item.code,
          DateTime.parse(weekend.start),
          DateTime.parse(weekend.end),
        );
    }
  }

  late HomeInboxController inbox;
  late int _generation;

  void _attachAccount() {
    _generation = widget.services.session.generation;
    inbox = HomeInboxController(widget.services);
    unawaited(
      LocalProfile.of(widget.services.session).read().catchError((Object _) {}),
    );
  }

  @override
  void didUpdateWidget(TravelHome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_generation == widget.services.session.generation) return;
    inbox.dispose();
    savedOnly = false;
    _attachAccount();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fareUpdates();
      _refreshInbox();
    });
  }

  final faresAnchor = GlobalKey();
  final destinationsAnchor = GlobalKey();
  bool savedOnly = false;
  Timer? _confirmation;
  bool restored = false;

  void _confirmRestore() {
    _confirmation?.cancel();
    setState(() => restored = true);
    _confirmation = Timer(const Duration(milliseconds: 620), () {
      if (mounted) setState(() => restored = false);
    });
  }

  ({String code, DateTime start, DateTime end})? rentalPlan;
  int bellTaps = 0;

  late DateTime now = widget.services.clock();
  bool _refreshing = false;
  late final Timer hourTicker;

  void _tick() {
    final next = widget.services.clock();
    if (mounted && (now.hour != next.hour || !DateUtils.isSameDay(now, next))) {
      setState(() => now = next);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _tick();
      widget.services.session.afterVerifiedReturn(() {
        if (!mounted) return;
        unawaited(inbox.refresh());
        unawaited(widget.services.discovery?.refresh());
        unawaited(searches.fares.load());
      });
    }
  }

  void _fareUpdates() {
    if (mounted && searches.fares.phase == BoardsPhase.loaded) {
      inbox.updateFares(searches.fares.fares);
    }
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    TravelFeedback.mediumImpact();
    try {
      _tick();
      await Future.wait<void>([
        if (widget.services.discovery case final api?) api.refresh(),
        searches.fares.load(force: true),
        widget.boards.load(),
        inbox.refresh(),
        if (widget.services.recentSearches case final recent?)
          recent.load().then<void>((_) {}),
      ]);
      if (!mounted) return;
      TravelFeedback.selectionClick();
      if (searches.fares.phase == BoardsPhase.failed) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(trCopy(context, 'Couldn’t refresh fares.')),
            action: SnackBarAction(
              label: trCopy(context, 'Retry'),
              onPressed: _refresh,
            ),
          ),
        );
      }
    } finally {
      _refreshing = false;
    }
  }

  void _fly(String from, String to, {FareWatch? watch}) {
    final search = searches.flights;
    if (search.searching || search.retry.waiting || search.opening) return;
    TravelFeedback.lightImpact();
    search
      ..setRoundTrip(false)
      ..nonstop = false
      ..refundable = false
      ..chooseAirport(outbound: true, code: from)
      ..chooseAirport(outbound: false, code: to)
      ..chooseDates(
        depart: watch != null
            ? DateTime.parse(watch.startDate)
            : catalog != null
            ? DateTime.parse(catalog!.defaults.flightDate)
            : HomeSamples.fareDate,
        returnDate: watch?.endDate == null
            ? null
            : DateTime.parse(watch!.endDate!),
      )
      ..chooseParty(
        passengers: watch?.guests ?? 1,
        cabin: switch (watch?.cabin) {
          'business' => 'Business',
          'premium_economy' => 'Premium Economy',
          _ => 'Economy',
        },
      );
    setState(() => selected = 1);
    unawaited(search.search());
    if (search.searching) {
      unawaited(
        searches.openResults(
          context,
          FlightResultsRoute(search),
          search.holdWhileOpening,
        ),
      );
    }
  }

  void _drive(String code, DateTime first, DateTime last) {
    if (!providerSandbox &&
        (searches.cars.searching || searches.cars.opening)) {
      return _updateFailure();
    }
    TravelFeedback.lightImpact();
    if (providerSandbox && rentalLocation(code) == null) {
      _updateFailure();
      return;
    }
    if (!providerSandbox) {
      searches.cars.restore(pickup: code, pickupDate: first, dropoffDate: last);
    }
    setState(() {
      selected = 2;
      rentalPlan = (code: code, start: first, end: last);
    });
    _toTop();
  }

  late final searches = ExploreSearches(widget.services, boards: widget.boards);
  final products = searchProducts();
  ui.Image? atlas;
  int selected = staysEnabled ? 0 : 1;
  late final _guideSaves = GuideSaves.of(widget.services);
  Set<String> get saved => _guideSaves.homeNames;
  void _refreshInbox() {
    if (mounted) {
      unawaited(inbox.refresh());
    }
  }

  String? _warmedPhoto;
  void _savedChanged() {
    if (!mounted) return;
    setState(() {});
    final lead = _guideSaves.places.firstOrNull;
    // Decode just the leading local photograph after Home has painted.
    // Other collections, remote images and the Explore tree wait for use.
    if (lead == null || lead.url != null || lead.id == _warmedPhoto) return;
    _warmedPhoto = lead.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !TickerMode.of(context)) return;
      unawaited(precacheImage(AssetImage(lead.photo), context));
    });
  }

  DateTime get today => calendarDay(now);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _attachAccount();
    if (staysEnabled && widget.services.discovery == null) {
      searches.hotels.restore(
        destination: _cities[3],
        checkIn: addDays(today, 31),
        checkOut: addDays(today, 33),
        guests: 2,
      );
    }
    hourTicker = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
    widget.services.discovery?.addListener(_changed);
    searches.fares.addListener(_fareUpdates);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _changed();
      unawaited(widget.services.discovery?.refreshAccount());
      _fareUpdates();
      unawaited(searches.fares.load());
      unawaited(inbox.refresh());
    });
    _loadArt();
    if (widget.services.discovery == null) {
      _guideSaves.addListener(_savedChanged);
    } else {
      _guideSaves.catalog.addListener(_savedChanged);
      _guideSaves.savedChanges.addListener(_refreshInbox);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_guideSaves.catalog.load(preview: true));
        }
      });
    }
  }

  late final ImageStream _artStream;
  late final ImageStreamListener _artListener;

  void _loadArt() {
    _artStream = homeAtlasImage.resolve(
      ImageConfiguration(bundle: widget.services.assets),
    );
    _artListener = ImageStreamListener((info, synchronous) {
      if (!mounted) {
        info.dispose();
        return;
      }
      atlas?.dispose();
      atlas = info.image;
      if (!synchronous) setState(() {});
    });
    _artStream.addListener(_artListener);
  }

  Future<void> _toggle(String name) async {
    final id =
        widget.services.discovery?.destination(name)?.id ??
        _guideSaves.places
            .where((p) => p.localName == name || p.name == name)
            .firstOrNull
            ?.id;
    if (id == null) return;
    final owner = _generation;
    final ok = await _guideSaves.toggle(id);
    if (!mounted || owner != widget.services.session.generation) return;
    if (!ok && widget.services.discovery != null) _updateFailure();
    if (widget.services.discovery == null) {
      inbox.updateSaved(name, saved.contains(name));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _guideSaves.catalog.removeListener(_savedChanged);
    _guideSaves.savedChanges.removeListener(_refreshInbox);
    hourTicker.cancel();
    _confirmation?.cancel();
    widget.services.discovery?.removeListener(_changed);
    searches.fares.removeListener(_fareUpdates);
    if (widget.services.discovery == null) {
      _guideSaves.removeListener(_savedChanged);
    }
    inbox.dispose();
    _artStream.removeListener(_artListener);
    atlas?.dispose();
    searches.dispose();
    super.dispose();
  }

  List<_Plan> get _plans {
    final seen = <String>{};
    final list = <_Plan>[];
    for (final item
        in widget.services.recentSearches?.entries ?? const <RecentSearch>[]) {
      if (item.vertical == 'car' &&
          !providerSandbox &&
          item.end != null &&
          !item.start.isBefore(today) &&
          item.end!.isAfter(item.start)) {
        final codes = item.place.split('-');
        if (codes.length <= 2 &&
            codes.every(
              (code) => widget.services.cars.counters.any(
                (counter) => counter.code == code,
              ),
            ) &&
            seen.add('car:${item.place}')) {
          list.add((
            city: codes.join(' → '),
            start: item.start,
            end: item.end!,
            photo: HomeArt.car,
            media: null,
            guests: 1,
            recent: item,
          ));
        }
        continue;
      }
      if (item.vertical == 'flight' &&
          !item.start.isBefore(today) &&
          RegExp(r'^[A-Z]{3}-[A-Z]{3}$').hasMatch(item.place) &&
          seen.add(item.place)) {
        list.add((
          city: item.place.replaceAll('-', ' → '),
          start: item.start,
          end: item.end ?? item.start,
          photo: HomeArt.waterfront,
          media: widget.services.discovery?.imageFor(
            item.place.split("-").last,
          ),
          guests: item.party ?? 1,
          recent: item,
        ));
        continue;
      }
      if (!staysEnabled ||
          item.vertical != 'hotel' ||
          item.end == null ||
          item.start.isBefore(today) ||
          !seen.add(item.place)) {
        continue;
      }
      final i = _cities.indexWhere(
        (city) => city.split(',').first == item.place.split(',').first,
      );
      list.add((
        city: item.place,
        start: item.start,
        end: item.end!,
        photo: widget.services.discovery != null
            ? null
            : i < 0
            ? HomeArt.waterfront
            : _photos[i],
        media: widget.services.discovery?.imageFor(item.place),
        guests: item.party ?? 2,
        recent: item,
      ));
    }
    if (!staysEnabled) return list;
    if (widget.services.discovery != null) {
      final data = catalog;
      if (data != null) {
        for (final seed in data.plans) {
          final item = data.destinations
              .where((d) => d.id == seed.destinationId)
              .firstOrNull;
          if (item == null || !seen.add(item.name)) continue;
          list.add((
            city: item.name,
            start: DateTime.parse(seed.start),
            end: DateTime.parse(seed.end),
            guests: seed.guests,
            photo: null,
            media: item.image,
            recent: null,
          ));
        }
      }
      return list;
    }
    for (final (i, offset, nights) in [(3, 31, 2), (4, 54, 3)]) {
      if (seen.add(_cities[i])) {
        list.add((
          city: _cities[i],
          start: addDays(today, offset),
          end: addDays(today, offset + nights),
          photo: _photos[i],
          media: null,
          guests: 2,
          recent: null,
        ));
      }
    }
    return list;
  }

  void _plan(String city, {_Plan? plan}) {
    final recent = plan?.recent;
    if (recent != null && recent.vertical == 'flight') {
      if (!searches.restore(recent)) return;
      searches.flights
        ..setCabin('Any cabin')
        ..nonstop = false
        ..refundable = false;
      setState(() => selected = 1);
      _toTop();
      return;
    }
    if (recent != null && recent.vertical == 'car' && !providerSandbox) {
      if (searches.restore(recent)) chooseProduct(OfferKind.car.index);
      return;
    }
    if (!staysEnabled) return;
    if (searches.hotels.searching || searches.hotels.opening) {
      return _updateFailure();
    }
    searches.hotels.restore(
      destination: city,
      checkIn: plan?.start,
      checkOut: plan?.end,
      guests: plan?.guests,
    );
    setState(() => selected = OfferKind.hotel.index);
    _toTop();
  }

  void chooseProduct(int index) {
    if (!mounted || !products.any((p) => p.kind.index == index)) return;
    setState(() => selected = index);
    _toTop();
  }

  void _toTop() {
    _confirmRestore();
    if (!widget.scroll.hasClients) return;
    if (DjlMotion.reduced(context)) {
      widget.scroll.jumpTo(0);
    } else {
      unawaited(
        widget.scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        ),
      );
    }
  }

  Future<void> _allPlans() async {
    final rows = _plans;
    final choice = await showHomeCollection(
      context,
      items: [
        for (final row in rows)
          (
            name: row.city,
            detail: _range(row),
            image: _planPhoto(row),
            kind: OfferKind.tryParse(row.recent?.vertical) ?? OfferKind.hotel,
          ),
      ],
    );
    if (!mounted || choice == null) return;
    _plan(rows[choice].city, plan: rows[choice]);
  }

  Widget _planPhoto(_Plan plan) {
    if (plan.recent?.vertical == 'car') return _sheetPhoto(HomeArt.car);
    if (widget.services.discovery != null) {
      return DiscoveryPhoto(image: plan.media, name: plan.city, small: true);
    }
    final recent = plan.recent;
    if (recent != null && recent.vertical == 'flight') {
      return Image.asset(
        destinationPhoto(recent.place.split('-').last),
        fit: BoxFit.cover,
        excludeFromSemantics: true,
        cacheWidth: 280,
      );
    }
    return _sheetPhoto(plan.photo!);
  }

  Widget _sheetPhoto(HomeArt art) => (switch (art) {
    HomeArt.banff => HomeArt.banffPhoto,
    HomeArt.toronto => HomeArt.torontoPhoto,
    HomeArt.montreal => HomeArt.montrealPhoto,
    _ => art,
  }).draw(atlas);

  Future<void> openUpdates({VoidCallback? showHome}) async {
    TravelFeedback.selectionClick();
    setState(() => bellTaps++);
    final target = await travelNavigator(context).push<String>(
      MaterialPageRoute(
        builder: (_) => HomeInboxPage(
          controller: inbox,
          refreshFares: () => searches.fares.load(force: true),
        ),
      ),
    );
    if (!mounted) return;
    if (target == 'saved' || target == 'fares') showHome?.call();
    switch (target) {
      case 'trips':
        widget.onTrips();
      case 'saved':
        setState(() => savedOnly = true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final anchor = destinationsAnchor.currentContext;
          if (mounted && anchor != null) {
            unawaited(
              Scrollable.ensureVisible(
                anchor,
                alignment: .34,
                duration: DjlMotion.of(
                  context,
                  const Duration(milliseconds: 350),
                ),
                curve: DjlMotion.ease,
              ),
            );
          }
        });
      case 'fares':
        final watch = inbox.selectedWatch;
        if (watch != null) {
          _fly(watch.origin, watch.destination, watch: watch);
          return;
        }
        final route = inbox.selectedRoute;
        if (route != null && !searches.flights.retry.waiting) {
          _fly(route.from, route.to);
          return;
        }
        final anchor = faresAnchor.currentContext;
        if (anchor != null && anchor.mounted) {
          await Scrollable.ensureVisible(
            anchor,
            alignment: .3,
            duration: DjlMotion.of(context, const Duration(milliseconds: 440)),
            curve: DjlMotion.ease,
          );
        }
    }
  }

  String _range(_Plan plan) {
    final locale = Localizations.localeOf(context).toString();
    final first = DateFormat.MMMd(locale).format(plan.start);
    final last = plan.start.month == plan.end.month
        ? '${plan.end.day}'
        : DateFormat.MMMd(locale).format(plan.end);
    if (plan.recent?.vertical == 'car') {
      return '${trCopy(context, 'Car rental')} · $first – $last';
    }
    if (plan.recent?.vertical == 'flight') {
      final back = plan.recent?.end;
      return back == null
          ? '$first · ${trCopy(context, "One way")}'
          : '$first – $last · ${trCopy(context, "Round trip")}';
    }
    final nights = DateTime.utc(plan.end.year, plan.end.month, plan.end.day)
        .difference(
          DateTime.utc(plan.start.year, plan.start.month, plan.start.day),
        )
        .inDays;
    return '$first – $last · $nights ${trCopy(context, nights == 1 ? 'night' : 'nights')}';
  }

  TextStyle type(double size, double weight, [Color color = _ink]) => TextStyle(
    package: widget.services.assetPackage,
    fontFamily: 'Geist',
    fontFamilyFallback: DjlType.fallback,
    fontSize: size,
    fontWeight: DjlType.nearestWeight(weight),
    fontVariations: [FontVariation('wght', weight)],
    height: 1.18,
    letterSpacing: -size * .024,
    color: color,
  );
  Widget fit(String text, TextStyle style) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(trCopy(context, text), style: style),
  );

  Widget _hero(double height, double scale, double rowTop) {
    final profile = LocalProfile.of(widget.services.session);
    final greeting = trCopy(context, greetingAt(now.hour));
    return SizedBox(
      height: height,
      child: Stack(
        children: [
          Positioned(
            top: rowTop,
            left: 20 * scale,
            right: 18 * scale,
            child: Row(
              children: [
                HomeArt.logo.draw(atlas, w: 34 * scale, h: 31 * scale),
                SizedBox(width: 5 * scale),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(text: 'DJL', style: type(18 * scale, 850)),
                          TextSpan(
                            text: ' Travel',
                            style: type(17.6 * scale, 535),
                          ),
                        ],
                      ),
                      semanticsLabel: 'DJL Travel',
                    ),
                  ),
                ),
                ListenableBuilder(
                  listenable: inbox,
                  builder: (context, _) => IconButton(
                    tooltip: trCopy(context, 'Notifications'),
                    onPressed: openUpdates,
                    icon: Badge(
                      isLabelVisible: inbox.unread > 0,
                      label: Text('${inbox.unread}'),
                      backgroundColor: _ink,
                      textColor: TravelPalette.surface,
                      child: HomeMotion(
                        trigger: (bellTaps, inbox.unread),
                        ring: true,
                        child: TravelIcon(
                          TravelIcons.alerts,
                          size: 26 * scale,
                          color: _ink,
                        ),
                      ),
                    ),
                  ),
                ),
                Pressable(
                  semanticLabel: trCopy(context, 'Profile'),
                  selectionClick: true,
                  onTap: widget.onProfile,
                  child: Container(
                    width: math.max(44.0, 50 * scale),
                    height: math.max(44.0, 50 * scale),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        width: 1.3,
                        color: TravelPalette.surface,
                      ),
                    ),
                    child: ListenableBuilder(
                      listenable: profile,
                      builder: (c, _) => AnimatedSwitcher(
                        duration: DjlMotion.of(c, DjlMotion.state),
                        child: Portrait(
                          profile.avatar,
                          key: ValueKey(profile.avatar.hashCode),
                          radius: 22 * scale,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: rowTop + math.max(45, 48 * scale),
            left: 21 * scale,
            right: 24 * scale,
            child: Row(
              children: [
                Expanded(
                  flex: 7,
                  child: ListenableBuilder(
                    listenable: profile,
                    builder: (c, _) {
                      final name = profile.displayName;
                      final hello = name.isEmpty
                          ? greeting
                          : Localizations.localeOf(c).languageCode == 'zh'
                          ? '$name，$greeting'
                          : '$greeting, $name';
                      return AnimatedSwitcher(
                        duration: DjlMotion.of(c, DjlMotion.state),
                        child: Align(
                          key: ValueKey(hello),
                          alignment: Alignment.centerLeft,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: DjlType.titleScaleCap,
                            child: Text(
                              hello,
                              style: type(20 * scale, 730),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
                HomeArt.aircraft.draw(atlas, w: 56 * scale, h: 22 * scale),
                if (djlTextScale(context) < 1.3) const Spacer(flex: 2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  BoxDecoration _card(double radius) => BoxDecoration(
    border: Border.all(
      color: restored ? TravelPalette.planningHighlight : Colors.transparent,
      width: 2,
      strokeAlign: BorderSide.strokeAlignOutside,
    ),
    color: TravelPalette.surface,
    borderRadius: BorderRadius.circular(radius),
    boxShadow: const [
      BoxShadow(
        color: TravelPalette.planningShadow,
        blurRadius: 10,
        offset: Offset(0, 3),
      ),
    ],
  );
  Widget _search(double scale, {required bool loading}) {
    final height = math.max(55.0, 65 * scale);
    return AnimatedContainer(
      key: const ValueKey('home-ticket'),
      duration: DjlMotion.of(
        context,
        restored ? DjlMotion.fast : DjlMotion.enter,
      ),
      curve: DjlMotion.ease,
      decoration: _card(HomeCard.radius),
      padding: EdgeInsets.fromLTRB(12 * scale, 0, 12 * scale, 13 * scale),
      child: Column(
        children: [
          if (loading) ...[
            SizedBox(
              height: height,
              child: Skeleton(
                child: Row(
                  children: [
                    for (int i = 0; i < products.length; i++)
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SkeletonBlock(
                              width: 31 * scale,
                              height: 26 * scale,
                              radius: 9,
                            ),
                            SizedBox(width: 7 * scale),
                            SkeletonBlock(
                              width: 42 * scale,
                              height: 13 * scale,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const HomeSearchLoading(),
          ] else ...[
            SizedBox(
              height: height,
              child: Row(
                children: [
                  for (final (i, product) in products.map(
                    (p) => (p.kind.index, p),
                  ))
                    Expanded(
                      child: Semantics(
                        button: true,
                        selected: selected == i,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () {
                            if (selected == i) return;
                            TravelFeedback.selectionClick();
                            setState(() => selected = i);
                          },
                          child: Stack(
                            fit: StackFit.expand,
                            alignment: Alignment.center,
                            children: [
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      HomeMotion(
                                        trigger: selected == i,
                                        child:
                                            [
                                              HomeArt.hotel,
                                              HomeArt.flight,
                                              HomeArt.car,
                                            ][i].draw(
                                              atlas,
                                              w: (i == 0 ? 47 : 53) * scale,
                                              h: 36 * scale,
                                            ),
                                      ),
                                      SizedBox(width: 6 * scale),
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 6,
                                        ),
                                        child: Text(
                                          trCopy(context, product.label),
                                          style: type(16 * scale, 590),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              Positioned(
                                bottom: 8 * scale,
                                child: AnimatedContainer(
                                  duration: DjlMotion.of(
                                    context,
                                    DjlMotion.state,
                                  ),
                                  curve: Curves.easeOutCubic,
                                  width: selected == i
                                      ? (i == 2 ? 40 : 54) * scale
                                      : 0,
                                  height: 3,
                                  transform: Matrix4.translationValues(
                                    (i == 0 ? 25 : 29) * scale,
                                    0,
                                    0,
                                  ),
                                  decoration: BoxDecoration(
                                    color: TravelPalette.selectedCategory,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (staysEnabled)
              Offstage(
                offstage: selected != 0,
                child: HomeStayForm(searches: searches),
              ),
            for (final product in products.where((p) => p.kind.index != 0))
              Offstage(
                offstage: selected != product.kind.index,
                child: HomeSearchTheme(
                  child: product.kind.index == 2 && providerSandbox
                      ? RentalSearch(plan: rentalPlan)
                      : product.build(context, searches),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _catalogProblem() => Material(
    borderRadius: BorderRadius.circular(16),
    child: ListTile(
      title: Text(trCopy(context, 'Couldn’t load destinations.')),
      trailing: TextButton(
        onPressed: _refresh,
        child: Text(trCopy(context, 'Retry')),
      ),
    ),
  );

  Widget _planningShell(double scale) => Padding(
    padding: EdgeInsets.only(top: 22 * scale),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReserveRoom(
          // A long localized heading can wrap. The placeholder must
          // reserve its actual height without creating a second action.
          reserve: ExcludeFocus(child: _planningHeading(scale)),
          child: Skeleton(
            child: Row(
              children: [
                SizedBox(width: 7 * scale),
                const Expanded(
                  child: FractionallySizedBox(
                    widthFactor: .67,
                    alignment: Alignment.centerLeft,
                    child: SkeletonBlock(height: 19),
                  ),
                ),
                const SkeletonBlock(width: 45, height: 13),
              ],
            ),
          ),
        ),
        SizedBox(height: 12 * scale),
        for (int i = 0; i < 2; i++) ...[
          if (i > 0) SizedBox(height: HomeCard.gap * scale),
          DecoratedBox(
            key: ValueKey('loading-plan-$i'),
            decoration: _card(HomeCard.radius),
            child: Padding(
              padding: EdgeInsets.all(HomeCard.inset * scale),
              child: Skeleton(
                child: Row(
                  children: [
                    SkeletonBlock(
                      width: HomeCard.imageWidth * scale,
                      height: HomeCard.imageHeight * scale,
                      radius: 13 * scale,
                    ),
                    SizedBox(width: 20 * scale),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          FractionallySizedBox(
                            widthFactor: i == 0 ? .55 : .7,
                            child: const SkeletonBlock(height: 16),
                          ),
                          SizedBox(height: 9 * scale),
                          const FractionallySizedBox(
                            widthFactor: .82,
                            child: SkeletonBlock(height: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );
  Widget _planningHeading(double scale) => Padding(
    padding: EdgeInsets.symmetric(horizontal: 7 * scale),
    child: Row(
      children: [
        Expanded(
          child: Semantics(
            header: true,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: DjlType.titleScaleCap,
              child: KeptText(
                trCopy(context, 'Continue planning'),
                plainWhenSafe: true,
                style: type(22.5 * scale, 720),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        TextButton(
          onPressed: _allPlans,
          style: TextButton.styleFrom(
            padding: EdgeInsets.zero,
            minimumSize: const Size(56, 44),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: _green,
          ),
          child: Text(
            trCopy(context, 'See all'),
            style: type(15 * scale, 565, _green).copyWith(
              decoration: TextDecoration.underline,
              decorationColor: _green,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _planning(_Plan p, double scale) => HomeCard(
    key: ValueKey((p.recent?.vertical, p.city, p.start, p.end)),
    semanticLabel: '${trCopy(context, p.city)}, ${_range(p)}',
    onTap: () {
      TravelFeedback.selectionClick();
      _plan(p.city, plan: p);
    },
    child: Padding(
      padding: EdgeInsets.fromLTRB(
        14 * scale,
        14 * scale,
        18 * scale,
        14 * scale,
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(13 * scale),
            child: SizedBox(
              width: HomeCard.imageWidth * scale,
              height: HomeCard.imageHeight * scale,
              child: _planPhoto(p),
            ),
          ),
          SizedBox(width: 20 * scale),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (p.city.contains(' → '))
                  RouteText(
                    keepUnitsTogether(p.city),
                    style: type(19 * scale, 710),
                  )
                else
                  Text(trCopy(context, p.city), style: type(19 * scale, 710)),
                SizedBox(height: 8 * scale),
                KeptText(
                  _range(p),
                  plainWhenSafe: true,
                  style: type(15 * scale, 470, TravelPalette.planningDetail),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const TravelIcon(
            TravelIcons.next,
            size: 20,
            color: TravelPalette.planningChevron,
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final top = media.padding.top;
    final width = math.min(media.size.width - media.padding.horizontal, 600.0);
    final scale = (width / 426).clamp(.79, 1.14);
    final hero = math.max(206 * scale, top + 130 * scale + 6);
    final recents = widget.services.recentSearches;
    final waiting =
        widget.services.discovery != null &&
        !_initialized &&
        widget.services.discovery!.catalogFailed == false;
    final plans = _plans;
    // Only the sky and waterfront stay fixed. Clip the foreground just
    // below the system icons, with no opaque status-bar overlay.
    final inset = top > 44 ? top - 14 : top;
    final rowTop = math.max(0.0, 42 * scale - inset);
    return Material(
      color: TravelPalette.sky,
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            height: hero,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    TravelPalette.sky,
                    TravelPalette.skyMiddle,
                    TravelPalette.horizon,
                  ],
                ),
              ),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: SizedBox(
                  key: const ValueKey('home-waterfront'),
                  height: 87 * scale,
                  child: HomeArt.waterfront.draw(atlas),
                ),
              ),
            ),
          ),
          Positioned.fill(
            top: hero,
            child: const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    TravelPalette.surface,
                    TravelPalette.mint,
                    TravelPalette.surface,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: hero - 1,
            left: 0,
            right: 0,
            height: 66 * scale,
            child: ShaderMask(
              blendMode: BlendMode.dstIn,
              shaderCallback: (bounds) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [TravelPalette.surface, Colors.transparent],
              ).createShader(bounds),
              child: HomeArt.water.draw(atlas),
            ),
          ),
          // Cover the sky and status area together, behind all scrolling
          // content. No overlay should tint the cards or text.
          Positioned.fill(
            child: IgnorePointer(
              child: ListenableBuilder(
                listenable: widget.scroll,
                child: const ColoredBox(color: TravelPalette.mintSurface),
                builder: (context, child) {
                  final position = widget.scroll.positions.lastOrNull;
                  final offset = position != null && position.hasPixels
                      ? position.pixels
                      : 0.0;
                  return Opacity(
                    key: const ValueKey('home-scroll-surface'),
                    opacity: (offset / 72).clamp(0.0, 1.0),
                    child: child,
                  );
                },
              ),
            ),
          ),
          Positioned.fill(
            top: inset,
            child: RefreshIndicator.adaptive(
              onRefresh: _refresh,
              color: _ink,
              backgroundColor: TravelPalette.travelYellow,
              child: SingleChildScrollView(
                controller: widget.scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        left: media.padding.left,
                        right: media.padding.right,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 600),
                          child: _hero(hero - inset, scale, rowTop),
                        ),
                      ),
                    ),
                    Stack(
                      children: [
                        // Keep the soft tint beneath the initial search card.
                        const Positioned.fill(
                          top: 145,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topCenter,
                                end: Alignment.bottomCenter,
                                colors: [
                                  TravelPalette.clearMint,
                                  TravelPalette.mintVeil,
                                  TravelPalette.glassSurface,
                                ],
                                stops: [0, .074, 1],
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 186 * scale,
                          height: 180,
                          child: const CustomPaint(painter: HomeContours()),
                        ),
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 600),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                media.padding.left + 11 * scale,
                                0,
                                media.padding.right + 11 * scale,
                                media.padding.bottom + 58,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (!_initialized &&
                                      widget
                                              .services
                                              .discovery
                                              ?.catalogFailed ==
                                          true)
                                    _catalogProblem()
                                  else if (waiting)
                                    SkeletonGroup(
                                      child: _search(scale, loading: true),
                                    )
                                  else
                                    _search(scale, loading: false),
                                  if (widget.services.discovery case final api?)
                                    if (api.offerMerge)
                                      Material(
                                        borderRadius: BorderRadius.circular(16),
                                        child: Padding(
                                          padding: const EdgeInsets.all(16),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                trCopy(
                                                  context,
                                                  'Save guest favorites to your account?',
                                                ),
                                                style: DjlType.of(
                                                  context,
                                                ).title2,
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                trCopy(
                                                  context,
                                                  'Only saved destinations will be added. Your search history stays on this device.',
                                                ),
                                              ),
                                              const SizedBox(height: 12),
                                              Wrap(
                                                spacing: 12,
                                                children: [
                                                  DjlPill(
                                                    'Add favorites',
                                                    onPressed: () async {
                                                      if (!await api
                                                          .mergeGuest()) {
                                                        _updateFailure();
                                                      }
                                                    },
                                                  ),
                                                  TextButton(
                                                    onPressed: api.deferMerge,
                                                    child: Text(
                                                      trCopy(
                                                        context,
                                                        'Not now',
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  if (widget
                                              .services
                                              .discovery
                                              ?.catalogFailed ==
                                          true &&
                                      _initialized)
                                    _catalogProblem(),
                                  if (staysEnabled && waiting && plans.isEmpty)
                                    SkeletonGroup(child: _planningShell(scale))
                                  else if ((staysEnabled &&
                                          widget.services.discovery == null) ||
                                      plans.isNotEmpty) ...[
                                    SizedBox(height: 22 * scale),
                                    _planningHeading(scale),
                                    SizedBox(height: 12 * scale),
                                    ListenableBuilder(
                                      listenable: recents ?? searches.hotels,
                                      builder: (context, _) => Column(
                                        children: [
                                          for (final (i, plan)
                                              in _plans.take(2).indexed) ...[
                                            if (i > 0)
                                              SizedBox(
                                                height: HomeCard.gap * scale,
                                              ),
                                            _planning(plan, scale),
                                          ],
                                        ],
                                      ),
                                    ),
                                    SizedBox(height: 22 * scale),
                                  ],
                                  if (_names.isNotEmpty)
                                    DestinationStrip(
                                      key: destinationsAnchor,
                                      names: _names,
                                      saved: saved,
                                      savedOnly: savedOnly,
                                      onFilter: () => setState(
                                        () => savedOnly = !savedOnly,
                                      ),
                                      onLike: (name) =>
                                          unawaited(_toggle(name)),
                                      onSelect: _openDestination,
                                      photo: (i) {
                                        final destinations =
                                            _supportedDestinations;
                                        if (i < destinations.length) {
                                          return DiscoveryPhoto(
                                            image: destinations[i].image,
                                          );
                                        }
                                        if (catalog != null ||
                                            i >= _photos.length) {
                                          final name = _names[i];
                                          final place = _guideSaves.places
                                              .firstWhere(
                                                (p) =>
                                                    p.localName == name ||
                                                    p.name == name,
                                              );
                                          if (place.thumb != null) {
                                            return Image.network(
                                              place.thumb!,
                                              fit: BoxFit.cover,
                                              cacheWidth: 320,
                                              errorBuilder: (_, e, s) =>
                                                  const TravelIcon(
                                                    TravelIcons.mountains,
                                                  ),
                                            );
                                          }
                                          return Image.asset(
                                            place.photo,
                                            fit: BoxFit.cover,
                                            excludeFromSemantics: true,
                                          );
                                        }
                                        final art = _photos[i];
                                        return FittedBox(
                                          fit: BoxFit.cover,
                                          child: SizedBox(
                                            width: art.width,
                                            height: art.height,
                                            child: _sheetPhoto(art),
                                          ),
                                        );
                                      },
                                    ),
                                  if (!waiting) ...[
                                    const SizedBox(height: 30),
                                    KeyedSubtree(
                                      key: faresAnchor,
                                      child: HomeFares(
                                        source: searches.fares,
                                        onSelect: _fly,
                                      ),
                                    ),
                                    const SizedBox(height: 30),
                                    WeekendDrives(
                                      today: today,
                                      onChoose: _drive,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
