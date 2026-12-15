import 'package:djl_travel/core/i18n.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_services.dart';
import '../../../../core/clock.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../../../cars/domain/rental_counters.dart';
import '../../../cars/presentation/pages/counter_picker_page.dart'
    show CounterRow;
import '../../../cars/presentation/widgets/car_labels.dart';
import '../../../flights/presentation/widgets/destination.dart';
import '../../../flights/presentation/pages/flights_page.dart'
    show FlightResult;
import '../../../flights/presentation/widgets/fare_view.dart' show wallTime;
import '../../../flights/presentation/widgets/flight_kind_view.dart'
    show offerSegments;
import '../../../hotels/presentation/widgets/hotel_kind_view.dart'
    show propertyPhotoAsset;
import '../../data/home_boards.dart';
import '../../data/home_browse.dart';
import '../../data/discovery.dart';
import 'discovery_photo.dart';

/// Where Explore's hotel boards stand.
enum BoardsPhase {
  /// No source, the sample dates have passed, or the catalog had no
  /// photographed stays: nothing renders.
  hidden,

  /// The sample search is running: row-shaped skeletons ("Loading places").
  loading,

  /// The boards are listed.
  loaded,

  /// The sample search failed: the boards hide and one Warning notice says
  /// live prices are unavailable.
  failed,
}

/// Loads Explore's hotel boards once from the web's sample stay search
/// (PM decision 61). A board whose search fails, comes back empty or whose
/// sample dates have passed on the app's clock never renders; no number on
/// it is typed in. The shell keeps one for Explore and signed-out My Trips,
/// so the sample search is sent once for both.
class HomeBoardsSource extends ChangeNotifier {
  DiscoveryController? get discovery =>
      browse is ApiHomeBrowse ? (browse as ApiHomeBrowse).discovery : null;
  HomeBoardsSource({required this.browse, this.clock = systemClock});

  // One catalogue per shell, including both Home and Explore.
  late final fares = HomeFaresSource(browse: browse, clock: clock);

  final HomeBrowse? browse;
  final Clock clock;

  BoardsPhase phase = BoardsPhase.hidden;
  HomeBoards? boards;
  bool _disposed = false;

  Future<void> load() async {
    final browse = this.browse;
    if (browse == null ||
        (discovery == null && HomeSamples.staysPassed(clock()))) {
      return;
}
    phase = BoardsPhase.loading;
    notifyListeners();
    BoardsPhase next;
    try {
      final stays = await browse.sampleStays();
      final d = discovery?.home?.defaults;
      final loaded = HomeBoards.from(
        stays,
        discovery: discovery,
        nights: d == null
            ? HomeSamples.stayNights
            : DateTime.parse(
                d.stayEnd,
              ).difference(DateTime.parse(d.stayStart)).inDays,
      );
      boards = loaded;
      next = loaded.isEmpty ? BoardsPhase.hidden : BoardsPhase.loaded;
    } on Object {
      next = BoardsPhase.failed;
    }
    if (_disposed) return;
    phase = next;
    notifyListeners();
  }

  @override
  void dispose() {
    fares.dispose();
    _disposed = true;
    super.dispose();
  }
}

/// A place chosen on a board outside Explore (signed-out My Trips' "Coast to
/// coast, and beyond"): the shell shows Explore, which opens it as its own
/// row would ([open], then Explore [take]s it).
class PlaceRequests extends ChangeNotifier {
  PlaceEntry? _pending;
  FlightIdea? _flight;
  void openFlight(FlightIdea idea) {
    _flight = idea;
    notifyListeners();
  }

  FlightIdea? takeFlight() {
    final value = _flight;
    _flight = null;
    return value;
  }

  /// Asks Explore to open [entry].
  void open(PlaceEntry entry) {
    _pending = entry;
    notifyListeners();
  }

  /// The place asked for and not yet opened, once.
  PlaceEntry? take() {
    final entry = _pending;
    _pending = null;
    return entry;
  }
}

