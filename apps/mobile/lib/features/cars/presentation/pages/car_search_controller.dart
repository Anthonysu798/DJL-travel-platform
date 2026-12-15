import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/cancellation.dart';
import '../../../../core/clock.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/server_fields.dart';
import '../../../../shared/widgets/filter_refresh.dart';
import '../../data/cars_repository.dart';
import '../../domain/rental_counters.dart';
import '../../domain/rental_rules.dart';
import '../widgets/car_kind_view.dart';

/// A rental's two dates and two times, as the dates and times sheet keeps
/// them while it is open ([CarSearchController.when]).
typedef RentalWhen = ({
  DateTime pickupDate,
  String pickupTime,
  DateTime dropoffDate,
  String dropoffTime,
});

/// Result order. Recommended keeps the server's order.
enum CarSort {
  recommended('Recommended'),
  price('Lowest price'),
  priceDesc('Highest price');

  const CarSort(this.label);
  final String label;
}

/// The result filters, applied on the device to the last search.
///
/// [freeCancellation] is the "Free cancellation only" value the listed
/// results were searched with: the server already kept free rates only
/// (refundable=true, PM decision 30), and the device checks them again on
/// its clock, so a rate whose free tier ends while the list is open drops
/// out at that instant. The chip itself is the page's requested value.
@immutable
class CarFilters {
  const CarFilters({
    this.vehicleClass,
    this.transmission,
    this.supplier,
    this.freeCancellation = false,
    this.minSeats,
    this.sort = CarSort.recommended,
  });

  final String? vehicleClass;
  final String? transmission;
  final String? supplier;
  final bool freeCancellation;
  final int? minSeats;
  final CarSort sort;

  CarFilters copyWith({
    String? Function()? vehicleClass,
    String? Function()? transmission,
    String? Function()? supplier,
    bool? freeCancellation,
    int? Function()? minSeats,
    CarSort? sort,
  }) => CarFilters(
    vehicleClass: vehicleClass == null ? this.vehicleClass : vehicleClass(),
    transmission: transmission == null ? this.transmission : transmission(),
    supplier: supplier == null ? this.supplier : supplier(),
    freeCancellation: freeCancellation ?? this.freeCancellation,
    minSeats: minSeats == null ? this.minSeats : minSeats(),
    sort: sort ?? this.sort,
  );

  /// [offers] that pass every filter, in [sort] order. [now] is the screen's
  /// clock, so a free tier whose deadline has passed is not kept as free.
  List<Offer> apply(List<Offer> offers, {DateTime? now}) {
    final matches = offers.where((offer) {
      final car = carDetailsOf(offer.details);
      if (car == null) return false;
      return (vehicleClass == null || car.vehicleClass == vehicleClass) &&
          (transmission == null || car.transmission == transmission) &&
          (supplier == null || car.supplier == supplier) &&
          (!freeCancellation || freeCancellationNow(offer, now: now)) &&
          (minSeats == null || car.seats >= minSeats!);
    }).toList();
    switch (sort) {
      case CarSort.recommended:
        break;
      case CarSort.price:
        matches.sort((a, b) => a.totalMinor.compareTo(b.totalMinor));
      case CarSort.priceDesc:
        matches.sort((a, b) => b.totalMinor.compareTo(a.totalMinor));
    }
    return matches;
  }
}

/// The rental search the traveler fills in on Explore and the cars it
/// answered, page by page. Explore owns one for as long as it lives, so the
/// search ticket and the pushed results route (docs/design/mobile.md 3.2)
/// read and change the same search and both keep their state across Back.
///
/// Every rule here moved unchanged from the single search page it replaces
/// (PM decisions 19, 30, 45, 46 and 47).
class CarSearchController extends ChangeNotifier {
  CarSearchController({required this.repository, this.clock = systemClock});

  final CarsRepository repository;
  final Clock clock;

  final errors = FieldErrors();
  final retry = RetryGate();

  late RentalLocation pickup = counter('YYZ');
  late RentalLocation dropoff = pickup;
  bool differentDropoff = false;
  late DateTime pickupDate = addDays(today, 30);
  String pickupTime = defaultTime;
  late DateTime dropoffDate = addDays(pickupDate, 3);
  String dropoffTime = defaultTime;

  /// The ticket's time at both ends until the traveler picks one, and what
  /// a recent search kept without its times restores (PM decision 125).
  static const defaultTime = '10:00';
  DriverAgeBand? driverAge = DriverAgeBand.age25To69;

  List<Offer>? offers;

  /// The request the listed [offers] answered: Show more pages it.
  RentalRequest? searched;

