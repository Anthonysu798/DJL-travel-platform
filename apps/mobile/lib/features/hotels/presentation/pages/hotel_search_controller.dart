import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/clock.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../data/hotels_repository.dart';

/// The hotel search the traveler fills in on Explore and the stays it
/// answered. Explore owns one for as long as it lives, so the search ticket
/// and the pushed results route (docs/design/mobile.md 3.2) read and change
/// the same search: both keep their state across Back, and editing the search
/// from the results never resets it.
///
/// Every rule here moved unchanged from the single search page it replaces
/// (PM decisions 21, 25, 30, 46, 47 and 58).
class HotelSearchController extends ChangeNotifier {
  HotelSearchController({required this.repository, this.clock = systemClock});

  final HotelsRepository repository;
  final Clock clock;

  final destination = TextEditingController();
  final errors = FieldErrors();

  /// Holds searching while the API's Retry-After wait runs (PM decision 47,
  /// as on the cars page): Search, the chip and Retry wait for it.
  final retry = RetryGate();

  late final DateTime today = calendarDay(clock());
  late DateTime checkIn = addDays(today, 30);
  late DateTime checkOut = addDays(today, 32);
  int guests = 1;
  List<Offer>? offers;

  /// The last search sent, as the results' search stub shows it.
  HotelSearch? sent;
  String? message;

  /// The failure behind [message], so the ticket can word an offline answer
  /// as a warning (mobile.md 6.15). Never shown or logged as is.
  Object? failure;

  /// Whether the search [message] answers can be tried again as it is (the
  /// results' Retry): not a refusal of the request itself (a 4xx), which
  /// the same search would meet again.
  bool messageRetryable = false;

  /// Whether the search [message] answers is the server's NOT_SUPPORTED:
  /// hotel inventory is not enabled on this account (the provider sandbox
  /// before Duffel Stays is granted). The results show a calm state for it,
  /// not an error with Retry.
  bool get unsupported => isHotelsNotEnabled(failure);

  /// "Places we cover" in the destination picker: the cities of Explore's
  /// sample stay search (PM decision 61), never invented. Empty until that
  /// search answers, and when it fails.
  List<DestinationSuggestion> places = const [];

  /// Whether the read behind [places] failed (PM decision 134 (1), FAB-5):
  /// the destination picker then says so in one quiet line instead of
  /// "Places we cover", and reads them again ([rereadPlaces]) as it opens.
  bool get placesFailed => _placesFailed;
  bool _placesFailed = false;

  /// Reads [places] again (Explore's sample stay search), as the screen
  /// that reads them reports ([reportPlaces]); null where nothing can.
  Future<void> Function()? rereadPlaces;

  /// Changes whenever [places] or [placesFailed] do, so an open
  /// destination picker shows a read's answer.
  Listenable get placesChanged => _placesChanged;
  final _placesChanged = ValueNotifier<int>(0);

  /// Takes the answer of a read of the places: the places it found
  /// ([answer]), whether it [failed], and how to [reread] them. While a
  /// read is still [reading], what the last read answered stands, so a
  /// failure stays said until a read answers.
  void reportPlaces(
    List<DestinationSuggestion> answer, {
    bool reading = false,
    bool failed = false,
    Future<void> Function()? reread,
  }) {
    if (reread != null) rereadPlaces = reread;
    if (reading || _disposed) return;
    places = answer;
    _placesFailed = failed;
    _placesChanged.value++;
  }

  bool searching = false;
  bool lowestFirst = false;

  /// "Refundable only", sent to the server as refundable=true (PM decision
  /// 21). The list shows what the server kept; the app filters no tiers.
  bool refundable = false;

  /// A "Refundable only" re-search is running while results are listed (PM
  /// decision 30a): the list and the chips stay, marked as updating.
  bool refining = false;

  /// A failed "Refundable only" re-search (PM decision 30b/c): its message,
  /// and the chip value Retry asks for again (null when the server refused
  /// the filter, so Retry is not offered).
  ({String message, bool? retry})? filterFailure;

  bool _disposed = false;

  /// Whether the results pushed for the search just sent are still arriving
  /// over the page that sent it ([holdWhileOpening]): the ticket keeps its
  /// busy label and its height meanwhile, so it never resets on screen
  /// before the results cover it (PM decision 121).
  bool get opening => _opening > 0;
  var _opening = 0;

  /// Holds [opening] until [shown] completes (the results route has covered
  /// the page, or closed before it got there).
  void holdWhileOpening(Future<Object?> shown) {
    _opening++;
    _changed();
    shown.whenComplete(() {
      _opening--;
      _changed();
    });
  }

  /// Focus nodes for fields this controller validates when no form on screen
  /// started the check (a chip on the results route): never attached, so a
  /// refused field never pulls focus off the chip.
  final _unattached = <String, FocusNode>{};

  FocusNode _node(Map<String, FocusNode> focus, String id) =>
      focus[id] ?? _unattached.putIfAbsent(id, FocusNode.new);