/// Loads Explore's "Fly from Canada" board, the first time the Flights
/// vertical shows, from the web's sample fares (PM decisions 61 and 83:
/// the lowest bookable fare of each sample route, one way, economy, one
/// traveler on the sample date). It hides when that search fails, finds no
/// fare, or its date has passed on the app's clock.
class HomeFaresSource extends ChangeNotifier {
  DiscoveryController? get discovery =>
      browse is ApiHomeBrowse ? (browse as ApiHomeBrowse).discovery : null;
  HomeFaresSource({required this.browse, this.clock = systemClock});

  final HomeBrowse? browse;
  final Clock clock;

  BoardsPhase phase = BoardsPhase.hidden;
  List<Offer> fares = const [];
  DateTime? _refreshAt;
  bool _disposed = false;

  Future<void>? _pending;

  /// A pull bypasses the cache but joins a fetch already under way.
  Future<void> load({bool force = false}) {
    if (_disposed) return Future.value();
    return _pending ??= _request(force).whenComplete(() => _pending = null);
  }

  Future<void> _request(bool force) async {
    final browse = this.browse;
    if (_disposed ||
        phase == BoardsPhase.loading ||
        browse == null ||
        (discovery == null && HomeSamples.faresPassed(clock())) ||
        (!force && (_refreshAt?.isAfter(clock()) ?? false))) {
      return;
    }
    _refreshAt = null;
    fares = fares.where((o){final e=o.details["expiresAt"]; return e==null||DateTime.tryParse("$e")?.isAfter(clock())==true;}).toList();
    phase = BoardsPhase.loading;
    notifyListeners();
    BoardsPhase next;
    try {
      final offers = await browse.sampleFares();
      if (_disposed) return;
      final now = clock();
      var refresh = now.add(const Duration(minutes: 5));
      fares = offers.where((offer) {
        final raw = offer.details['expiresAt'];
        if (raw == null) return true;
        final expiry = DateTime.tryParse(raw.toString());
        if (expiry == null || !expiry.isAfter(now)) return false;
        if (expiry.isBefore(refresh)) refresh = expiry;
        return true;
      }).toList();
      if (fares.isNotEmpty) _refreshAt = refresh;
      next = fares.isEmpty ? BoardsPhase.hidden : BoardsPhase.loaded;
    } on Object {
      next = BoardsPhase.failed;
    }
    if (_disposed) return;
    phase = next;
    notifyListeners();
  }

  /// The basis line, dated by the first fare's departure as the web dates
  /// it ([HomeSamples.faresLineOn]); the sample date when no fare says.
  String get basis {
    final segment = fares.isEmpty
        ? null
        : offerSegments(fares.first.details).firstOrNull;
    final day = wallTime(segment?['departureLocal'])?.day;
    final source = discovery?.home?.defaults.flightDate;
    final fromOffer = fares.isEmpty
        ? null
        : DateTime.tryParse('${fares.first.details['startDate']}');
    if (discovery != null && day == null && fromOffer == null && source == null) {
      return '';
}
    return HomeSamples.faresLineOn(
      day ??
          fromOffer ??
          (source == null ? HomeSamples.fareDate : DateTime.parse(source)),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// "Fly from Canada": the lowest bookable fare of each of the web's sample
/// routes as a fare stub, in the web's route order. Each stub is one button
/// that opens flight results for its route on the sample date.
class FaresBoard extends StatelessWidget {
  const FaresBoard({required this.fares, required this.onFare, super.key});

  final List<Offer> fares;
  final ValueChanged<Offer> onFare;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (index, fare) in fares.indexed) ...[
        if (index > 0) const SizedBox(height: 14),
        FlightResult(offer: fare, onTap: () => onFare(fare)),
      ],
    ],
  );
}

/// "Pick up a car where you land": every rental counter this build serves,
/// under its country (sentence case, no flags), code first with its local
/// time as a place, as the counter picker lists them. Each row is one
/// button that fills the Cars ticket's pick-up.
class CountersBoard extends StatelessWidget {
  const CountersBoard({
    required this.counters,
    required this.onCounter,
    super.key,
  });