  /// The last request sent, as the results' search stub shows it.
  RentalRequest? sent;
  String? nextCursor;
  CarFilters filters = const CarFilters();
  String? message;

  /// [message] says the connection was interrupted (code offline): the
  /// screens show it in the Warning tone with the wifi-off glyph, as every
  /// offline region does (mobile.md 6.15).
  bool messageOffline = false;

  /// Whether the new search [message] answers can be tried again as it is
  /// (the results' Retry): not a refusal of the request itself (a 4xx),
  /// which the same search would meet again.
  bool messageRetryable = false;

  /// The server's refusal of a new search that names a field of the ticket
  /// (its exact sentence, also shown under that field): the results show
  /// it with "Change search", since retrying the same search would meet it
  /// again (PM decision 121).
  String? refusal;
  bool searching = false;
  bool loadingMore = false;

  /// "Free cancellation only" as the chip shows it, sent to the server as
  /// refundable=true. The listed results follow [CarFilters.freeCancellation]
  /// instead, so a re-search still running keeps the previous list as it was
  /// (PM decision 30a).
  bool freeOnly = false;

  /// A "Free cancellation only" re-search is running while cars are listed
  /// (PM decision 30a): the list and the filters stay, marked as updating.
  bool refining = false;

  /// A failed "Free cancellation only" re-search (PM decision 30b/c): its
  /// message, the chip value Retry asks for again (null when the server
  /// refused the request, so Retry is not offered), and whether the
  /// connection was interrupted (code offline), which the results show in
  /// the Warning tone with the wifi-off glyph (mobile.md 6.15).
  ({String message, bool? retry, bool offline})? filterFailure;

  /// The count heading as the last frame showed it, which VoiceOver is told
  /// once a filter re-search answers (PM decision 46). The results page sets
  /// it while it builds; null while no count is shown.
  String? countShown;

  // Increments with every new search so a late page of an earlier search is
  // never appended to the current results.
  int _generation = 0;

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

  DateTime get now => clock().toUtc();
  DateTime get today => RentalRules.counterToday(pickup, now);

  RentalLocation counter(String code) => repository.counters.firstWhere(
    (counter) => counter.code == code,
    orElse: () => repository.counters.first,
  );

  RentalRequest get request => RentalRequest(
    pickup: pickup,
    dropoff: differentDropoff ? dropoff : pickup,
    pickupDate: pickupDate,
    pickupTime: pickupTime,
    dropoffDate: dropoffDate,
    dropoffTime: dropoffTime,
    driverAge: driverAge,
    refundable: freeOnly,
  );

  RentalProblems _problems() => RentalRules.check(request, now: now);

  FocusNode _node(Map<String, FocusNode> focus, String id) =>
      focus[id] ?? _unattached.putIfAbsent(id, FocusNode.new);

  ValidatedField _dropoffField(Map<String, FocusNode> focus) => ValidatedField(
    'dropoff',
    _node(focus, 'dropoff'),
    () => _problems().dropoff,
  );

  ValidatedField _pickupWhenField(Map<String, FocusNode> focus) =>
      ValidatedField(
        'pickupWhen',
        _node(focus, 'pickupWhen'),
        () => _problems().pickupWhen,
      );

  ValidatedField _dropoffWhenField(Map<String, FocusNode> focus) =>
      ValidatedField(
        'dropoffWhen',
        _node(focus, 'dropoffWhen'),
        () => _problems().dropoffWhen,
      );

  ValidatedField _ageField(Map<String, FocusNode> focus) => ValidatedField(
    'driverAge',
    _node(focus, 'driverAge'),
    () => _problems().driverAge,
  );

  List<ValidatedField> _fields([Map<String, FocusNode> focus = const {}]) => [
    _dropoffField(focus),
    _pickupWhenField(focus),
    _dropoffWhenField(focus),
    _ageField(focus),
  ];

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  void _recheckAll() {
    for (final field in _fields()) {
      errors.recheck(field);
    }
  }

  /// Other counters in the pickup country, for a one-way rental.
  List<RentalLocation> get oneWayCounters => [
    for (final counter in repository.counters)
      if (counter.country == pickup.country && counter.code != pickup.code)
        counter,
  ];

  void chooseCounter({required bool pickup, required String code}) {
    if (pickup) {
      this.pickup = counter(code);
      // A drop-off that is now the pickup itself, or not a one-way counter
      // for it (another country), no longer describes a valid one-way
      // rental: start over from a same-location return.
      if (!oneWayCounters.any((counter) => counter.code == dropoff.code)) {
        dropoff = this.pickup;
        differentDropoff = false;
      }
    } else {
      dropoff = counter(code);
    }
    _changed();
    _recheckAll();
  }

