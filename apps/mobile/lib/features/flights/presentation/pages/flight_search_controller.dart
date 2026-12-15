import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/cancellation.dart';
import '../../../../core/app_config.dart';
import '../../../../core/clock.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../data/flights_repository.dart';
import '../widgets/flight_kind_view.dart';

/// "Any cabin": no cabin is sent, and every listed fare is shown.
const anyCabin = 'Any cabin';

// Supplier cabin codes use snake_case. Keep distinct fare families distinct.
String _cabinKey(Object? value) =>
    value is String ? value.trim().toLowerCase().replaceAll('_', ' ') : '';

/// How far ahead a departure may be chosen: the API's 550 days (contract
/// `startDate`, "at most 550 days ahead").
const flightBookingHorizonDays = 550;

/// The cabin choices, chosen on the device over the listed fares.
const cabins = [
  anyCabin,
  'Economy',
  if (!providerSandbox) 'Economy Light',
  'Premium Economy',
  'Business',
];

/// The flight search the traveler fills in on Explore and the fares it
/// answered. Explore owns one for as long as it lives, so the search ticket
/// and the pushed results route (docs/design/mobile.md 3.2) read and change
/// the same search and both keep their state across Back.
///
/// Every rule here moved unchanged from the single search page it replaces
/// (PM decisions 25, 26, 30, 46 and 47).
class FlightSearchController extends ChangeNotifier {
  FlightSearchController({required this.repository, this.clock = systemClock});

  final FlightsRepository repository;
  final Clock clock;

  final errors = FieldErrors();

  /// Holds searching while the API's Retry-After wait runs (PM decision 47,
  /// as on the cars page): Search, the chip and Retry wait for it.
  final retry = RetryGate();
  late final DateTime today = calendarDay(clock());
  String origin = 'YYZ';
  String destination = providerSandbox ? 'YVR' : 'BZE';
  bool roundTrip = false;
  late DateTime depart = addDays(today, 31);
  late DateTime returnDate = addDays(today, 38);
  int passengers = 1;
  String cabin = anyCabin;
  List<Offer>? offers;

  /// The last search sent, as the results' search stub shows it.
  FlightSearch? sent;
  String? message;

  /// Whether [message] is the lost-connection sentence (shown in the
  /// Warning tone with the wifi-off glyph, mobile.md 6.15).
  bool messageOffline = false;

  /// Whether the search [message] answers can be tried again as it is: not
  /// a refusal of the request itself (a 4xx), which the same search would
  /// meet again.
  bool messageRetryable = false;
  bool searching = false;
  bool nonstop = false;
  bool lowestFirst = false;

  /// "Refundable only", sent to the server as refundable=true. The list is
  /// also re-checked on the app clock, so a fare whose tier ended since the
  /// search no longer shows under the filter.
  bool refundable = false;

  /// The "Refundable only" value the listed fares were searched with. The
  /// app-clock re-check follows it, not the chip, so a re-search that is
  /// still running keeps the previous list as it was (PM decision 30a).
  bool listedRefundable = false;

  /// A "Refundable only" re-search is running while fares are listed (PM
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

  /// Focus nodes for fields validated when no form on screen started the
  /// check (a chip on the results route): never attached, so a refused field
  /// never pulls focus off the chip.
  final _unattached = <String, FocusNode>{};

  FocusNode _node(Map<String, FocusNode> focus, String id) =>
      focus[id] ?? _unattached.putIfAbsent(id, FocusNode.new);

  ValidatedField airportsField([Map<String, FocusNode> focus = const {}]) =>
      ValidatedField(
        'destination',
        _node(focus, 'destination'),
        () => FieldRules.differentAirports(origin, destination),
      );

  ValidatedField datesField([Map<String, FocusNode> focus = const {}]) =>
      ValidatedField(
        'dates',
        _node(focus, 'dates'),
        () => FieldRules.flightDates(
          depart,
          roundTrip ? returnDate : null,
          today: calendarDay(clock()),
        ),
      );

  /// The last day a departure may be chosen on (550 days ahead).
  DateTime get lastDepartDay => addDays(today, flightBookingHorizonDays);