  final List<RentalLocation> counters;
  final ValueChanged<RentalLocation> onCounter;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    // Countries in the order their first counter is listed.
    final countries = <String, List<RentalLocation>>{};
    for (final counter in counters) {
      countries.putIfAbsent(counter.country, () => []).add(counter);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final MapEntry(key: country, value: listed)
            in countries.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
            child: Semantics(
              header: true,
              child: Text(
                trCopy(context, CarLabels.country(country)),
                style: t.geist(14, 640, color: t.secondary),
              ),
            ),
          ),
          for (final (index, counter) in listed.indexed) ...[
            if (index > 0) const Hairline(indent: 4),
            CounterRow(counter: counter, onTap: () => onCounter(counter)),
          ],
        ],
      ],
    );
  }
}

/// A board's title (26 / 790, the web's words) with its basis line under it
/// ("Totals for Feb 6, 2027 to Feb 8, 2027, two guests, taxes included.").
class BoardHead extends StatelessWidget {
  const BoardHead({required this.title, required this.basis, super.key});

  final String title;
  final String basis;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // A board title keeps the 1.5x title cap (PM decisions 109 and 124).
        Semantics(
          header: true,
          child: FitText.title(trCopy(context, title), style: t.boardTitle),
        ),
        const SizedBox(height: 6),
        // Its date stays whole ("Feb 6, 2027"), as every unit does (PM
        // decisions 93, 124 and 132 (7)); the words around it wrap.
        PhraseText(
          basis,
          style: t.geist(15, 450, height: 1.4, color: t.secondary),
          phrases: [PhraseText.dates],
        ),
      ],
    );
  }
}

/// "Coast to coast, and beyond": the places of the sample search set like a
/// departures board, each row one button that opens hotel results for the
/// city on the sample dates and party.
class PlacesBoard extends StatelessWidget {
  const PlacesBoard({required this.places, required this.onPlace, super.key});

  final List<PlaceEntry> places;
  final ValueChanged<PlaceEntry> onPlace;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final place in places) ...[
        const Hairline(),
        _PlaceRow(place, onTap: () => onPlace(place)),
      ],
      if (places.isNotEmpty) const Hairline(),
    ],
  );
}

class _PlaceRow extends StatelessWidget {
  const _PlaceRow(this.entry, {required this.onTap});

  final PlaceEntry entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final from = money(entry.fromPerNightMinor, entry.currency);
    final stays = entry.stays == 1 ? '1 stay' : '${entry.stays} stays';
    final quiet = t.geist(12.5, 520, height: 1.2, color: t.secondary);
    final price = Column(
      crossAxisAlignment: djlStacks(context)
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(trCopy(context, 'From'), style: quiet),
        const SizedBox(height: 2),
        Amount(from, figure: t.figS),
        const SizedBox(height: 2),
        KeptText(
          trCopy(context, 'a night · $stays'),
          style: quiet,
          plainWhenSafe: true,
        ),
      ],
    );
    final names = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // "Vancouver" is set smaller rather than broken (PM decision 109).
        FitText(
          trCopy(context, entry.place.city),
          style: t.geist(21, 740, height: 1.12, trackingEm: -.025),
        ),
        const SizedBox(height: 3),
        Text(trCopy(context, entry.place.regionLine), style: t.caption),
      ],
    );
    return Pressable(
      onTap: onTap,
      pressedScale: DjlMotion.cardPressScale,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      alignment: AlignmentDirectional.centerStart,
      semanticLabel: trCopy(
        context,
        '${entry.place.city}, ${entry.place.regionLine}. $stays, '
        'from $from a night',
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: DjlSpace.sm),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 56,
              child: AppScope.maybeOf(context)?.discovery != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: DiscoveryPhoto(
                        name: entry.place.city,
                        small: true,
                      ),
                    )
                  : PhotoFrame(
                      image: AssetImage(entry.photoAsset),
                      radius: DjlRadius.control + 2,
                      missingLabel: '',
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: djlStacks(context)
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [names, const SizedBox(height: 8), price],
                    )
                  : names,
            ),
            if (!djlStacks(context)) ...[const SizedBox(width: 8), price],
          ],
        ),
      ),
    );
  }
}

/// "Stays worth the trip": a sideways rail of the sample search's
/// photographed stays, each a 232 pt tile with its total for the sample
/// nights, one button that opens the stay's detail.
class StaysRail extends StatelessWidget {
  const StaysRail({required this.stays, required this.onStay, super.key});