  void setDifferentDropoff(bool value) {
    differentDropoff = value;
    if (value && dropoff.code == pickup.code) {
      dropoff = oneWayCounters.first;
    }
    _changed();
    _recheckAll();
  }

  void chooseDate({required bool pickup, required DateTime selection}) {
    if (pickup) {
      pickupDate = selection;
      if (dropoffDate.isBefore(selection)) {
        dropoffDate = addDays(selection, 1);
      }
    } else {
      dropoffDate = selection;
    }
    _changed();
    _recheckAll();
  }

  void setTime({required bool pickup, required String? value}) {
    if (value == null) return;
    if (pickup) {
      pickupTime = value;
    } else {
      dropoffTime = value;
    }
    _changed();
    _recheckAll();
  }

  void setDriverAge(DriverAgeBand band) {
    driverAge = band;
    _changed();
    errors.recheck(_ageField(const {}));
  }

  /// The rental's dates and times as one value: what the dates and times
  /// sheet opens on and puts back when it closes without Done.
  RentalWhen get when => (
    pickupDate: pickupDate,
    pickupTime: pickupTime,
    dropoffDate: dropoffDate,
    dropoffTime: dropoffTime,
  );

  /// Keeps the dates and times sheet's draft ([when], from Done): the one
  /// way a draft reaches the ticket (PM decisions 129 (1) and 132 (4)).
  /// A draft that breaks a rule shows that rule on the ticket at once,
  /// under the date fields it concerns, as Search would (PM decisions 118
  /// and 132 (11)); a rule it resolves clears.
  void commitWhen(RentalWhen when) {
    if (_disposed) return;
    if (this.when != when) {
      pickupDate = when.pickupDate;
      pickupTime = when.pickupTime;
      dropoffDate = when.dropoffDate;
      dropoffTime = when.dropoffTime;
      _changed();
    }
    final problems = _problems();
    for (final (field, message) in [
      (_pickupWhenField(const {}), problems.pickupWhen),
      (_dropoffWhenField(const {}), problems.dropoffWhen),
    ]) {
      if (message == null) {
        errors.recheck(field);
      } else if (errors[field.id] != message) {
        errors.show(field.id, message);
      }
    }
    _recheckAll();
  }

  /// Whether the rule shown for one end of the rental ([message], under
  /// that end's date) is about its time as well, so the ticket marks the
  /// time cell too (PM decision 132 (11)): a pick-up time in the past on
  /// today or later, a time outside counter hours, a local time a clock
  /// change skips, or a drop-off on the pick-up day at or before the
  /// pick-up time.
  bool timeRuleShown({required bool pickup}) {
    final message = errors[pickup ? 'pickupWhen' : 'dropoffWhen'];
    if (message == null) return false;
    if (message == RentalRules.clockChange) return true;
    if (pickup) {
      return message == RentalRules.counterHours ||
          (message == RentalRules.futurePickup &&
              !calendarDay(pickupDate).isBefore(today));
    }
    return message == RentalRules.dropoffOrder &&
        calendarDay(dropoffDate) == calendarDay(pickupDate);
  }

  void setFilters(CarFilters value) {
    filters = value;
    _changed();
  }

  /// Server field names (Error.error.field) and the input each belongs to.
  Map<String, ValidatedField> _serverInputs(Map<String, FocusNode> focus) =>
      ServerFields.map({
        ServerFields.pickupDate: _pickupWhenField(focus),
        ServerFields.dropoffDate: _dropoffWhenField(focus),
        {'driverAge'}: _ageField(focus),
        if (differentDropoff) {'dropoff'}: _dropoffField(focus),
      });

