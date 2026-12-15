// P1's own test support for Explore's boards (fakes.dart is frozen after
// F2): a HomeBrowse that answers from a handler, and synthetic stays shaped
// like the API's photographed catalog. No real places' data beyond the
// synthetic catalog's own names.
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/core/app_services.dart';

import '../../support/fixtures.dart';

/// Records calls and answers from handlers, so a test can return stays or
/// fares, throw, or hold a Completer.
class FakeHomeBrowse implements HomeBrowse {
  FakeHomeBrowse({this.stays, this.fares});

  Future<List<Offer>> Function()? stays;
  Future<List<Offer>> Function()? fares;
  int stayCalls = 0;
  int fareCalls = 0;

  @override
  Future<List<Offer>> sampleStays() {
    stayCalls++;
    return stays?.call() ?? Future.value(sampleCatalog());
  }

  @override
  Future<List<Offer>> sampleFares() {
    fareCalls++;
    return fares?.call() ?? Future.value(const [flightOffer]);
  }
}

/// A photographed stay of the sample search (Feb 6 to Feb 8, 2027, two
/// guests), with [totalMinor] for the two nights.
Offer sampleStay({
  required String id,
  required String title,
  required String subtitle,
  required String photo,
  required int totalMinor,
  int propertyFeeMinor = 0,
  String? category,
}) => Offer.fromJson({
  ...hotelOffer.toJson(),
  'id': id,
  'title': title,
  'subtitle': subtitle,
  'totalMinor': totalMinor - propertyFeeMinor,
  'propertyFeeMinor': propertyFeeMinor,
  'unitMinor': totalMinor ~/ 2,
  'details': {
    ...hotelOffer.details,
    'photoPath': '/images/stays/$photo.webp',
    'stayTotalMinor': totalMinor,
    'room': 'Synthetic room',
    'category': ?category,
  },
});

/// A small sample catalog: two Toronto stays, one in Banff (with a fee at
/// the property), one in London, and one unphotographed Belize stay that
/// the boards leave out.
List<Offer> sampleCatalog() => [
  sampleStay(
    id: 'stay-harbourfront',
    title: 'The Harbourfront',
    subtitle: 'Toronto, Ontario, Canada',
    photo: 'harbourfront',
    totalMinor: 48600,
    category: 'waterfront',
  ),
  sampleStay(
    id: 'stay-yorkville',
    title: 'Yorkville Court',
    subtitle: 'Toronto, Ontario, Canada',
    photo: 'yorkville-court',
    totalMinor: 42700,
  ),
  sampleStay(
    id: 'stay-banff',
    title: 'Banff Pines Lodge',
    subtitle: 'Banff, Alberta, Canada',
    photo: 'banff-pines',
    totalMinor: 62800,
    propertyFeeMinor: 3000,
  ),
  sampleStay(
    id: 'stay-london',
    title: 'Southbank House',
    subtitle: 'London, United Kingdom',
    photo: 'southbank-house',
    totalMinor: 69120,
  ),
  hotelOffer,
];

/// A future that never completes (the boards stay loading).
Future<T> never<T>() => Completer<T>().future;