  ValidatedField destinationField([Map<String, FocusNode> focus = const {}]) =>
      ValidatedField(
        'destination',
        _node(focus, 'destination'),
        () => FieldRules.destination(destination.text),
      );

  ValidatedField datesField([Map<String, FocusNode> focus = const {}]) =>
      ValidatedField(
        'dates',
        _node(focus, 'dates'),
        // "Today" is read at check time so a page left open overnight still
        // refuses a check-in that has become past.
        () => FieldRules.stayDates(
          checkIn,
          checkOut,
          today: calendarDay(clock()),
        ),
      );

  /// The listed stays in the chosen order ("Lowest total" is a client sort
  /// of the loaded results by stay total), or null before any answer.
  List<Offer>? get sorted {
    final list = offers?.toList();
    if (lowestFirst) {
      list?.sort((a, b) => stayTotal(a).compareTo(stayTotal(b)));
    }
    return list;
  }

  /// Whether the results are on screen: after an answer, and while a filter
  /// re-search keeps them listed.
  bool get shown => offers != null && (!searching || refining);

  /// The count heading as the screen shows it, which VoiceOver is told once
  /// a filter re-search answers (PM decision 46). Null while no count is
  /// shown.
  String? get countLabel {
    final list = offers;
    if (list == null || !shown) return null;
    return list.length == 1 ? '1 stay' : '${list.length} stays';
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  /// Sets check-in or check-out from the date picker; a check-out that is no
  /// longer after check-in moves to the next day.
  void chooseDate({required bool checkIn, required DateTime selection}) {
    if (checkIn) {
      this.checkIn = selection;
      if (!checkOut.isAfter(selection)) checkOut = addDays(selection, 1);
    } else {
      checkOut = selection;
    }
    _changed();
    errors.recheck(datesField());
  }

  /// Sets both stay dates from the range calendar.
  void chooseRange({required DateTime checkIn, required DateTime checkOut}) {
    this.checkIn = calendarDay(checkIn);
    this.checkOut = calendarDay(checkOut);
    _changed();
    errors.recheck(datesField());
  }

  void setGuests(int value) {
    guests = value.clamp(minGuests, maxGuests);
    _changed();
  }

  /// The fewest and most guests a search may carry.
  static const minGuests = 1;
  static const maxGuests = 9;

  /// Sets the destination from the picker and re-checks it while it shows
  /// an error.
  void setDestination(String value) {
    destination.text = value;
    _changed();
    destinationEdited();
  }

  /// Fills the ticket with a search the traveler ran before (a recent
  /// search) or a board's sample search: the place, and the dates and party
  /// when it carries them. Nothing is searched until the traveler asks.
  void restore({
    required String destination,
    DateTime? checkIn,
    DateTime? checkOut,
    int? guests,
  }) {
    this.destination.text = destination;
    if (checkIn != null && checkOut != null && checkOut.isAfter(checkIn)) {
      this.checkIn = calendarDay(checkIn);
      this.checkOut = calendarDay(checkOut);
    }
    if (guests != null) this.guests = guests.clamp(minGuests, maxGuests);
    _changed();
    errors.recheck(destinationField());
    errors.recheck(datesField());
  }

  /// The nights between check-in and check-out as entered.
  int get nights => daysBetween(checkIn, checkOut);

  void setLowestFirst(bool value) {
    lowestFirst = value;
    _changed();
  }

  /// Re-checks the destination while it shows an error.
  void destinationEdited() => errors.recheck(destinationField());

  /// Searches with the entered fields. [focus] holds the focus nodes of the
  /// form that asked, so a refused field takes focus there.
  ///
  /// A search started from the "Refundable only" chip passes the chip's
  /// previous value as [revertTo]: it leaves focus on that chip, so a screen
  /// reader stays where the traveler is, and keeps the listed results while
  /// it runs (PM decision 30). The chip goes back to [revertTo] when the
  /// entered fields are refused (no search is sent) or that search fails; the
  /// previous results then stay listed with the failure under the filter row
  /// (decision 46).
  ///
  /// A Retry-After answer holds every search until its wait has passed
  /// (decision 47). On iOS, VoiceOver is told "Updating results" when a
  /// filter re-search starts, then its new count or its failure, from
  /// [announceFrom] (the results page).
  ///
  /// Returns whether a new search (not a filter re-search) answered with
  /// stays, so the form can show them.
  Future<bool> search({
    Map<String, FocusNode> focus = const {},
    bool? revertTo,
    BuildContext? announceFrom,
  }) async {
    if (searching || retry.waiting) return false;
    if (!errors.validate([destinationField(focus), datesField(focus)])) {
      message = null;
      failure = null;
      messageRetryable = false;
      filterFailure = null;
      if (revertTo != null) refundable = revertTo;
      _changed();
      return false;
    }
    final isRefining = revertTo != null && offers != null;
    final requested = refundable;
    if (revertTo == null) FocusManager.instance.primaryFocus?.unfocus();
    searching = true;
    refining = isRefining;
    message = null;
    failure = null;
    messageRetryable = false;
    filterFailure = null;
    _changed();
    if (isRefining && announceFrom != null) {
      announceFilterState(
        announceFrom,
        () => refining ? updatingResultsLabel : null,
      );
    }
    final request = HotelSearch(
      destination: destination.text,
      checkIn: checkIn,
      checkOut: checkOut,
      guests: guests,
      refundable: refundable,
    );
    sent = request;
    var answered = false;
    try {
      final result = await repository.search(request);
      if (!_disposed) {
        // The held search ran again and answered: an ended wait's room goes
        // (PM decision 134 (1)).
        retry.release();
        offers = result;
        answered = !isRefining;
        _changed();
        if (isRefining && announceFrom != null && announceFrom.mounted) {
          announceFilterState(
            announceFrom,
            () => searching ? null : countLabel,
          );
        }
      }
    } on Object catch (problem) {
      if (!_disposed) {
        retry.holdFor(problem);
        final failure = (
          message: hotelFailureMessage(problem),
          retry: refusesFilterSearch(problem) ? null : requested,
        );
        if (isRefining) {
          // The list still shows what the server kept for the previous
          // value, so the chip says that value again.
          refundable = revertTo;
          filterFailure = failure;
        } else {
          message = failure.message;
          this.failure = problem;
          messageRetryable =
              failure.retry != null && !isHotelsNotEnabled(problem);
          offers = null;
        }
        _changed();
        if (isRefining && announceFrom != null && announceFrom.mounted) {
          announceFilterState(
            announceFrom,
            () => identical(filterFailure, failure)
                ? filterFailureAnnouncement(failure.message, retry)
                : null,
          );
        }
      }
    } finally {
      if (!_disposed) {
        searching = false;
        refining = false;
        _changed();
      }
    }
    return answered;
  }

  /// Turns "Refundable only" on or off and searches again, so the server
  /// applies its refundable=true filter to the shown results.
  ///
  /// The chip stays enabled while that search runs (a disabled chip gives up
  /// focus, and a screen reader would lose its place); a toggle meanwhile is
  /// ignored, so only one search runs and the chip keeps its state.
  ///
  /// The list shows only what the server kept, so the chip never reads as
  /// applied to a list it did not filter: when the entered fields are refused
  /// (the destination was cleared, or the check-in has become past) no search
  /// is sent and the chip goes back to its previous state. While a
  /// Retry-After wait runs (decision 47) a toggle is ignored too.
  void toggleRefundable(bool value, {BuildContext? announceFrom}) {
    if (searching || retry.waiting) return;
    final previous = refundable;
    refundable = value;
    _changed();
    if (offers != null) {
      search(revertTo: previous, announceFrom: announceFrom);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    destination.dispose();
    for (final node in _unattached.values) {
      node.dispose();
    }
    errors.dispose();
    retry.dispose();
    _placesChanged.dispose();
    super.dispose();
  }
}

/// The server's NOT_SUPPORTED answer to a hotel search: this account has no
/// hotel inventory (the API code arrives lower-cased as `not_supported`).
bool isHotelsNotEnabled(Object? problem) =>
    problem is TravelFailure && problem.code == 'not_supported';

/// What the traveler reads when hotel inventory is not enabled.
const hotelsNotEnabledMessage =
    "Hotel inventory isn't enabled on this test account yet.";

/// A hotel search failure in the traveler's words.
String hotelFailureMessage(Object problem) => isHotelsNotEnabled(problem)
    ? hotelsNotEnabledMessage
    : errorMessage(problem);

/// What a stay costs in all: the online total plus any fee paid at the
/// property ("Lowest total" sorts by it).
int stayTotal(Offer offer) =>
    offer.details['stayTotalMinor'] as int? ??
    offer.totalMinor + offer.propertyFeeMinor;

/// The calendar days from [from] to [to] (a stay's nights).
int daysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// "1 guest", "2 guests".
String guestsLabel(int guests) => guests == 1 ? '1 guest' : '$guests guests';

/// "1 night", "2 nights".
String nightsLabel(int nights) => nights == 1 ? '1 night' : '$nights nights';

/// A place the destination picker offers: a city of Explore's sample stay
/// search with its region and how many stays that search listed there.
@immutable
class DestinationSuggestion {
  const DestinationSuggestion({
    required this.city,
    required this.region,
    required this.stays,
  });

  final String city;

  /// "Ontario, Canada", or the country alone.
  final String region;
  final int stays;

  /// "Ontario, Canada · 2 stays".
  String get detail => '$region · ${stays == 1 ? '1 stay' : '$stays stays'}';

  /// Whether the traveler's [query] names this place (city or region).
  bool matches(String query) {
    final needle = query.trim().toLowerCase();
    return needle.isEmpty || '$city $region'.toLowerCase().contains(needle);
  }
}