  /// The last day a return may be chosen on for a departure on [from]
  /// (within 365 days of it, [FieldRules.maxReturnDays]).
  DateTime lastReturnDay(DateTime from) =>
      addDays(from, FieldRules.maxReturnDays);

  /// "1 passenger", "2 passengers".
  static String passengersLabel(int count) =>
      count == 1 ? '1 passenger' : '$count passengers';

  /// The party and cabin as the ticket's stub and the sheet title read them:
  /// "1 passenger · Any cabin".
  String get partyLabel => '${passengersLabel(passengers)} · $cabin';

  /// [code]'s airport name, or null when the airport list has none: the
  /// code is then shown and spoken once, never as its own name (PM decision
  /// 125).
  String? airportName(String code) {
    for (final airport in repository.airports) {
      if (airport.code == code) return airport.name;
    }
    return null;
  }

  /// The listed fares the chips and the cabin keep, in the chosen order, or
  /// null before any answer. "Nonstop", the cabin and "Lowest total" apply
  /// on the device over the listed fares.
  List<Offer>? get visible {
    final now = clock();
    final list = offers?.where((offer) {
      return (!nonstop ||
              offerSegments(
                offer.details,
              ).every((segment) => segment['stops'] == 0)) &&
          (cabin == anyCabin ||
              _cabinKey(offer.details['cabin']) == _cabinKey(cabin)) &&
          (!listedRefundable || refundableNow(offer, now));
    }).toList();
    if (lowestFirst) {
      list?.sort((a, b) => a.totalMinor.compareTo(b.totalMinor));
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
    final list = visible;
    if (list == null || !shown) return null;
    return list.length == 1 ? '1 fare' : '${list.length} fares';
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void setRoundTrip(bool value) {
    roundTrip = value;
    _changed();
    errors.recheck(datesField());
  }

  /// Sets the departure or the return from the date picker; a return that is
  /// no longer after the departure moves to the next day.
  void chooseDate({required bool outbound, required DateTime selection}) {
    if (outbound) {
      depart = selection;
      if (!returnDate.isAfter(selection)) returnDate = addDays(selection, 1);
    } else {
      returnDate = selection;
    }
    _changed();
    errors.recheck(datesField());
  }

  /// Sets the dates chosen in the dates sheet at once: the departure, and
  /// the return when [returnDate] is given (which makes it a round trip).
  /// Without one the trip type stays, and a return that is no longer after
  /// the departure moves to the next day, as [chooseDate] does.
  void chooseDates({required DateTime depart, DateTime? returnDate}) {
    this.depart = depart;
    if (returnDate != null) {
      roundTrip = true;
      this.returnDate = returnDate;
    } else if (!this.returnDate.isAfter(depart)) {
      this.returnDate = addDays(depart, 1);
    }
    _changed();
    errors.recheck(datesField());
  }

  /// Swaps the departure and arrival airports (the ticket's swap button).
  void swapAirports() {
    final from = origin;
    origin = destination;
    destination = from;
    _changed();
    errors.recheck(airportsField());
  }

  void chooseAirport({required bool outbound, required String code}) {
    if (outbound) {
      origin = code;
    } else {
      destination = code;
    }
    _changed();
    errors.recheck(airportsField());
  }

  void setPassengers(int value) {
    passengers = value;
    _changed();
  }

  void setCabin(String value) {
    cabin = value;
    _changed();
  }

  /// Applies the passengers and cabin sheet's draft at once, from its
  /// "Done" (PM decision 129 (1)).
  void chooseParty({required int passengers, required String cabin}) {
    this.passengers = passengers;
    this.cabin = cabin;
    _changed();
  }

  /// A nearby day changes only the departure. Do not silently move a return.
  Future<void> searchDay(DateTime day) async {
    if (searching ||
        retry.waiting ||
        day.isBefore(calendarDay(clock())) ||
        day.isAfter(lastDepartDay) ||
        (roundTrip &&
            (!day.isBefore(returnDate) ||
                returnDate.isAfter(lastReturnDay(day))))) {
      return;
    }
    chooseDate(outbound: true, selection: day);
    await search();
  }

  bool get hasRestrictions => refundable || nonstop || cabin != anyCabin;

  Future<void> clearRestrictions() async {
    if (searching || retry.waiting) return;
    final needsRequest = refundable || cabin != anyCabin;
    nonstop = false;
    refundable = false;
    cabin = anyCabin;
    if (needsRequest) {
      await search();
    } else {
      _changed();
    }
  }

  void setNonstop(bool value) {
    nonstop = value;
    _changed();
  }

  void setLowestFirst(bool value) {
    lowestFirst = value;
    _changed();
  }

  /// Searches with the entered fields. [focus] holds the focus nodes of the
  /// form that asked, so a refused field takes focus there.
  ///
  /// A search started from the "Refundable only" chip passes the chip's
  /// previous value as [revertTo] and keeps the listed fares while it runs
  /// (PM decision 30). The chip goes back to [revertTo] when the entered
  /// fields are refused (no search is sent, as for hotels since PM decision
  /// 21) or that search fails; the previous fares then stay listed with the
  /// failure under the filter row (decision 46).
  ///
  /// A Retry-After answer holds every search until its wait has passed
  /// (decision 47). On iOS, VoiceOver is told "Updating results" when a
  /// filter re-search starts, then its new count or its failure, from
  /// [announceFrom] (the results page).
  ///
  /// Returns whether a new search (not a filter re-search) answered with
  /// fares, so the form can show them.
  Future<bool> search({
    Map<String, FocusNode> focus = const {},
    bool? revertTo,
    BuildContext? announceFrom,
  }) async {
    if (searching || retry.waiting) return false;
    if (!errors.validate([airportsField(focus), datesField(focus)])) {
      message = null;
      messageOffline = false;
      messageRetryable = false;
      filterFailure = null;
      if (revertTo != null) refundable = revertTo;
      _changed();
      return false;
    }
    final isRefining = revertTo != null && offers != null;
    final requested = refundable;
    searching = true;
    refining = isRefining;
    message = null;
    messageOffline = false;
    messageRetryable = false;
    filterFailure = null;
    _changed();
    if (isRefining && announceFrom != null) {
      announceFilterState(
        announceFrom,
        () => refining ? updatingResultsLabel : null,
      );
    }
    final request = FlightSearch(
      origin: origin,
      destination: destination,
      depart: depart,
      returnDate: roundTrip ? returnDate : null,
      passengers: passengers,
      cabin: cabin == anyCabin ? null : cabin,
      refundable: refundable,
    );
    sent = request;
    var answered = false;
    try {
      final results = await repository.search(request);
      if (!_disposed) {
        // The held search ran again and answered: an ended wait's room goes
        // (PM decision 134 (1)).
        retry.release();
        offers = results;
        listedRefundable = requested;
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
          message: errorMessage(problem),
          retry: refusesFilterSearch(problem) ? null : requested,
        );
        if (isRefining) {
          // The list still shows what the server kept for the previous
          // value, so the chip says that value again.
          refundable = revertTo;
          filterFailure = failure;
        } else {
          message = failure.message;
          messageOffline =
              problem is TravelFailure && problem.code == 'offline';
          messageRetryable = failure.retry != null;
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
  /// The chip stays enabled while that search runs (PM decision 25, as for
  /// hotels): a disabled chip gives up keyboard, switch-access and screen
  /// reader focus. A toggle meanwhile is ignored, so only one search runs
  /// and the chip keeps its state, as does a toggle while a Retry-After wait
  /// runs (decision 47). The search leaves focus where it is.
  void toggleRefundable(bool value, {BuildContext? announceFrom}) {
    if (searching || retry.waiting) return;
    final previous = refundable;
    refundable = value;
    _changed();
    if (offers != null) search(revertTo: previous, announceFrom: announceFrom);
  }

  @override
  void dispose() {
    _disposed = true;
    for (final node in _unattached.values) {
      node.dispose();
    }
    errors.dispose();
    retry.dispose();
    super.dispose();
  }
}
