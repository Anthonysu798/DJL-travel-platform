import 'guide_fixture.dart';
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/travel_theme.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/account/data/account_repository.dart';
import 'package:djl_travel/features/cars/data/cars_repository.dart';
import 'package:djl_travel/features/cars/domain/rental_counters.dart';
import 'package:djl_travel/features/cars/domain/rental_rules.dart';
import 'package:djl_travel/features/checkout/data/checkout_repository.dart';
import 'package:djl_travel/features/flights/data/flights_repository.dart';
import 'package:djl_travel/features/hotels/data/hotels_repository.dart';
import 'package:djl_travel/features/trips/data/trips_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'fake_transport.dart';
import 'fixtures.dart';

/// Records calls and answers from a handler, so a test can return data, throw
/// a TravelFailure or hold a Completer.
class FakeHotelsRepository implements HotelsRepository {
  FakeHotelsRepository([this.handler]);
  Future<List<Offer>> Function(HotelSearch search)? handler;
  final searches = <HotelSearch>[];

  @override
  Future<List<Offer>> search(HotelSearch search) {
    searches.add(search);
    return handler?.call(search) ?? Future.value(const [hotelOffer]);
  }
}

class FakeFlightsRepository implements FlightsRepository {
  FakeFlightsRepository([this.handler]);
  Future<List<Offer>> Function(FlightSearch search)? handler;
  final searches = <FlightSearch>[];

  @override
  List<Airport> get airports => syntheticAirports;

  @override
  Future<List<Offer>> search(FlightSearch search) {
    searches.add(search);
    return handler?.call(search) ?? Future.value(const [flightOffer]);
  }
}

class FakeCarsRepository implements CarsRepository {
  /// [handler] answers a whole search as one page; [pages] answers each page
  /// by cursor (null for the first page) and wins when both are set.
  FakeCarsRepository([this.handler, this.pages]);
  Future<List<Offer>> Function(RentalRequest request)? handler;
  Future<OfferPage> Function(RentalRequest request, String? cursor)? pages;
  final searches = <RentalRequest>[];
  final cursors = <String?>[];

  @override
  List<RentalLocation> get counters => rentalLocations;

  @override
  Future<OfferPage> search(RentalRequest request, {String? cursor}) async {
    searches.add(request);
    cursors.add(cursor);
    if (pages case final pages?) return pages(request, cursor);
    final items = await (handler?.call(request) ?? Future.value([carOffer]));
    return OfferPage(items: items, nextCursor: null);
  }
}

class FakeCheckoutRepository implements CheckoutRepository {
  FakeCheckoutRepository({this.onQuote, this.onSaved, this.cancellation});
  Future<Quote> Function(Offer offer)? onQuote;
  Future<Account> Function()? onSaved;

  /// The quote's details.cancellation (contract 1.2.2); null sends none.
  CancellationStatus? cancellation;
  final quoted = <Offer>[];

  @override
  Future<PricedQuote> quote(Offer offer) async {
    quoted.add(offer);
    final quote = await (onQuote?.call(offer) ?? Future.value(hotelQuote));
    return PricedQuote(quote, cancellation: cancellation);
  }

  @override
  Future<Account> savedDetails() =>
      onSaved?.call() ?? Future.value(const Account(saved: false));
}

class FakeTripsRepository implements TripsRepository {
  FakeTripsRepository({
    this.onList,
    this.onGet,
    this.onCancellationQuote,
    this.onCancel,
  });
  Future<TripPage> Function(String? cursor)? onList;
  Future<Trip> Function(String id)? onGet;
  Future<CancellationQuote> Function(String id)? onCancellationQuote;
  Future<Trip> Function(String id, String quoteId)? onCancel;
  final cursors = <String?>[];
  final gets = <String>[];
  final cancels = <(String, String)>[];

  @override
  Future<TripPage> list({String? cursor}) {
    cursors.add(cursor);
    return onList?.call(cursor) ??
        Future.value(const TripPage(items: [], nextCursor: null));
  }

  @override
  Future<Trip> get(String id) {
    gets.add(id);
    return onGet?.call(id) ?? Future.value(trip(id: id));
  }