  final List<StayEntry> stays;
  final ValueChanged<Offer> onStay;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (index, stay) in stays.indexed) ...[
          if (index > 0) const SizedBox(width: 14),
          _StayTile(stay, onTap: () => onStay(stay.offer)),
        ],
      ],
    ),
  );
}

class _StayTile extends StatelessWidget {
  const _StayTile(this.stay, {required this.onTap});

  final StayEntry stay;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final offer = stay.offer;
    final total = money(stay.totalMinor, offer.currency);
    // The web's own words under a stay's total.
    final basis = offer.propertyFeeMinor > 0
        ? 'total, incl. ${money(offer.propertyFeeMinor, offer.currency)} at '
              'property'
        : 'total, taxes included';
    final asset = propertyPhotoAsset(offer);
    return Pressable(
      onTap: onTap,
      pressedScale: DjlMotion.cardPressScale,
      borderRadius: BorderRadius.circular(DjlRadius.inner),
      alignment: AlignmentDirectional.topStart,
      semanticLabel: trCopy(
        context,
        '${offer.title}, ${stay.place.cityLine}, $total $basis',
      ),
      child: SizedBox(
        width: 232,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 196,
              child: AppScope.maybeOf(context)?.discovery != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: DiscoveryPhoto(name: stay.place.city),
                    )
                  : PhotoFrame(image: asset == null ? null : AssetImage(asset)),
            ),
            const SizedBox(height: DjlSpace.sm),
            // The stay's name wraps between words; a word wider than the
            // card is set smaller rather than broken (PM decisions 109 and
            // 124).
            FitText(
              trCopy(context, offer.title),
              style: t.geist(16.5, 680, height: 1.2, trackingEm: -.012),
            ),
            const SizedBox(height: 2),
            Text(trCopy(context, stay.place.cityLine), style: t.caption),
            const SizedBox(height: DjlSpace.xs),
            Amount(total, figure: t.figS),
            KeptText(
              trCopy(context, basis),
              style: t.caption,
              plainWhenSafe: true,
            ),
          ],
        ),
      ),
    );
  }
}

/// The boards while the sample search runs: rows shaped like the places
/// board (or, with [fares], like fare stubs), one polite status ("Loading
/// places", or "Loading fares" for the fares board, PM decision 129 (5)).
/// Static under reduced motion.
class BoardsLoading extends StatelessWidget {
  const BoardsLoading({
    this.fares = false,
    this.ground = DjlColor.paper,
    super.key,
  });

  /// Shapes the rows like the "Fly from Canada" fare stubs.
  final bool fares;

  /// The ground the skeleton sits on: Explore's Paper, or My Trips' Desk.
  final Color ground;

  /// The places board's loading status.
  static const loadingPlacesLabel = 'Loading places';

  /// The fares board's loading status.
  static const loadingFaresLabel = 'Loading fares';

  @override
  Widget build(BuildContext context) => Skeleton(
    label: fares ? loadingFaresLabel : loadingPlacesLabel,
    ground: ground,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SkeletonBlock(width: 260, height: 26, radius: 8),
        const SizedBox(height: 10),
        const SkeletonBlock(width: 300),
        const SizedBox(height: DjlSpace.lg),
        if (fares)
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            const SkeletonBlock(height: 132, radius: DjlRadius.document),
          ]
        else
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: DjlSpace.sm),
              child: Row(
                children: [
                  SkeletonBlock(width: 56, height: 56, radius: 16),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SkeletonBlock(width: 140, height: 18, radius: 6),
                        SizedBox(height: 8),
                        SkeletonBlock(width: 110),
                      ],
                    ),
                  ),
                  SkeletonBlock(width: 72, height: 36, radius: 8),
                ],
              ),
            ),
      ],
    ),
  );
}

/// The notice under the ticket when the sample search fails: the web's
/// line, in the Warning tone, with the offline glyph. Search still works.
class BoardsUnavailable extends StatelessWidget {
  const BoardsUnavailable({super.key});

  static const message =
      'Live prices are unavailable right now. Search still works once the '
      'service is back.';

  @override
  Widget build(BuildContext context) => const InlineNotice(
    message,
    tone: DjlTone.warning,
    icon: TravelIcons.offline,
  );
}