  /// Searches with the entered fields. [focus] holds the focus nodes of the
  /// form that asked, so a refused field takes focus there.
  ///
  /// A search started from the "Free cancellation only" chip passes the
  /// chip's previous value as [revertTo] and keeps the listed cars, the
  /// filters and focus while it runs (PM decision 30a). The chip goes back
  /// to [revertTo] when the entered fields are refused (no search is sent) or
  /// that search fails; the previous cars then stay listed with the failure
  /// under the filter row (decision 46), and Retry unless the server refused
  /// the request (decision 30b/c). On iOS, VoiceOver is told "Updating
  /// results" when a filter re-search starts, then its new count or its
  /// failure, from [announceFrom] (the results page).
  ///
  /// A brand-new search from the form that fails still clears the results
  /// (decision 30, last clause): the list no longer matches the form.
  ///
  /// Returns whether a new search (not a filter re-search) answered with
  /// cars, so the form can show them.
  Future<bool> search({
    Map<String, FocusNode> focus = const {},
    bool? revertTo,
    BuildContext? announceFrom,
  }) async {
    if (searching || retry.waiting) return false;
    if (!errors.validate(_fields(focus))) {
      message = null;
      messageOffline = false;
      messageRetryable = false;
      refusal = null;
      filterFailure = null;
      if (revertTo != null) freeOnly = revertTo;
      _changed();
      return false;
    }
    final isRefining = revertTo != null && offers != null;
    final request = this.request;
    final generation = ++_generation;
    searching = true;
    refining = isRefining;
    loadingMore = false;
    message = null;
    messageOffline = false;
    messageRetryable = false;
    refusal = null;
    filterFailure = null;
    sent = request;
    _changed();
    if (isRefining && announceFrom != null) {
      announceFilterState(
        announceFrom,
        () =>
            refining && generation == _generation ? updatingResultsLabel : null,
      );
    }
    var answered = false;
    try {
      final page = await repository.search(request);
      if (!_disposed && generation == _generation) {
        // The held search ran again and answered: an ended wait's room goes
        // (PM decision 134 (1)).
        retry.release();
        offers = page.items;
        nextCursor = page.nextCursor;
        searched = request;
        filters = filters.copyWith(freeCancellation: request.refundable);
        answered = !isRefining;
        _changed();
        if (isRefining && announceFrom != null && announceFrom.mounted) {
          announceFilterState(
            announceFrom,
            () => searching || generation != _generation ? null : countShown,
          );
        }
      }
    } on Object catch (problem) {
      if (!_disposed && generation == _generation) {
        retry.holdFor(problem);
        if (isRefining) {
          final failure = (
            message: errorMessage(problem),
            retry: refusesFilterSearch(problem) ? null : request.refundable,
            offline: _offline(problem),
          );
          // The list still shows what the server kept for the previous
          // value, so the chip says that value again. Show more keeps
          // paging the listed search.
          freeOnly = revertTo;
          filterFailure = failure;
          _changed();
          if (announceFrom != null && announceFrom.mounted) {
            announceFilterState(
              announceFrom,
              () => identical(filterFailure, failure)
                  ? filterFailureAnnouncement(failure.message, retry)
                  : null,
            );
          }
        } else {
          final mapped = errors.showServer(
            problem,
            _serverInputs(_inFront(focus)),
          );
          message = mapped ? null : errorMessage(problem);
          refusal = mapped && problem is TravelFailure ? problem.message : null;
          messageOffline = message != null && _offline(problem);
          messageRetryable = message != null && !refusesFilterSearch(problem);
          offers = null;
          nextCursor = null;
          _changed();
        }
      }
    } finally {
      if (!_disposed && generation == _generation) {
        searching = false;
        refining = false;
        _changed();
      }
    }
    return answered;
  }

  /// Turns "Free cancellation only" on or off and searches again, so the
  /// server applies its refundable=true filter (free tier only) to the
  /// listed cars.
  ///
  /// The chip stays enabled while that search runs (PM decision 25, as for
  /// hotels and flights): a disabled chip gives up focus. A toggle meanwhile,
  /// or while a Retry-After wait runs, is ignored, so only one search runs
  /// and the chip keeps its state. A page of "Show more cars" still loading
  /// is dropped: it belongs to the previous search.
  void toggleFreeOnly(bool value, {BuildContext? announceFrom}) {
    if (searching || retry.waiting) return;
    final previous = freeOnly;
    freeOnly = value;
    _changed();
    if (offers != null) search(revertTo: previous, announceFrom: announceFrom);
  }

  static bool _offline(Object problem) =>
      problem is TravelFailure && problem.code == 'offline';

  /// [focus] without the nodes of a page another route now covers (the
  /// Explore ticket under the results it opened at once, PM decision 121):
  /// a refusal that arrives then rings its field there without pulling
  /// focus off the page in front.
  static Map<String, FocusNode> _inFront(Map<String, FocusNode> focus) => {
    for (final MapEntry(:key, :value) in focus.entries)
      if (value.context case final context?
          when context.mounted && (ModalRoute.isCurrentOf(context) ?? true))
        key: value,
  };