  @override
  Future<CancellationQuote> cancellationQuote(String tripId) =>
      onCancellationQuote?.call(tripId) ??
      Future.value(
        CancellationQuote(
          id: 'synthetic-cancel-quote',
          tripId: tripId,
          // The synthetic hotel's fixed fee tier: check-in 2027-02-06 in
          // America/Belize (UTC-6), so the deadline is 15:00 local the day
          // before, after the quote expires.
          feeMinor: 2500,
          refundMinor: 29100,
          currency: 'USD',
          // Five minutes after testServices' Jan 7, 09:00 local clock.
          expiresAt: DateTime(2027, 1, 7, 9, 5).toUtc().toIso8601String(),
          tier: 'fee',
          deadlineAt: '2027-02-05T21:00:00.000Z',
        ),
      );

  @override
  Future<Trip> cancel(String tripId, String quoteId) {
    cancels.add((tripId, quoteId));
    return onCancel?.call(tripId, quoteId) ??
        Future.value(trip(id: tripId, status: 'cancelled', version: 2));
  }
}

class FakeAccountRepository implements AccountRepository {
  FakeAccountRepository({this.onLoad, this.onSave, this.onRemove});
  Future<Account> Function()? onLoad;
  Future<Account> Function(String name, String email)? onSave;
  Future<Account> Function()? onRemove;
  final saves = <(String, String)>[];
  int removes = 0;

  @override
  Future<Account> load() =>
      onLoad?.call() ?? Future.value(const Account(saved: false));

  @override
  Future<Account> save({required String name, required String email}) {
    saves.add((name, email));
    return onSave?.call(name, email) ??
        Future.value(Account(saved: true, name: name, email: email));
  }

  @override
  Future<Account> remove() {
    removes++;
    return onRemove?.call() ?? Future.value(const Account(saved: false));
  }
}

/// A session backed by [transport] and empty mock secure storage.
Future<TravelerSession> testSession({
  FakeTransport? transport,
  TravelProfile? requiredProfile,
  String? signedInAs,
}) async {
  FlutterSecureStorage.setMockInitialValues({});
  final fake = transport ?? FakeTransport();
  if (requiredProfile == TravelProfile.mock) {
    fake.on(
      'GET',
      '/v1/capabilities',
      (_) => {
        'profile': 'mock',
        'flights': true,
        'stays': true,
        'cars': true,
        'counterRentals': false,
      },
    );
  }
  fake.on('GET', '/v1/discovery/guide', (_) => guideFixture);
  final session = TravelerSession(
    TravelApi(
      origin: Uri.parse('http://127.0.0.1:4300'),
      transport: fake.call,
      requiredProfile: requiredProfile,
    ),
  );
  await session.restore();
  if (signedInAs != null) {
    fake.on('POST', '/v1/session', (_) => sessionJson(signedInAs));
    final opened = await session.signIn(signedInAs);
    if (!opened) throw StateError('test sign-in failed');
  }
  return session;
}

AppServices testServices(
  TravelerSession session, {
  HotelsRepository? hotels,
  FlightsRepository? flights,
  CarsRepository? cars,
  CheckoutRepository? checkout,
  TripsRepository? trips,
  AccountRepository? account,
  DateTime? today,
  bool showDemoProfiles = true,
}) => AppServices(
  session: session,
  hotels: hotels ?? FakeHotelsRepository(),
  flights: flights ?? FakeFlightsRepository(),
  cars: cars ?? FakeCarsRepository(),
  checkout: checkout ?? FakeCheckoutRepository(),
  trips: trips ?? FakeTripsRepository(),
  account: account ?? FakeAccountRepository(),
  clock: () => today ?? DateTime(2027, 1, 7, 9),
  showDemoProfiles: showDemoProfiles,
);

/// A MaterialApp with the production router and [services] in scope.
class TestApp extends StatelessWidget {
  const TestApp({
    required this.services,
    required this.home,
    this.platform,
    this.disableAnimations = false,
    super.key,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform? platform;
  final bool disableAnimations;

  @override
  Widget build(BuildContext context) {
    final theme = TravelTheme.light();
    return AppScope(
      services: services,
      child: MaterialApp(
        theme: platform == null ? theme : theme.copyWith(platform: platform),
        onGenerateRoute: AppRouter.onGenerateRoute,
        onUnknownRoute: AppRouter.onUnknownRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: disableAnimations,
            supportsAnnounce: true,
          ),
          child: child!,
        ),
        home: home,
      ),
    );
  }
}

/// A future that never completes, for asserting in-flight states.
Future<T> pending<T>() => Completer<T>().future;