  /// Fills the ticket with a search the traveler ran before (a recent
  /// search, PM decision 125): the pick-up counter, a one-way drop-off at
  /// another counter, both dates and both times. A kept search without
  /// times (an older entry) gets the ticket's own [defaultTime] at both
  /// ends. A drop-off that is not a one-way counter for the pick-up (another
  /// country, or the pick-up itself) is a same-location return. Nothing is
  /// searched until the traveler asks.
  void restore({
    required String pickup,
    required DateTime pickupDate,
    String? dropoff,
    DateTime? dropoffDate,
    String? pickupTime,
    String? dropoffTime,
  }) {
    this.pickup = counter(pickup);
    final oneWay = dropoff == null
        ? null
        : oneWayCounters
              .where((counter) => counter.code == dropoff)
              .firstOrNull;
    differentDropoff = oneWay != null;
    this.dropoff = oneWay ?? this.pickup;
    this.pickupDate = calendarDay(pickupDate);
    if (dropoffDate != null) {
      this.dropoffDate = calendarDay(dropoffDate);
    } else if (this.dropoffDate.isBefore(this.pickupDate)) {
      this.dropoffDate = addDays(this.pickupDate, 1);
    }
    this.pickupTime = pickupTime ?? defaultTime;
    this.dropoffTime = dropoffTime ?? defaultTime;
    _changed();
    _recheckAll();
  }

  /// Appends the next page of the last search.
  Future<void> loadMore() async {
    final request = searched;
    final cursor = nextCursor;
    if (searching || loadingMore || retry.waiting) return;
    if (request == null || cursor == null) return;
    final generation = _generation;
    loadingMore = true;
    message = null;
    messageOffline = false;
    filterFailure = null;
    _changed();
    try {
      final page = await repository.search(request, cursor: cursor);
      if (!_disposed && generation == _generation) {
        // Show more ran again and answered: an ended wait's room under it
        // goes (PM decision 134 (1)).
        retry.release();
        final known = {for (final offer in offers ?? const <Offer>[]) offer.id};
        offers = [
          ...?offers,
          for (final offer in page.items)
            if (!known.contains(offer.id)) offer,
        ];
        nextCursor = page.nextCursor;
        _changed();
      }
    } on Object catch (problem) {
      if (!_disposed && generation == _generation) {
        retry.holdFor(problem);
        message = errorMessage(problem);
        messageOffline = _offline(problem);
        _changed();
      }
    } finally {
      if (!_disposed && generation == _generation) {
        loadingMore = false;
        _changed();
      }
    }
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

/// The dates and times sheet's draft (PM decisions 129 (1) and 132 (4)):
/// the two dates and two times it shows and checks while it is open, apart
/// from [search], so nothing reaches the ticket until Done keeps it
/// ([CarSearchController.commitWhen]). Close, swipe-down, the scrim and
/// Back leave it behind. The counters, the driver age and "Free
/// cancellation only" are [search]'s.
class RentalWhenDraft extends ChangeNotifier {
  RentalWhenDraft(this.search)
    : pickupDate = search.pickupDate,
      pickupTime = search.pickupTime,
      dropoffDate = search.dropoffDate,
      dropoffTime = search.dropoffTime;

  final CarSearchController search;

  DateTime pickupDate;
  String pickupTime;
  DateTime dropoffDate;
  String dropoffTime;

  RentalWhen get when => (
    pickupDate: pickupDate,
    pickupTime: pickupTime,
    dropoffDate: dropoffDate,
    dropoffTime: dropoffTime,
  );

  /// The rental the draft describes, checked as the ticket would be.
  RentalRequest get request => RentalRequest(
    pickup: search.pickup,
    dropoff: search.differentDropoff ? search.dropoff : search.pickup,
    pickupDate: pickupDate,
    pickupTime: pickupTime,
    dropoffDate: dropoffDate,
    dropoffTime: dropoffTime,
    driverAge: search.driverAge,
    refundable: search.freeOnly,
  );

  /// As [CarSearchController] chose dates: a pick-up after the drop-off
  /// moves the drop-off to the next day.
  void chooseDate({required bool pickup, required DateTime selection}) {
    if (pickup) {
      pickupDate = selection;
      if (dropoffDate.isBefore(selection)) {
        dropoffDate = addDays(selection, 1);
      }
    } else {
      dropoffDate = selection;
    }
    notifyListeners();
  }

  void setTime({required bool pickup, required String? value}) {
    if (value == null) return;
    if (pickup) {
      pickupTime = value;
    } else {
      dropoffTime = value;
    }
    notifyListeners();
  }
}

/// The instant a result card's cancellation line changes on its own: the
/// deadline of the server tier, or, without a tier, the older
/// cancellationDeadlineAt (PM decision 19).
String? cardDeadline(Offer offer) {
  final status = cancellationStatusOf(offer.details);
  if (status != null) return status.deadlineAt;
  if (offer.details['cancellation'] != null) return null;
  final legacy = offer.details['cancellationDeadlineAt'];
  return legacy is String ? legacy : null;
}
