// Generated from openapi.json by generate.py. Do not edit.

const contractVersion = '1.5.0';

/// Product kind. Clients must tolerate kinds added in later minor versions and show a generic row for them.
enum ProductKind {
  hotel('hotel'),
  flight('flight'),
  car('car');

  const ProductKind(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static ProductKind? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum TripStatus {
  pending('pending'),
  held('held'),
  declined('declined'),
  confirmed('confirmed'),
  ticketed('ticketed'),
  recoveryRequired('recovery_required'),
  cancellationPending('cancellation_pending'),
  cancelled('cancelled');

  const TripStatus(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static TripStatus? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum SupplierStatus {
  notStarted('not_started'),
  unknown('unknown'),
  accepted('accepted'),
  unavailable('unavailable'),
  cancelled('cancelled');

  const SupplierStatus(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static SupplierStatus? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum PaymentStatus {
  notStarted('not_started'),
  authorized('authorized'),
  captured('captured'),
  voided('voided'),
  refunded('refunded'),
  declined('declined');

  const PaymentStatus(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static PaymentStatus? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum RiskStatus {
  allow('allow'),
  hold('hold'),
  decline('decline');

  const RiskStatus(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static RiskStatus? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum Audience {
  traveler('traveler'),
  staff('staff');

  const Audience(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static Audience? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum PasskeyPurpose {
  signIn('sign_in'),
  stepUp('step_up'),
  enroll('enroll');

  const PasskeyPurpose(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static PasskeyPurpose? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum VehicleClass {
  economy('economy'),
  compact('compact'),
  midsize('midsize'),
  fullsize('fullsize'),
  suv('suv'),
  premium('premium'),
  minivan('minivan');

  const VehicleClass(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static VehicleClass? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum Transmission {
  automatic('automatic'),
  manual('manual');

  const Transmission(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static Transmission? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Driver age band. The default is 25_69. Under 21 is not offered and no date of birth is collected.
enum DriverAgeBand {
  age21To24('21_24'),
  age25To69('25_69'),
  age70Plus('70_plus');

  const DriverAgeBand(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static DriverAgeBand? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum MileagePolicy {
  unlimited('unlimited'),
  limited('limited');

  const MileagePolicy(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static MileagePolicy? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum FuelPolicy {
  fullToFull('full_to_full');

  const FuelPolicy(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static FuelPolicy? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum RentalCounter {
  inTerminal('in_terminal'),
  shuttle('shuttle');

  const RentalCounter(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static RentalCounter? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Synthetic rental company code.
enum RentalSupplier {
  mapleDrive('maple_drive'),
  northbound('northbound'),
  harbour('harbour');

  const RentalSupplier(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static RentalSupplier? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Cancellation tier in force at an instant. free: cancelling costs nothing until deadlineAt. fee: the fixed hotel or flight cancellation fee applies until deadlineAt. late: the free window has ended and lateFeeMinor applies until deadlineAt (a car's pick-up). none: the trip cannot be cancelled now (nonrefundable, past the last deadline, or not in a serviceable state).
enum CancellationTier {
  free('free'),
  fee('fee'),
  late('late'),
  none('none');

  const CancellationTier(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static CancellationTier? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Passenger title as the airline requires it (v1.2.6). Duffel documents these five values.
enum TravelerTitle {
  mr('mr'),
  ms('ms'),
  mrs('mrs'),
  miss('miss'),
  dr('dr');

  const TravelerTitle(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static TravelerTitle? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Passenger gender as the airline requires it (v1.2.6): m or f, the only values Duffel's order API documents. Label them for the traveler; never send another value.
enum TravelerGender {
  male('m'),
  female('f');

  const TravelerGender(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static TravelerGender? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// A field TravelerRequirements.fields asks for on every Purchase.travelers entry (v1.2.6). Clients must tolerate a value they do not know: send the purchase without it and let the server name the field.
enum TravelerDetailField {
  title('title'),
  givenName('givenName'),
  familyName('familyName'),
  gender('gender'),
  bornOn('bornOn');

  const TravelerDetailField(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static TravelerDetailField? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// A Purchase contact field the supplier requires (v1.2.6).
enum ContactDetailField {
  contactEmail('contactEmail'),
  contactPhone('contactPhone');

  const ContactDetailField(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static ContactDetailField? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// Kind of supplier document (v1.2.6). e_ticket: an airline electronic ticket number. voucher: a hotel or rental voucher reference. Show an unknown type with a generic label.
enum SupplierDocumentType {
  eTicket('e_ticket'),
  voucher('voucher');

  const SupplierDocumentType(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static SupplierDocumentType? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

/// How checkout takes a payment in this deployment (GET /v1/payment-config, v1.2.5). mock: the synthetic tok_mock_ choices. stripe: Stripe card entry with publishableKey; the web sends a ConfirmationToken id (ctoken_), the mobile app a PaymentMethod id (pm_). unavailable: no payment can be taken by this client now. Treat a value this client does not know as unavailable.
enum CheckoutPaymentProvider {
  mock('mock'),
  stripe('stripe'),
  unavailable('unavailable');

  const CheckoutPaymentProvider(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static CheckoutPaymentProvider? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum TravelProfile {
  mock('mock'),
  sandbox('sandbox'),
  unavailable('unavailable');

  const TravelProfile(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static TravelProfile? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

enum SupportTopic {
  receipt('receipt'),
  cancellation('cancellation'),
  pending('pending'),
  refund('refund'),
  checkIn('checkIn'),
  carReturn('carReturn'),
  other('other');

  const SupportTopic(this.value);

  /// The wire value.
  final String value;

  /// The member for [value], or null for a value this client does not know.
  static SupportTopic? tryParse(Object? value) {
    for (final member in values) {
      if (member.value == value) return member;
    }
    return null;
  }
}

class Offer {
  final String id;
  final String kind;
  final String title;
  final String subtitle;
  final String currency;
  /// Amount due online in minor units. Separate property fees and car counter deposits are excluded from online authorization and capture.
  final int totalMinor;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int baseMinor;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int taxMinor;
  /// Additional amount due at the property in minor units.
  final int propertyFeeMinor;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int unitMinor;
  final String terms;
  final List<String> capabilities;
  /// For hotels stayTotalMinor includes the online amount and separate property fee. Hotel fields include local checkIn/checkOut dates, nights, room and IANA timeZone. Flight segments pair departureLocal and arrivalLocal wall times with departureTimeZone and arrivalTimeZone, dayOffset, stops and elapsed durationMinutes. Present each airport in its own zone. Car details follow CarDetails: each counter in its own zone, the deposit held at the counter and never charged online. v1.2.2: every kind's offer responses carry cancellation (CancellationStatus), the tier in force at the request instant; a cancellation deadline that has passed is omitted.
  final Map<String, dynamic> details;
  final String? scenario;
  /// Sent on car offers: true when the rate has free cancellation. Every kind also signals this with the cancel capability.
  final bool? refundable;
  const Offer({required this.id, required this.kind, required this.title, required this.subtitle, required this.currency, required this.totalMinor, required this.baseMinor, required this.taxMinor, required this.propertyFeeMinor, required this.unitMinor, required this.terms, required this.capabilities, required this.details, this.scenario, this.refundable});
  factory Offer.fromJson(Map<String, dynamic> json) => Offer(
    id: json['id'] as String,
    kind: json['kind'] as String,
    title: json['title'] as String,
    subtitle: json['subtitle'] as String,
    currency: json['currency'] as String,
    totalMinor: json['totalMinor'] as int,
    baseMinor: json['baseMinor'] as int,
    taxMinor: json['taxMinor'] as int,
    propertyFeeMinor: json['propertyFeeMinor'] as int,
    unitMinor: json['unitMinor'] as int,
    terms: json['terms'] as String,
    capabilities: (json['capabilities'] as List).map((entry) => entry as String).toList(),
    details: json['details'] as Map<String, dynamic>,
    scenario: json['scenario'] == null ? null : json['scenario'] as String,
    refundable: json['refundable'] == null ? null : json['refundable'] as bool,
  );
  /// [kind] as a [ProductKind], or null when this client does not know the value.
  ProductKind? get kindValue => ProductKind.tryParse(kind);
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'subtitle': subtitle,
    'currency': currency,
    'totalMinor': totalMinor,
    'baseMinor': baseMinor,
    'taxMinor': taxMinor,
    'propertyFeeMinor': propertyFeeMinor,
    'unitMinor': unitMinor,
    'terms': terms,
    'capabilities': capabilities,
    'details': details,
    if (scenario != null) 'scenario': scenario,
    if (refundable != null) 'refundable': refundable,
  };
}

class Quote {
  final String id;
  final String offerId;
  final String currency;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int totalMinor;
  /// Absolute UTC expiry. A purchase at or beyond the deadline requires a fresh quote. v1.2.2: never later than details.cancellation.deadlineAt (or the offer's cancellationDeadlineAt), so a quote cannot be bought after the cancellation tier it shows has ended; a fresh quote then shows the tier in force.
  final String expiresAt;
  final String terms;
  /// v1.2.2: details.cancellation (CancellationStatus) is the cancellation tier in force when the quote was issued. Omitted when the supplier's terms cannot be read in time; then show the generic terms text, never a deadline of your own.
  final QuoteDetails? details;
  /// v1.2.6: the traveler details this quote's supplier needs to book. Omitted when the supplier needs nothing beyond the optional passengerName and contactEmail; then show the usual checkout fields only.
  final TravelerRequirements? travelerRequirements;
  const Quote({required this.id, required this.offerId, required this.currency, required this.totalMinor, required this.expiresAt, required this.terms, this.details, this.travelerRequirements});
  factory Quote.fromJson(Map<String, dynamic> json) => Quote(
    id: json['id'] as String,
    offerId: json['offerId'] as String,
    currency: json['currency'] as String,
    totalMinor: json['totalMinor'] as int,
    expiresAt: json['expiresAt'] as String,
    terms: json['terms'] as String,
    details: json['details'] == null ? null : QuoteDetails.fromJson(json['details'] as Map<String, dynamic>),
    travelerRequirements: json['travelerRequirements'] == null ? null : TravelerRequirements.fromJson(json['travelerRequirements'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'offerId': offerId,
    'currency': currency,
    'totalMinor': totalMinor,
    'expiresAt': expiresAt,
    'terms': terms,
    if (details != null) 'details': details?.toJson(),
    if (travelerRequirements != null) 'travelerRequirements': travelerRequirements?.toJson(),
  };
}

/// Server-computed facts about the quoted offer. Clients render them and compute no cancellation rules.
class QuoteDetails {
  final CancellationStatus? cancellation;
  const QuoteDetails({this.cancellation});
  factory QuoteDetails.fromJson(Map<String, dynamic> json) => QuoteDetails(
    cancellation: json['cancellation'] == null ? null : CancellationStatus.fromJson(json['cancellation'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    if (cancellation != null) 'cancellation': cancellation?.toJson(),
  };
}

class Trip {
  final String id;
  final String kind;
  final String title;
  final String status;
  /// SupplierStatus value. not_started until the order worker fulfils a pending trip (a few seconds after purchase); accepted whenever status is confirmed or ticketed.
  final String supplierStatus;
  /// PaymentStatus value. authorized from the purchase response on when checkout authorized the exact total; not_started while an unknown authorization outcome awaits reconciliation and for held or declined purchases; captured once the trip is confirmed or ticketed.
  final String paymentStatus;
  final String riskStatus;
  final String currency;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int totalMinor;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int refundedMinor;
  final int version;
  final String terms;
  /// The booked offer's details plus capabilities, passengerName (owner only), refundStatus and cancellation (CancellationStatus, the tier in force now; omitted when supplier terms are unavailable). Car trips follow CarDetails with those additions.
  final Map<String, dynamic> details;
  /// v1.2.6, owner only (GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and the purchase and cancel responses; never on GET /v1/trips list rows): the supplier's own references, saved when the supplier confirmed the booking. Omitted until then and when the supplier sent none. Show them on the receipt with a copy action; never put them in a URL, a log or analytics.
  final SupplierReferences? supplierReferences;
  const Trip({required this.id, required this.kind, required this.title, required this.status, required this.supplierStatus, required this.paymentStatus, required this.riskStatus, required this.currency, required this.totalMinor, required this.refundedMinor, required this.version, required this.terms, required this.details, this.supplierReferences});
  factory Trip.fromJson(Map<String, dynamic> json) => Trip(
    id: json['id'] as String,
    kind: json['kind'] as String,
    title: json['title'] as String,
    status: json['status'] as String,
    supplierStatus: json['supplierStatus'] as String,
    paymentStatus: json['paymentStatus'] as String,
    riskStatus: json['riskStatus'] as String,
    currency: json['currency'] as String,
    totalMinor: json['totalMinor'] as int,
    refundedMinor: json['refundedMinor'] as int,
    version: json['version'] as int,
    terms: json['terms'] as String,
    details: json['details'] as Map<String, dynamic>,
    supplierReferences: json['supplierReferences'] == null ? null : SupplierReferences.fromJson(json['supplierReferences'] as Map<String, dynamic>),
  );
  /// [kind] as a [ProductKind], or null when this client does not know the value.
  ProductKind? get kindValue => ProductKind.tryParse(kind);
  /// [status] as a [TripStatus], or null when this client does not know the value.
  TripStatus? get statusValue => TripStatus.tryParse(status);
  /// [riskStatus] as a [RiskStatus], or null when this client does not know the value.
  RiskStatus? get riskStatusValue => RiskStatus.tryParse(riskStatus);
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'status': status,
    'supplierStatus': supplierStatus,
    'paymentStatus': paymentStatus,
    'riskStatus': riskStatus,
    'currency': currency,
    'totalMinor': totalMinor,
    'refundedMinor': refundedMinor,
    'version': version,
    'terms': terms,
    'details': details,
    if (supplierReferences != null) 'supplierReferences': supplierReferences?.toJson(),
  };
}

/// Supplier references for a booked trip (v1.2.6). Synthetic in mock mode.
class SupplierReferences {
  /// The supplier's booking reference the traveler quotes to the supplier: the airline booking reference (record locator) for a flight, the property's confirmation code for a hotel, the rental company's confirmation for a car. Omitted when the supplier has not sent one.
  final String? confirmationCode;
  /// Issued documents in the supplier's order: one e_ticket per ticketed passenger for a flight, a voucher for a stay or rental when the supplier issues one. Empty when none were issued.
  final List<SupplierDocument> documents;
  const SupplierReferences({this.confirmationCode, required this.documents});
  factory SupplierReferences.fromJson(Map<String, dynamic> json) => SupplierReferences(
    confirmationCode: json['confirmationCode'] == null ? null : json['confirmationCode'] as String,
    documents: (json['documents'] as List).map((entry) => SupplierDocument.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    if (confirmationCode != null) 'confirmationCode': confirmationCode,
    'documents': documents.map((e) => e.toJson()).toList(),
  };
}

class SupplierDocument {
  final String type;
  /// The document number: an airline ticket number (13 digits) or a voucher reference.
  final String reference;
  const SupplierDocument({required this.type, required this.reference});
  factory SupplierDocument.fromJson(Map<String, dynamic> json) => SupplierDocument(
    type: json['type'] as String,
    reference: json['reference'] as String,
  );
  /// [type] as a [SupplierDocumentType], or null when this client does not know the value.
  SupplierDocumentType? get typeValue => SupplierDocumentType.tryParse(type);
  Map<String, dynamic> toJson() => {
    'type': type,
    'reference': reference,
  };
}

/// What the quote's supplier needs to book (v1.2.6), computed by the server from the supplier's documented order rules. Hotels never ask for a date of birth. Ask only for what is listed; the server refuses a purchase without it (INVALID_TRAVELER with error.field).
class TravelerRequirements {
  /// How many Purchase.travelers entries the purchase must send, in the quote's passenger order.
  final int travelers;
  /// Fields every Purchase.travelers entry must carry. givenName and familyName are always listed.
  final List<String> fields;
  /// Purchase contact fields that become required (contactEmail, contactPhone).
  final List<String> contact;
  /// Sent when fields lists bornOn: the earliest date of birth accepted.
  final String? bornOnEarliest;
  /// Sent when fields lists bornOn: the latest date of birth accepted (every passenger is an adult, 18 or older on the first travel date).
  final String? bornOnLatest;
  const TravelerRequirements({required this.travelers, required this.fields, required this.contact, this.bornOnEarliest, this.bornOnLatest});
  factory TravelerRequirements.fromJson(Map<String, dynamic> json) => TravelerRequirements(
    travelers: json['travelers'] as int,
    fields: (json['fields'] as List).map((entry) => entry as String).toList(),
    contact: (json['contact'] as List).map((entry) => entry as String).toList(),
    bornOnEarliest: json['bornOnEarliest'] == null ? null : json['bornOnEarliest'] as String,
    bornOnLatest: json['bornOnLatest'] == null ? null : json['bornOnLatest'] as String,
  );
  Map<String, dynamic> toJson() => {
    'travelers': travelers,
    'fields': fields,
    'contact': contact,
    if (bornOnEarliest != null) 'bornOnEarliest': bornOnEarliest,
    if (bornOnLatest != null) 'bornOnLatest': bornOnLatest,
  };
}

class CancellationQuote {
  final String id;
  final String tripId;
  final String currency;
  /// Fee withheld if this quote is accepted, in minor units: the tier's fee capped at the trip's remaining refundable balance (refunds already issued or pending are deducted first).
  final int feeMinor;
  /// Refund to the original tender: the remaining refundable balance minus feeMinor.
  final int refundMinor;
  /// Absolute UTC instant after which this quote can no longer be accepted (at most five minutes after it was issued, and never after deadlineAt). Cancelling at or after it returns QUOTE_EXPIRED.
  final String expiresAt;
  /// Tier the fee comes from. The server sends only free, fee or late: past the last deadline the request is refused with CANCELLATION_DEADLINE.
  final String tier;
  /// End of the quoted tier (free deadline, car pickup, or hotel/flight deadline) as an absolute UTC instant.
  final String deadlineAt;
  /// Refundable car rates only: the fee once the free window ends.
  final int? lateFeeMinor;
  const CancellationQuote({required this.id, required this.tripId, required this.currency, required this.feeMinor, required this.refundMinor, required this.expiresAt, required this.tier, required this.deadlineAt, this.lateFeeMinor});
  factory CancellationQuote.fromJson(Map<String, dynamic> json) => CancellationQuote(
    id: json['id'] as String,
    tripId: json['tripId'] as String,
    currency: json['currency'] as String,
    feeMinor: json['feeMinor'] as int,
    refundMinor: json['refundMinor'] as int,
    expiresAt: json['expiresAt'] as String,
    tier: json['tier'] as String,
    deadlineAt: json['deadlineAt'] as String,
    lateFeeMinor: json['lateFeeMinor'] == null ? null : json['lateFeeMinor'] as int,
  );
  /// [tier] as a [CancellationTier], or null when this client does not know the value.
  CancellationTier? get tierValue => CancellationTier.tryParse(tier);
  Map<String, dynamic> toJson() => {
    'id': id,
    'tripId': tripId,
    'currency': currency,
    'feeMinor': feeMinor,
    'refundMinor': refundMinor,
    'expiresAt': expiresAt,
    'tier': tier,
    'deadlineAt': deadlineAt,
    if (lateFeeMinor != null) 'lateFeeMinor': lateFeeMinor,
  };
}

class Session {
  final String token;
  final String alias;
  final String role;
  final String audience;
  const Session({required this.token, required this.alias, required this.role, required this.audience});
  factory Session.fromJson(Map<String, dynamic> json) => Session(
    token: json['token'] as String,
    alias: json['alias'] as String,
    role: json['role'] as String,
    audience: json['audience'] as String,
  );
  /// [audience] as a [Audience], or null when this client does not know the value.
  Audience? get audienceValue => Audience.tryParse(audience);
  Map<String, dynamic> toJson() => {
    'token': token,
    'alias': alias,
    'role': role,
    'audience': audience,
  };
}

class Login {
  final String alias;
  final String audience;
  final Assertion? proof;
  const Login({required this.alias, required this.audience, this.proof});
  factory Login.fromJson(Map<String, dynamic> json) => Login(
    alias: json['alias'] as String,
    audience: json['audience'] as String,
    proof: json['proof'] == null ? null : Assertion.fromJson(json['proof'] as Map<String, dynamic>),
  );
  /// [audience] as a [Audience], or null when this client does not know the value.
  Audience? get audienceValue => Audience.tryParse(audience);
  Map<String, dynamic> toJson() => {
    'alias': alias,
    'audience': audience,
    if (proof != null) 'proof': proof?.toJson(),
  };
}

/// The server rebuilds and reprices the offer from these values and never trusts a client price. Dates are local calendar dates with no offset and are always required: a quote never falls back to sample dates.
class QuoteRequest {
  final String offerId;
  /// Travelers (hotel guests or flight passengers). A car rental has one driver, so cars accept only 1.
  final int? quantity;
  /// Required. Local start date: hotel check-in, flight departure or car pickup, not past and at most 550 days ahead. For a car it equals pickupDate when both are sent.
  final String startDate;
  /// Local end date. Required for hotels (check-out) and cars (drop-off, unless dropoffDate is sent); a flight's return date, omitted for one way. For a car it equals dropoffDate when both are sent.
  final String? endDate;
  /// Departure airport code. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination).
  final String? origin;
  /// Arrival airport code. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination).
  final String? destination;
  /// Requested cabin. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination).
  final String? cabin;
  /// Required for cars: the pickup counter code (YYZ, YVR, YYC, YUL, BZE, JFK, MIA, LHR). Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? pickup;
  /// Drop-off counter code in the pickup's country. Omit to return to the pickup counter; a different counter adds the one-way fee. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? dropoff;
  /// Pickup date in the pickup zone. startDate is still required and must equal it. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? pickupDate;
  /// Required for cars: pickup time (HH:MM) in the pickup zone, within counter hours 07:00-23:00, otherwise OUTSIDE_COUNTER_HOURS. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? pickupTime;
  /// Drop-off date in the drop-off zone. Stands in for endDate. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? dropoffDate;
  /// Required for cars: drop-off time (HH:MM) in the drop-off zone, after pickup and within 30 started days. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? dropoffTime;
  /// Driver age band; the default is 25_69. Anything else is DRIVER_AGE_UNSUPPORTED. Cars only. Other kinds accept a string of at most 120 characters and ignore it.
  final String? driverAge;
  const QuoteRequest({required this.offerId, this.quantity, required this.startDate, this.endDate, this.origin, this.destination, this.cabin, this.pickup, this.dropoff, this.pickupDate, this.pickupTime, this.dropoffDate, this.dropoffTime, this.driverAge});
  factory QuoteRequest.fromJson(Map<String, dynamic> json) => QuoteRequest(
    offerId: json['offerId'] as String,
    quantity: json['quantity'] == null ? null : json['quantity'] as int,
    startDate: json['startDate'] as String,
    endDate: json['endDate'] == null ? null : json['endDate'] as String,
    origin: json['origin'] == null ? null : json['origin'] as String,
    destination: json['destination'] == null ? null : json['destination'] as String,
    cabin: json['cabin'] == null ? null : json['cabin'] as String,
    pickup: json['pickup'] == null ? null : json['pickup'] as String,
    dropoff: json['dropoff'] == null ? null : json['dropoff'] as String,
    pickupDate: json['pickupDate'] == null ? null : json['pickupDate'] as String,
    pickupTime: json['pickupTime'] == null ? null : json['pickupTime'] as String,
    dropoffDate: json['dropoffDate'] == null ? null : json['dropoffDate'] as String,
    dropoffTime: json['dropoffTime'] == null ? null : json['dropoffTime'] as String,
    driverAge: json['driverAge'] == null ? null : json['driverAge'] as String,
  );
  /// [driverAge] as a [DriverAgeBand], or null when this client does not know the value.
  DriverAgeBand? get driverAgeValue => DriverAgeBand.tryParse(driverAge);
  Map<String, dynamic> toJson() => {
    'offerId': offerId,
    if (quantity != null) 'quantity': quantity,
    'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
    if (origin != null) 'origin': origin,
    if (destination != null) 'destination': destination,
    if (cabin != null) 'cabin': cabin,
    if (pickup != null) 'pickup': pickup,
    if (dropoff != null) 'dropoff': dropoff,
    if (pickupDate != null) 'pickupDate': pickupDate,
    if (pickupTime != null) 'pickupTime': pickupTime,
    if (dropoffDate != null) 'dropoffDate': dropoffDate,
    if (dropoffTime != null) 'dropoffTime': dropoffTime,
    if (driverAge != null) 'driverAge': driverAge,
  };
}

class Purchase {
  final String quoteId;
  /// The payment method reference a client SDK produced; never card data. It must match the deployment's GET /v1/payment-config provider: mock takes the tok_mock_ fixtures only, stripe takes a Stripe ConfirmationToken id (ctoken_, web Payment Element) or PaymentMethod id (pm_, mobile card field) only. Anything else is 400 INVALID_PAYMENT_TOKEN (v1.2.5).
  final String paymentToken;
  /// Minor units. All v1 mock offers use USD or CAD, exponent 2.
  final int acceptedTotalMinor;
  /// Lead traveler name. Optional for hotels and flights (2-90 characters when sent). Required for cars: the lead driver's name as written on their licence, 1-80 characters. No line breaks or hidden characters; otherwise INVALID_TRAVELER.
  final String? passengerName;
  /// Optional booking contact email. Required when Quote.travelerRequirements.contact lists contactEmail.
  final String? contactEmail;
  /// v1.2.6: booking contact phone in E.164 form (a plus sign, the country code and the number, digits only, as sent: clients remove spaces, dashes and brackets before sending). Required when Quote.travelerRequirements.contact lists contactPhone; otherwise optional and not stored. Anything else is INVALID_TRAVELER with field contactPhone.
  final String? contactPhone;
  /// v1.2.6: one entry per passenger, in order, when Quote.travelerRequirements is present; exactly travelerRequirements.travelers entries (at most 9), each with every field it lists. Omit it for a quote without travelerRequirements (sending it then is INVALID_TRAVELER). A refused value names error.field travelers[<index>].<field>, for example travelers[0].bornOn.
  final List<PurchaseTraveler>? travelers;
  const Purchase({required this.quoteId, required this.paymentToken, required this.acceptedTotalMinor, this.passengerName, this.contactEmail, this.contactPhone, this.travelers});
  factory Purchase.fromJson(Map<String, dynamic> json) => Purchase(
    quoteId: json['quoteId'] as String,
    paymentToken: json['paymentToken'] as String,
    acceptedTotalMinor: json['acceptedTotalMinor'] as int,
    passengerName: json['passengerName'] == null ? null : json['passengerName'] as String,
    contactEmail: json['contactEmail'] == null ? null : json['contactEmail'] as String,
    contactPhone: json['contactPhone'] == null ? null : json['contactPhone'] as String,
    travelers: json['travelers'] == null ? null : (json['travelers'] as List).map((entry) => PurchaseTraveler.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'quoteId': quoteId,
    'paymentToken': paymentToken,
    'acceptedTotalMinor': acceptedTotalMinor,
    if (passengerName != null) 'passengerName': passengerName,
    if (contactEmail != null) 'contactEmail': contactEmail,
    if (contactPhone != null) 'contactPhone': contactPhone,
    if (travelers != null) 'travelers': travelers?.map((e) => e.toJson()).toList(),
  };
}

/// One passenger or guest for the supplier (v1.2.6). Stored encrypted for the booking and removed once the supplier has the booking; never shown to staff or returned by the API.
class PurchaseTraveler {
  final String? title;
  /// Given names as on the passport or ID, 1-60 characters after trimming, no line breaks or hidden characters.
  final String givenName;
  /// Family name as on the passport or ID, same rule as givenName.
  final String familyName;
  final String? gender;
  /// Date of birth (YYYY-MM-DD), within TravelerRequirements.bornOnEarliest and bornOnLatest.
  final String? bornOn;
  const PurchaseTraveler({this.title, required this.givenName, required this.familyName, this.gender, this.bornOn});
  factory PurchaseTraveler.fromJson(Map<String, dynamic> json) => PurchaseTraveler(
    title: json['title'] == null ? null : json['title'] as String,
    givenName: json['givenName'] as String,
    familyName: json['familyName'] as String,
    gender: json['gender'] == null ? null : json['gender'] as String,
    bornOn: json['bornOn'] == null ? null : json['bornOn'] as String,
  );
  /// [title] as a [TravelerTitle], or null when this client does not know the value.
  TravelerTitle? get titleValue => TravelerTitle.tryParse(title);
  /// [gender] as a [TravelerGender], or null when this client does not know the value.
  TravelerGender? get genderValue => TravelerGender.tryParse(gender);
  Map<String, dynamic> toJson() => {
    if (title != null) 'title': title,
    'givenName': givenName,
    'familyName': familyName,
    if (gender != null) 'gender': gender,
    if (bornOn != null) 'bornOn': bornOn,
  };
}

class Cancel {
  final String quoteId;
  const Cancel({required this.quoteId});
  factory Cancel.fromJson(Map<String, dynamic> json) => Cancel(
    quoteId: json['quoteId'] as String,
  );
  Map<String, dynamic> toJson() => {
    'quoteId': quoteId,
  };
}

class Empty {
  const Empty();
  factory Empty.fromJson(Map<String, dynamic> json) => const Empty();
  Map<String, dynamic> toJson() => {
  };
}

class OfferPage {
  final List<Offer> items;
  final String? nextCursor;
  const OfferPage({required this.items, required this.nextCursor});
  factory OfferPage.fromJson(Map<String, dynamic> json) => OfferPage(
    items: (json['items'] as List).map((entry) => Offer.fromJson(entry as Map<String, dynamic>)).toList(),
    nextCursor: json['nextCursor'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'nextCursor': nextCursor,
  };
}

class TripPage {
  final List<Trip> items;
  final String? nextCursor;
  const TripPage({required this.items, required this.nextCursor});
  factory TripPage.fromJson(Map<String, dynamic> json) => TripPage(
    items: (json['items'] as List).map((entry) => Trip.fromJson(entry as Map<String, dynamic>)).toList(),
    nextCursor: json['nextCursor'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'nextCursor': nextCursor,
  };
}

class TravelCapabilities {
  final String profile;
  final bool flights;
  final bool stays;
  /// Bookable car catalog. Never substitutes sandbox counter rates.
  final bool cars;
  /// Local supplier pay-at-counter reservations only. No prepaid or guaranteed rates.
  final bool counterRentals;
  const TravelCapabilities({required this.profile, required this.flights, required this.stays, required this.cars, required this.counterRentals});
  factory TravelCapabilities.fromJson(Map<String, dynamic> json) => TravelCapabilities(
    profile: json['profile'] as String,
    flights: json['flights'] as bool,
    stays: json['stays'] as bool,
    cars: json['cars'] as bool,
    counterRentals: json['counterRentals'] as bool,
  );
  /// [profile] as a [TravelProfile], or null when this client does not know the value.
  TravelProfile? get profileValue => TravelProfile.tryParse(profile);
  Map<String, dynamic> toJson() => {
    'profile': profile,
    'flights': flights,
    'stays': stays,
    'cars': cars,
    'counterRentals': counterRentals,
  };
}

class PaymentConfig {
  final String provider;
  /// Sent with provider stripe only: the Stripe publishable key of this deployment's mode (pk_test_ in a sandbox, pk_live_ in live mode). Load Stripe.js or the Stripe mobile SDK with it. Not a secret.
  final String? publishableKey;
  const PaymentConfig({required this.provider, this.publishableKey});
  factory PaymentConfig.fromJson(Map<String, dynamic> json) => PaymentConfig(
    provider: json['provider'] as String,
    publishableKey: json['publishableKey'] == null ? null : json['publishableKey'] as String,
  );
  /// [provider] as a [CheckoutPaymentProvider], or null when this client does not know the value.
  CheckoutPaymentProvider? get providerValue => CheckoutPaymentProvider.tryParse(provider);
  Map<String, dynamic> toJson() => {
    'provider': provider,
    if (publishableKey != null) 'publishableKey': publishableKey,
  };
}

class ApiErrorBody {
  /// Branch on code. PRICE_CHANGED, QUOTE_EXPIRED, SOLD_OUT and STALE_REQUEST require a refreshed offer or record. PAYMENT_DECLINED and PAYMENT_STEP_UP_REQUIRED require an explicit new payment decision. IDEMPOTENCY_CONFLICT rejects key reuse with a different purchase. RATE_LIMITED, TOO_MANY_ATTEMPTS and SERVICE_BUSY carry Retry-After, as do provider 429 and 503 responses that bring a hint. 4xx validation errors carry field when the server names the request field. Unauthorized objects receive a uniform unavailable response. x-error-codes lists every code a client may branch on; any other code is sent only with a 5xx status and means the service is unavailable.
  final Map<String, dynamic> error;
  const ApiErrorBody({required this.error});
  factory ApiErrorBody.fromJson(Map<String, dynamic> json) => ApiErrorBody(
    error: json['error'] as Map<String, dynamic>,
  );
  Map<String, dynamic> toJson() => {
    'error': error,
  };
}

/// Offer.details for kind car. A trip's details carry the same fields plus capabilities, passengerName (the lead driver, owner only), refundStatus and cancellation (CancellationStatus). Online amounts (baseMinor, feeMinor with youngDriverFeeMinor and oneWayFeeMinor, taxMinor, the cancellation fees) are in the offer currency and make up totalMinor. Counter amounts (depositMinor, extraKmMinor) are in depositCurrency and are never charged online.
class CarDetails {
  /// Pickup counter code.
  final String pickup;
  /// Drop-off counter code.
  final String dropoff;
  final String pickupLabel;
  final String dropoffLabel;
  /// Pickup wall time in pickupZone.
  final String pickupLocal;
  /// Drop-off wall time in dropoffZone.
  final String dropoffLocal;
  /// IANA zone of the pickup counter.
  final String pickupZone;
  /// IANA zone of the drop-off counter.
  final String dropoffZone;
  /// Pickup local date.
  final String startDate;
  /// Drop-off local date.
  final String endDate;
  /// Started 24-hour periods between the pickup and drop-off instants.
  final int rentalDays;
  final String vehicleClass;
  /// Example vehicle, for example "Kia Rio or similar".
  final String vehicleName;
  final int seats;
  final int bags;
  final int doors;
  final String transmission;
  final String fuelPolicy;
  final bool airConditioning;
  final String mileage;
  /// Total included kilometres for a limited-mileage rate; null when unlimited.
  final int? includedKm;
  /// Charge per kilometre beyond includedKm, paid at the counter in depositCurrency (not the offer currency). Never part of totalMinor.
  final int extraKmMinor;
  final String counter;
  /// Rental company display name.
  final String supplier;
  final String supplierCode;
  final String driverAgeBand;
  /// Always 1.
  final int drivers;
  /// Security deposit held at the counter in depositCurrency. Never part of totalMinor and never charged online.
  final int depositMinor;
  /// Currency of every amount paid or held at the counter (depositMinor, extraKmMinor). It can differ from the offer currency: show counter amounts in depositCurrency, never in Offer.currency.
  final String depositCurrency;
  /// Charged online in the offer currency as part of totalMinor (not at the counter): 2500 per rental day for band 21_24.
  final int youngDriverFeeMinor;
  /// Charged online in the offer currency as part of totalMinor (not at the counter) when the drop-off counter differs from pickup.
  final int oneWayFeeMinor;
  /// Daily rate times rental days.
  final int baseMinor;
  final int taxMinor;
  /// youngDriverFeeMinor plus oneWayFeeMinor. totalMinor = baseMinor + feeMinor + taxMinor.
  final int feeMinor;
  final String pickupInstructions;
  /// Refundable rates only: the fee charged when cancelling within 24 hours before pickup.
  final int? lateCancellationFeeMinor;
  /// Refundable rates only: end of free cancellation, local wall time in cancellationTimeZone. Omitted from offers and quotes once it has passed (v1.2.2): never show a passed deadline as a promise.
  final String? cancellationDeadline;
  /// Refundable rates only: IANA zone of cancellationDeadline (the pick-up zone). Show it as a place ("Toronto time"), never as the raw id. Omitted with cancellationDeadline.
  final String? cancellationTimeZone;
  /// Refundable rates only: end of free cancellation as an absolute UTC instant (24 elapsed hours before pick-up). Omitted with cancellationDeadline once it has passed.
  final String? cancellationDeadlineAt;
  /// v1.2.2, offer responses only (search results and offer detail): the cancellation tier in force at the request instant, computed by the server from the counter-local pick-up. Inside 24 hours of pick-up a refundable rate is tier late (feeMinor and lateFeeMinor 1500, deadlineAt the pick-up) and the free-cancellation fields above are omitted. Optional: render the generic terms when it is absent.
  final CancellationStatus? cancellation;
  const CarDetails({required this.pickup, required this.dropoff, required this.pickupLabel, required this.dropoffLabel, required this.pickupLocal, required this.dropoffLocal, required this.pickupZone, required this.dropoffZone, required this.startDate, required this.endDate, required this.rentalDays, required this.vehicleClass, required this.vehicleName, required this.seats, required this.bags, required this.doors, required this.transmission, required this.fuelPolicy, required this.airConditioning, required this.mileage, required this.includedKm, required this.extraKmMinor, required this.counter, required this.supplier, required this.supplierCode, required this.driverAgeBand, required this.drivers, required this.depositMinor, required this.depositCurrency, required this.youngDriverFeeMinor, required this.oneWayFeeMinor, required this.baseMinor, required this.taxMinor, required this.feeMinor, required this.pickupInstructions, this.lateCancellationFeeMinor, this.cancellationDeadline, this.cancellationTimeZone, this.cancellationDeadlineAt, this.cancellation});
  factory CarDetails.fromJson(Map<String, dynamic> json) => CarDetails(
    pickup: json['pickup'] as String,
    dropoff: json['dropoff'] as String,
    pickupLabel: json['pickupLabel'] as String,
    dropoffLabel: json['dropoffLabel'] as String,
    pickupLocal: json['pickupLocal'] as String,
    dropoffLocal: json['dropoffLocal'] as String,
    pickupZone: json['pickupZone'] as String,
    dropoffZone: json['dropoffZone'] as String,
    startDate: json['startDate'] as String,
    endDate: json['endDate'] as String,
    rentalDays: json['rentalDays'] as int,
    vehicleClass: json['vehicleClass'] as String,
    vehicleName: json['vehicleName'] as String,
    seats: json['seats'] as int,
    bags: json['bags'] as int,
    doors: json['doors'] as int,
    transmission: json['transmission'] as String,
    fuelPolicy: json['fuelPolicy'] as String,
    airConditioning: json['airConditioning'] as bool,
    mileage: json['mileage'] as String,
    includedKm: json['includedKm'] as int?,
    extraKmMinor: json['extraKmMinor'] as int,
    counter: json['counter'] as String,
    supplier: json['supplier'] as String,
    supplierCode: json['supplierCode'] as String,
    driverAgeBand: json['driverAgeBand'] as String,
    drivers: json['drivers'] as int,
    depositMinor: json['depositMinor'] as int,
    depositCurrency: json['depositCurrency'] as String,
    youngDriverFeeMinor: json['youngDriverFeeMinor'] as int,
    oneWayFeeMinor: json['oneWayFeeMinor'] as int,
    baseMinor: json['baseMinor'] as int,
    taxMinor: json['taxMinor'] as int,
    feeMinor: json['feeMinor'] as int,
    pickupInstructions: json['pickupInstructions'] as String,
    lateCancellationFeeMinor: json['lateCancellationFeeMinor'] == null ? null : json['lateCancellationFeeMinor'] as int,
    cancellationDeadline: json['cancellationDeadline'] == null ? null : json['cancellationDeadline'] as String,
    cancellationTimeZone: json['cancellationTimeZone'] == null ? null : json['cancellationTimeZone'] as String,
    cancellationDeadlineAt: json['cancellationDeadlineAt'] == null ? null : json['cancellationDeadlineAt'] as String,
    cancellation: json['cancellation'] == null ? null : CancellationStatus.fromJson(json['cancellation'] as Map<String, dynamic>),
  );
  /// [vehicleClass] as a [VehicleClass], or null when this client does not know the value.
  VehicleClass? get vehicleClassValue => VehicleClass.tryParse(vehicleClass);
  /// [transmission] as a [Transmission], or null when this client does not know the value.
  Transmission? get transmissionValue => Transmission.tryParse(transmission);
  /// [fuelPolicy] as a [FuelPolicy], or null when this client does not know the value.
  FuelPolicy? get fuelPolicyValue => FuelPolicy.tryParse(fuelPolicy);
  /// [mileage] as a [MileagePolicy], or null when this client does not know the value.
  MileagePolicy? get mileageValue => MileagePolicy.tryParse(mileage);
  /// [counter] as a [RentalCounter], or null when this client does not know the value.
  RentalCounter? get counterValue => RentalCounter.tryParse(counter);
  /// [supplierCode] as a [RentalSupplier], or null when this client does not know the value.
  RentalSupplier? get supplierCodeValue => RentalSupplier.tryParse(supplierCode);
  /// [driverAgeBand] as a [DriverAgeBand], or null when this client does not know the value.
  DriverAgeBand? get driverAgeBandValue => DriverAgeBand.tryParse(driverAgeBand);
  Map<String, dynamic> toJson() => {
    'pickup': pickup,
    'dropoff': dropoff,
    'pickupLabel': pickupLabel,
    'dropoffLabel': dropoffLabel,
    'pickupLocal': pickupLocal,
    'dropoffLocal': dropoffLocal,
    'pickupZone': pickupZone,
    'dropoffZone': dropoffZone,
    'startDate': startDate,
    'endDate': endDate,
    'rentalDays': rentalDays,
    'vehicleClass': vehicleClass,
    'vehicleName': vehicleName,
    'seats': seats,
    'bags': bags,
    'doors': doors,
    'transmission': transmission,
    'fuelPolicy': fuelPolicy,
    'airConditioning': airConditioning,
    'mileage': mileage,
    'includedKm': includedKm,
    'extraKmMinor': extraKmMinor,
    'counter': counter,
    'supplier': supplier,
    'supplierCode': supplierCode,
    'driverAgeBand': driverAgeBand,
    'drivers': drivers,
    'depositMinor': depositMinor,
    'depositCurrency': depositCurrency,
    'youngDriverFeeMinor': youngDriverFeeMinor,
    'oneWayFeeMinor': oneWayFeeMinor,
    'baseMinor': baseMinor,
    'taxMinor': taxMinor,
    'feeMinor': feeMinor,
    'pickupInstructions': pickupInstructions,
    if (lateCancellationFeeMinor != null) 'lateCancellationFeeMinor': lateCancellationFeeMinor,
    if (cancellationDeadline != null) 'cancellationDeadline': cancellationDeadline,
    if (cancellationTimeZone != null) 'cancellationTimeZone': cancellationTimeZone,
    if (cancellationDeadlineAt != null) 'cancellationDeadlineAt': cancellationDeadlineAt,
    if (cancellation != null) 'cancellation': cancellation?.toJson(),
  };
}

/// The cancellation tier in force at an instant, computed by the server; clients render it and compute no rules. Trip.details.cancellation: the tier when the trip was read, sent on GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and POST /v1/trips/{id}/cancel. v1.2.2 adds the same object, with the same rule, to offer details (Offer.details.cancellation on GET /v1/hotels, /v1/flights and /v1/cars results and GET /v1/offers/{id}) and to Quote.details.cancellation, computed for the request instant from the counter-local pick-up (cars) or the property or airline deadline (hotels, flights); on offers and quotes feeMinor is not capped (nothing is refunded yet) and a nonrefundable rate is tier none. Omitted when the supplier's terms cannot be read right now (a supplier error, or no answer within 1.5 seconds: the response is returned on time without it); then show the generic terms, never a passed deadline as a promise. Hide the cancel action for tier none. Once the free deadline has passed the tier is late or none: never show a 'Free cancellation until' step then. For tier late, show that cancelling now costs feeMinor until deadlineAt (the pick-up) instead of the past free-cancellation deadline. Request a cancellation quote before cancelling: only a quote binds the fee. A pending or held trip should not show the tier line until it is confirmed.
class CancellationStatus {
  final String tier;
  /// Fee if cancelled now; absent when tier is none. Capped at the trip's remaining refundable balance, so it equals what a cancellation quote at the same instant would charge.
  final int? feeMinor;
  /// End of the current tier as an absolute UTC instant; absent when tier is none.
  final String? deadlineAt;
  /// Refundable car rates only: the fee once the free window ends. Also sent with tier none.
  final int? lateFeeMinor;
  const CancellationStatus({required this.tier, this.feeMinor, this.deadlineAt, this.lateFeeMinor});
  factory CancellationStatus.fromJson(Map<String, dynamic> json) => CancellationStatus(
    tier: json['tier'] as String,
    feeMinor: json['feeMinor'] == null ? null : json['feeMinor'] as int,
    deadlineAt: json['deadlineAt'] == null ? null : json['deadlineAt'] as String,
    lateFeeMinor: json['lateFeeMinor'] == null ? null : json['lateFeeMinor'] as int,
  );
  /// [tier] as a [CancellationTier], or null when this client does not know the value.
  CancellationTier? get tierValue => CancellationTier.tryParse(tier);
  Map<String, dynamic> toJson() => {
    'tier': tier,
    if (feeMinor != null) 'feeMinor': feeMinor,
    if (deadlineAt != null) 'deadlineAt': deadlineAt,
    if (lateFeeMinor != null) 'lateFeeMinor': lateFeeMinor,
  };
}

class Assertion {
  final String challengeId;
  final String credentialId;
  final String clientData;
  final String authenticatorData;
  final String signature;
  final String? userHandle;
  const Assertion({required this.challengeId, required this.credentialId, required this.clientData, required this.authenticatorData, required this.signature, this.userHandle});
  factory Assertion.fromJson(Map<String, dynamic> json) => Assertion(
    challengeId: json['challengeId'] as String,
    credentialId: json['credentialId'] as String,
    clientData: json['clientData'] as String,
    authenticatorData: json['authenticatorData'] as String,
    signature: json['signature'] as String,
    userHandle: json['userHandle'] == null ? null : json['userHandle'] as String,
  );
  Map<String, dynamic> toJson() => {
    'challengeId': challengeId,
    'credentialId': credentialId,
    'clientData': clientData,
    'authenticatorData': authenticatorData,
    'signature': signature,
    if (userHandle != null) 'userHandle': userHandle,
  };
}

class PasskeyChallengeRequest {
  final String purpose;
  final String? alias;
  final String? recoveryCode;
  const PasskeyChallengeRequest({required this.purpose, this.alias, this.recoveryCode});
  factory PasskeyChallengeRequest.fromJson(Map<String, dynamic> json) => PasskeyChallengeRequest(
    purpose: json['purpose'] as String,
    alias: json['alias'] == null ? null : json['alias'] as String,
    recoveryCode: json['recoveryCode'] == null ? null : json['recoveryCode'] as String,
  );
  /// [purpose] as a [PasskeyPurpose], or null when this client does not know the value.
  PasskeyPurpose? get purposeValue => PasskeyPurpose.tryParse(purpose);
  Map<String, dynamic> toJson() => {
    'purpose': purpose,
    if (alias != null) 'alias': alias,
    if (recoveryCode != null) 'recoveryCode': recoveryCode,
  };
}

class PasskeyChallenge {
  final String id;
  final String challenge;
  final String rpId;
  final String? credentialId;
  final String? userHandle;
  const PasskeyChallenge({required this.id, required this.challenge, required this.rpId, this.credentialId, this.userHandle});
  factory PasskeyChallenge.fromJson(Map<String, dynamic> json) => PasskeyChallenge(
    id: json['id'] as String,
    challenge: json['challenge'] as String,
    rpId: json['rpId'] as String,
    credentialId: json['credentialId'] == null ? null : json['credentialId'] as String,
    userHandle: json['userHandle'] == null ? null : json['userHandle'] as String,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'challenge': challenge,
    'rpId': rpId,
    if (credentialId != null) 'credentialId': credentialId,
    if (userHandle != null) 'userHandle': userHandle,
  };
}

class PasskeyEnrollment {
  final String challengeId;
  final String credentialId;
  final String clientData;
  final String attestationObject;
  const PasskeyEnrollment({required this.challengeId, required this.credentialId, required this.clientData, required this.attestationObject});
  factory PasskeyEnrollment.fromJson(Map<String, dynamic> json) => PasskeyEnrollment(
    challengeId: json['challengeId'] as String,
    credentialId: json['credentialId'] as String,
    clientData: json['clientData'] as String,
    attestationObject: json['attestationObject'] as String,
  );
  Map<String, dynamic> toJson() => {
    'challengeId': challengeId,
    'credentialId': credentialId,
    'clientData': clientData,
    'attestationObject': attestationObject,
  };
}

class TravelerCredentials {
  final String email;
  /// 15 to 128 characters after NFKC normalization when creating an account.
  final String password;
  final String? code;
  const TravelerCredentials({required this.email, required this.password, this.code});
  factory TravelerCredentials.fromJson(Map<String, dynamic> json) => TravelerCredentials(
    email: json['email'] as String,
    password: json['password'] as String,
    code: json['code'] == null ? null : json['code'] as String,
  );
  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
    if (code != null) 'code': code,
  };
}

class FactorChange {
  final String action;
  final String? password;
  final String? code;
  const FactorChange({required this.action, this.password, this.code});
  factory FactorChange.fromJson(Map<String, dynamic> json) => FactorChange(
    action: json['action'] as String,
    password: json['password'] == null ? null : json['password'] as String,
    code: json['code'] == null ? null : json['code'] as String,
  );
  Map<String, dynamic> toJson() => {
    'action': action,
    if (password != null) 'password': password,
    if (code != null) 'code': code,
  };
}

class FactorState {
  final bool enabled;
  final String? secret;
  const FactorState({required this.enabled, this.secret});
  factory FactorState.fromJson(Map<String, dynamic> json) => FactorState(
    enabled: json['enabled'] as bool,
    secret: json['secret'] == null ? null : json['secret'] as String,
  );
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    if (secret != null) 'secret': secret,
  };
}

class SessionInfo {
  final String alias;
  final String role;
  final String audience;
  const SessionInfo({required this.alias, required this.role, required this.audience});
  factory SessionInfo.fromJson(Map<String, dynamic> json) => SessionInfo(
    alias: json['alias'] as String,
    role: json['role'] as String,
    audience: json['audience'] as String,
  );
  /// [audience] as a [Audience], or null when this client does not know the value.
  Audience? get audienceValue => Audience.tryParse(audience);
  Map<String, dynamic> toJson() => {
    'alias': alias,
    'role': role,
    'audience': audience,
  };
}

class Account {
  final bool saved;
  final String? name;
  final String? email;
  const Account({required this.saved, this.name, this.email});
  factory Account.fromJson(Map<String, dynamic> json) => Account(
    saved: json['saved'] as bool,
    name: json['name'] == null ? null : json['name'] as String,
    email: json['email'] == null ? null : json['email'] as String,
  );
  Map<String, dynamic> toJson() => {
    'saved': saved,
    if (name != null) 'name': name,
    if (email != null) 'email': email,
  };
}

class RentalRate {
  final String supplier;
  final String vehicle;
  final String category;
  final String transmission;
  final int seats;
  final String currency;
  final int totalMinor;
  final String paymentType;
  final String? rateKey;
  const RentalRate({required this.supplier, required this.vehicle, required this.category, required this.transmission, required this.seats, required this.currency, required this.totalMinor, required this.paymentType, this.rateKey});
  factory RentalRate.fromJson(Map<String, dynamic> json) => RentalRate(
    supplier: json['supplier'] as String,
    vehicle: json['vehicle'] as String,
    category: json['category'] as String,
    transmission: json['transmission'] as String,
    seats: json['seats'] as int,
    currency: json['currency'] as String,
    totalMinor: json['totalMinor'] as int,
    paymentType: json['paymentType'] as String,
    rateKey: json['rateKey'] == null ? null : json['rateKey'] as String,
  );
  Map<String, dynamic> toJson() => {
    'supplier': supplier,
    'vehicle': vehicle,
    'category': category,
    'transmission': transmission,
    'seats': seats,
    'currency': currency,
    'totalMinor': totalMinor,
    'paymentType': paymentType,
    if (rateKey != null) 'rateKey': rateKey,
  };
}

class RentalRates {
  final List<RentalRate> items;
  final bool testLocation;
  const RentalRates({required this.items, required this.testLocation});
  factory RentalRates.fromJson(Map<String, dynamic> json) => RentalRates(
    items: (json['items'] as List).map((entry) => RentalRate.fromJson(entry as Map<String, dynamic>)).toList(),
    testLocation: json['testLocation'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'testLocation': testLocation,
  };
}

class RentalQuoteRequest {
  final String rateKey;
  const RentalQuoteRequest({required this.rateKey});
  factory RentalQuoteRequest.fromJson(Map<String, dynamic> json) => RentalQuoteRequest(
    rateKey: json['rateKey'] as String,
  );
  Map<String, dynamic> toJson() => {
    'rateKey': rateKey,
  };
}

class RentalDriver {
  final String givenName;
  final String familyName;
  final String bornOn;
  final String email;
  final String phone;
  const RentalDriver({required this.givenName, required this.familyName, required this.bornOn, required this.email, required this.phone});
  factory RentalDriver.fromJson(Map<String, dynamic> json) => RentalDriver(
    givenName: json['givenName'] as String,
    familyName: json['familyName'] as String,
    bornOn: json['bornOn'] as String,
    email: json['email'] as String,
    phone: json['phone'] as String,
  );
  Map<String, dynamic> toJson() => {
    'givenName': givenName,
    'familyName': familyName,
    'bornOn': bornOn,
    'email': email,
    'phone': phone,
  };
}

class ReserveRental {
  final String quoteId;
  final int acceptedTotalMinor;
  final String currency;
  final RentalDriver driver;
  const ReserveRental({required this.quoteId, required this.acceptedTotalMinor, required this.currency, required this.driver});
  factory ReserveRental.fromJson(Map<String, dynamic> json) => ReserveRental(
    quoteId: json['quoteId'] as String,
    acceptedTotalMinor: json['acceptedTotalMinor'] as int,
    currency: json['currency'] as String,
    driver: RentalDriver.fromJson(json['driver'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'quoteId': quoteId,
    'acceptedTotalMinor': acceptedTotalMinor,
    'currency': currency,
    'driver': driver.toJson(),
  };
}

class RentalReservation {
  final String id;
  final String status;
  final String vehicle;
  final String supplier;
  final String location;
  final String pickupDate;
  final String dropoffDate;
  final int age;
  final String residence;
  final int totalMinor;
  final String currency;
  final List<String> terms;
  final bool freeCancellation;
  final String expiresAt;
  final String? confirmation;
  final String? driverName;
  final String? confirmedAt;
  const RentalReservation({required this.id, required this.status, required this.vehicle, required this.supplier, required this.location, required this.pickupDate, required this.dropoffDate, required this.age, required this.residence, required this.totalMinor, required this.currency, required this.terms, required this.freeCancellation, required this.expiresAt, this.confirmation, this.driverName, this.confirmedAt});
  factory RentalReservation.fromJson(Map<String, dynamic> json) => RentalReservation(
    id: json['id'] as String,
    status: json['status'] as String,
    vehicle: json['vehicle'] as String,
    supplier: json['supplier'] as String,
    location: json['location'] as String,
    pickupDate: json['pickupDate'] as String,
    dropoffDate: json['dropoffDate'] as String,
    age: json['age'] as int,
    residence: json['residence'] as String,
    totalMinor: json['totalMinor'] as int,
    currency: json['currency'] as String,
    terms: (json['terms'] as List).map((entry) => entry as String).toList(),
    freeCancellation: json['freeCancellation'] as bool,
    expiresAt: json['expiresAt'] as String,
    confirmation: json['confirmation'] == null ? null : json['confirmation'] as String,
    driverName: json['driverName'] == null ? null : json['driverName'] as String,
    confirmedAt: json['confirmedAt'] == null ? null : json['confirmedAt'] as String,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'status': status,
    'vehicle': vehicle,
    'supplier': supplier,
    'location': location,
    'pickupDate': pickupDate,
    'dropoffDate': dropoffDate,
    'age': age,
    'residence': residence,
    'totalMinor': totalMinor,
    'currency': currency,
    'terms': terms,
    'freeCancellation': freeCancellation,
    'expiresAt': expiresAt,
    if (confirmation != null) 'confirmation': confirmation,
    if (driverName != null) 'driverName': driverName,
    if (confirmedAt != null) 'confirmedAt': confirmedAt,
  };
}

class RentalList {
  final List<RentalReservation> items;
  const RentalList({required this.items});
  factory RentalList.fromJson(Map<String, dynamic> json) => RentalList(
    items: (json['items'] as List).map((entry) => RentalReservation.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class StaffItem {
  final String id;
  final String title;
  final String status;
  final int version;
  /// Minimal record facts for the staff role. Case, risk and refund rows carry kind (a ProductKind value: label the row by product and show a generic label for an unknown kind). Car rows on cases, risk and refunds add pickup and dropoff (counter code, local date and 24-hour time and the counter's place-style zone, for example "YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)"; v1.2.2, previously "YYZ 2027-01-11 10:00 local"), vehicleClass and supplier; never the driver's name, age band or contact. Support desk rows (v1.5) carry reference, topic, priority (normal or urgent), kind and booking (empty when the case names no booking), messageCount, lastAuthor, openedAt and updatedAt; the detail adds messages (author traveler, agent or system; body; time). Never the traveler's alias or contact.
  final Map<String, dynamic> fields;
  final List<String> actions;
  const StaffItem({required this.id, required this.title, required this.status, required this.version, required this.fields, required this.actions});
  factory StaffItem.fromJson(Map<String, dynamic> json) => StaffItem(
    id: json['id'] as String,
    title: json['title'] as String,
    status: json['status'] as String,
    version: json['version'] as int,
    fields: json['fields'] as Map<String, dynamic>,
    actions: (json['actions'] as List).map((entry) => entry as String).toList(),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'status': status,
    'version': version,
    'fields': fields,
    'actions': actions,
  };
}

class StaffPage {
  final List<StaffItem> items;
  final String? nextCursor;
  const StaffPage({required this.items, required this.nextCursor});
  factory StaffPage.fromJson(Map<String, dynamic> json) => StaffPage(
    items: (json['items'] as List).map((entry) => StaffItem.fromJson(entry as Map<String, dynamic>)).toList(),
    nextCursor: json['nextCursor'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'nextCursor': nextCursor,
  };
}

class StaffCommand {
  final String action;
  final int version;
  final String? reason;
  final int? amountMinor;
  final String? currency;
  final String? target;
  final String? role;
  final String? decision;
  final String? message;
  const StaffCommand({required this.action, required this.version, this.reason, this.amountMinor, this.currency, this.target, this.role, this.decision, this.message});
  factory StaffCommand.fromJson(Map<String, dynamic> json) => StaffCommand(
    action: json['action'] as String,
    version: json['version'] as int,
    reason: json['reason'] == null ? null : json['reason'] as String,
    amountMinor: json['amountMinor'] == null ? null : json['amountMinor'] as int,
    currency: json['currency'] == null ? null : json['currency'] as String,
    target: json['target'] == null ? null : json['target'] as String,
    role: json['role'] == null ? null : json['role'] as String,
    decision: json['decision'] == null ? null : json['decision'] as String,
    message: json['message'] == null ? null : json['message'] as String,
  );
  Map<String, dynamic> toJson() => {
    'action': action,
    'version': version,
    if (reason != null) 'reason': reason,
    if (amountMinor != null) 'amountMinor': amountMinor,
    if (currency != null) 'currency': currency,
    if (target != null) 'target': target,
    if (role != null) 'role': role,
    if (decision != null) 'decision': decision,
    if (message != null) 'message': message,
  };
}

class StaffWorkspace {
  final Map<String, dynamic> counts;
  const StaffWorkspace({required this.counts});
  factory StaffWorkspace.fromJson(Map<String, dynamic> json) => StaffWorkspace(
    counts: json['counts'] as Map<String, dynamic>,
  );
  Map<String, dynamic> toJson() => {
    'counts': counts,
  };
}

class Health {
  final String status;
  final String mode;
  const Health({required this.status, required this.mode});
  factory Health.fromJson(Map<String, dynamic> json) => Health(
    status: json['status'] as String,
    mode: json['mode'] as String,
  );
  Map<String, dynamic> toJson() => {
    'status': status,
    'mode': mode,
  };
}

class Liveness {
  final String status;
  final String? build;
  final Map<String, dynamic> checks;
  final int uptimeSeconds;
  const Liveness({required this.status, this.build, required this.checks, required this.uptimeSeconds});
  factory Liveness.fromJson(Map<String, dynamic> json) => Liveness(
    status: json['status'] as String,
    build: json['build'] == null ? null : json['build'] as String,
    checks: json['checks'] as Map<String, dynamic>,
    uptimeSeconds: json['uptimeSeconds'] as int,
  );
  Map<String, dynamic> toJson() => {
    'status': status,
    if (build != null) 'build': build,
    'checks': checks,
    'uptimeSeconds': uptimeSeconds,
  };
}

class Readiness {
  final String status;
  final String? build;
  /// Component codes: config, database, migrations (ok, ahead, pending or unknown), provider_<name> (blocking) and advisory_<name> (reported only).
  final Map<String, dynamic> checks;
  const Readiness({required this.status, this.build, required this.checks});
  factory Readiness.fromJson(Map<String, dynamic> json) => Readiness(
    status: json['status'] as String,
    build: json['build'] == null ? null : json['build'] as String,
    checks: json['checks'] as Map<String, dynamic>,
  );
  Map<String, dynamic> toJson() => {
    'status': status,
    if (build != null) 'build': build,
    'checks': checks,
  };
}

class GuideEntry {
  final String id;
  final String name;
  final String country;
  final String region;
  final String airport;
  final String idea;
  final String plan;
  final String photo;
  final String thumbnail;
  final String credit;
  final String source;
  final String license;
  final String terms;
  final String updated;
  final int nights;
  final List<String> moods;
  final bool gateway;
  final bool bundled;
  const GuideEntry({required this.id, required this.name, required this.country, required this.region, required this.airport, required this.idea, required this.plan, required this.photo, required this.thumbnail, required this.credit, required this.source, required this.license, required this.terms, required this.updated, required this.nights, required this.moods, required this.gateway, required this.bundled});
  factory GuideEntry.fromJson(Map<String, dynamic> json) => GuideEntry(
    id: json['id'] as String,
    name: json['name'] as String,
    country: json['country'] as String,
    region: json['region'] as String,
    airport: json['airport'] as String,
    idea: json['idea'] as String,
    plan: json['plan'] as String,
    photo: json['photo'] as String,
    thumbnail: json['thumbnail'] as String,
    credit: json['credit'] as String,
    source: json['source'] as String,
    license: json['license'] as String,
    terms: json['terms'] as String,
    updated: json['updated'] as String,
    nights: json['nights'] as int,
    moods: (json['moods'] as List).map((entry) => entry as String).toList(),
    gateway: json['gateway'] as bool,
    bundled: json['bundled'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'country': country,
    'region': region,
    'airport': airport,
    'idea': idea,
    'plan': plan,
    'photo': photo,
    'thumbnail': thumbnail,
    'credit': credit,
    'source': source,
    'license': license,
    'terms': terms,
    'updated': updated,
    'nights': nights,
    'moods': moods,
    'gateway': gateway,
    'bundled': bundled,
  };
}

class GuidePage {
  final String revision;
  final int total;
  final List<GuideEntry> items;
  final String? nextCursor;
  const GuidePage({required this.revision, required this.total, required this.items, required this.nextCursor});
  factory GuidePage.fromJson(Map<String, dynamic> json) => GuidePage(
    revision: json['revision'] as String,
    total: json['total'] as int,
    items: (json['items'] as List).map((entry) => GuideEntry.fromJson(entry as Map<String, dynamic>)).toList(),
    nextCursor: json['nextCursor'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'revision': revision,
    'total': total,
    'items': items.map((e) => e.toJson()).toList(),
    'nextCursor': nextCursor,
  };
}

class DiscoveryImage {
  final String url;
  final String small;
  final String large;
  final String alt;
  final String credit;
  const DiscoveryImage({required this.url, required this.small, required this.large, required this.alt, required this.credit});
  factory DiscoveryImage.fromJson(Map<String, dynamic> json) => DiscoveryImage(
    url: json['url'] as String,
    small: json['small'] as String,
    large: json['large'] as String,
    alt: json['alt'] as String,
    credit: json['credit'] as String,
  );
  Map<String, dynamic> toJson() => {
    'url': url,
    'small': small,
    'large': large,
    'alt': alt,
    'credit': credit,
  };
}

class Destination {
  final String id;
  final String name;
  final String region;
  final String country;
  final String action;
  final String code;
  final DiscoveryImage image;
  const Destination({required this.id, required this.name, required this.region, required this.country, required this.action, required this.code, required this.image});
  factory Destination.fromJson(Map<String, dynamic> json) => Destination(
    id: json['id'] as String,
    name: json['name'] as String,
    region: json['region'] as String,
    country: json['country'] as String,
    action: json['action'] as String,
    code: json['code'] as String,
    image: DiscoveryImage.fromJson(json['image'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'region': region,
    'country': country,
    'action': action,
    'code': code,
    'image': image.toJson(),
  };
}

class DestinationList {
  final List<Destination> items;
  const DestinationList({required this.items});
  factory DestinationList.fromJson(Map<String, dynamic> json) => DestinationList(
    items: (json['items'] as List).map((entry) => Destination.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class DiscoveryRoute {
  final String origin;
  final String destination;
  final String city;
  final DiscoveryImage image;
  const DiscoveryRoute({required this.origin, required this.destination, required this.city, required this.image});
  factory DiscoveryRoute.fromJson(Map<String, dynamic> json) => DiscoveryRoute(
    origin: json['origin'] as String,
    destination: json['destination'] as String,
    city: json['city'] as String,
    image: DiscoveryImage.fromJson(json['image'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'origin': origin,
    'destination': destination,
    'city': city,
    'image': image.toJson(),
  };
}

class DiscoveryDrive {
  final String city;
  final String place;
  final String code;
  final DiscoveryImage image;
  const DiscoveryDrive({required this.city, required this.place, required this.code, required this.image});
  factory DiscoveryDrive.fromJson(Map<String, dynamic> json) => DiscoveryDrive(
    city: json['city'] as String,
    place: json['place'] as String,
    code: json['code'] as String,
    image: DiscoveryImage.fromJson(json['image'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'city': city,
    'place': place,
    'code': code,
    'image': image.toJson(),
  };
}

class DiscoveryWeekend {
  final String start;
  final String end;
  const DiscoveryWeekend({required this.start, required this.end});
  factory DiscoveryWeekend.fromJson(Map<String, dynamic> json) => DiscoveryWeekend(
    start: json['start'] as String,
    end: json['end'] as String,
  );
  Map<String, dynamic> toJson() => {
    'start': start,
    'end': end,
  };
}

class DiscoveryPlan {
  final String destinationId;
  final String start;
  final String end;
  final int guests;
  const DiscoveryPlan({required this.destinationId, required this.start, required this.end, required this.guests});
  factory DiscoveryPlan.fromJson(Map<String, dynamic> json) => DiscoveryPlan(
    destinationId: json['destinationId'] as String,
    start: json['start'] as String,
    end: json['end'] as String,
    guests: json['guests'] as int,
  );
  Map<String, dynamic> toJson() => {
    'destinationId': destinationId,
    'start': start,
    'end': end,
    'guests': guests,
  };
}

class DiscoveryDefaults {
  final String origin;
  final String destination;
  final String flightDate;
  final String stayStart;
  final String stayEnd;
  final String pickup;
  final int guests;
  final List<DiscoveryWeekend> weekends;
  const DiscoveryDefaults({required this.origin, required this.destination, required this.flightDate, required this.stayStart, required this.stayEnd, required this.pickup, required this.guests, required this.weekends});
  factory DiscoveryDefaults.fromJson(Map<String, dynamic> json) => DiscoveryDefaults(
    origin: json['origin'] as String,
    destination: json['destination'] as String,
    flightDate: json['flightDate'] as String,
    stayStart: json['stayStart'] as String,
    stayEnd: json['stayEnd'] as String,
    pickup: json['pickup'] as String,
    guests: json['guests'] as int,
    weekends: (json['weekends'] as List).map((entry) => DiscoveryWeekend.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'origin': origin,
    'destination': destination,
    'flightDate': flightDate,
    'stayStart': stayStart,
    'stayEnd': stayEnd,
    'pickup': pickup,
    'guests': guests,
    'weekends': weekends.map((e) => e.toJson()).toList(),
  };
}

class DiscoveryHome {
  final String revision;
  final List<Destination> destinations;
  final List<DiscoveryRoute> routes;
  final List<DiscoveryDrive> drives;
  final List<DiscoveryPlan> plans;
  final DiscoveryDefaults defaults;
  const DiscoveryHome({required this.revision, required this.destinations, required this.routes, required this.drives, required this.plans, required this.defaults});
  factory DiscoveryHome.fromJson(Map<String, dynamic> json) => DiscoveryHome(
    revision: json['revision'] as String,
    destinations: (json['destinations'] as List).map((entry) => Destination.fromJson(entry as Map<String, dynamic>)).toList(),
    routes: (json['routes'] as List).map((entry) => DiscoveryRoute.fromJson(entry as Map<String, dynamic>)).toList(),
    drives: (json['drives'] as List).map((entry) => DiscoveryDrive.fromJson(entry as Map<String, dynamic>)).toList(),
    plans: (json['plans'] as List).map((entry) => DiscoveryPlan.fromJson(entry as Map<String, dynamic>)).toList(),
    defaults: DiscoveryDefaults.fromJson(json['defaults'] as Map<String, dynamic>),
  );
  Map<String, dynamic> toJson() => {
    'revision': revision,
    'destinations': destinations.map((e) => e.toJson()).toList(),
    'routes': routes.map((e) => e.toJson()).toList(),
    'drives': drives.map((e) => e.toJson()).toList(),
    'plans': plans.map((e) => e.toJson()).toList(),
    'defaults': defaults.toJson(),
  };
}

class DriveList {
  final List<DiscoveryDrive> items;
  const DriveList({required this.items});
  factory DriveList.fromJson(Map<String, dynamic> json) => DriveList(
    items: (json['items'] as List).map((entry) => DiscoveryDrive.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class GuestSession {
  final String token;
  final String expiresAt;
  const GuestSession({required this.token, required this.expiresAt});
  factory GuestSession.fromJson(Map<String, dynamic> json) => GuestSession(
    token: json['token'] as String,
    expiresAt: json['expiresAt'] as String,
  );
  Map<String, dynamic> toJson() => {
    'token': token,
    'expiresAt': expiresAt,
  };
}

class Favorite {
  final String domain;
  final String type;
  final String id;
  const Favorite({required this.domain, required this.type, required this.id});
  factory Favorite.fromJson(Map<String, dynamic> json) => Favorite(
    domain: json['domain'] as String,
    type: json['type'] as String,
    id: json['id'] as String,
  );
  Map<String, dynamic> toJson() => {
    'domain': domain,
    'type': type,
    'id': id,
  };
}

class FavoriteList {
  final List<Favorite> items;
  const FavoriteList({required this.items});
  factory FavoriteList.fromJson(Map<String, dynamic> json) => FavoriteList(
    items: (json['items'] as List).map((entry) => Favorite.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class MergeFavorites {
  final bool consent;
  const MergeFavorites({required this.consent});
  factory MergeFavorites.fromJson(Map<String, dynamic> json) => MergeFavorites(
    consent: json['consent'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'consent': consent,
  };
}

class TravelerPreferences {
  final bool syncHistory;
  const TravelerPreferences({required this.syncHistory});
  factory TravelerPreferences.fromJson(Map<String, dynamic> json) => TravelerPreferences(
    syncHistory: json['syncHistory'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'syncHistory': syncHistory,
  };
}

class InboxItem {
  final String id;
  final String kind;
  final String title;
  final String detail;
  final String target;
  final String? resourceId;
  final String createdAt;
  final bool read;
  const InboxItem({required this.id, required this.kind, required this.title, required this.detail, required this.target, this.resourceId, required this.createdAt, required this.read});
  factory InboxItem.fromJson(Map<String, dynamic> json) => InboxItem(
    id: json['id'] as String,
    kind: json['kind'] as String,
    title: json['title'] as String,
    detail: json['detail'] as String,
    target: json['target'] as String,
    resourceId: json['resourceId'] == null ? null : json['resourceId'] as String,
    createdAt: json['createdAt'] as String,
    read: json['read'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'title': title,
    'detail': detail,
    'target': target,
    if (resourceId != null) 'resourceId': resourceId,
    'createdAt': createdAt,
    'read': read,
  };
}

class NotificationPage {
  final List<InboxItem> items;
  final String? nextCursor;
  final int unreadCount;
  const NotificationPage({required this.items, required this.nextCursor, required this.unreadCount});
  factory NotificationPage.fromJson(Map<String, dynamic> json) => NotificationPage(
    items: (json['items'] as List).map((entry) => InboxItem.fromJson(entry as Map<String, dynamic>)).toList(),
    nextCursor: json['nextCursor'] as String?,
    unreadCount: json['unreadCount'] as int,
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
    'nextCursor': nextCursor,
    'unreadCount': unreadCount,
  };
}

class UnreadCount {
  final int unreadCount;
  const UnreadCount({required this.unreadCount});
  factory UnreadCount.fromJson(Map<String, dynamic> json) => UnreadCount(
    unreadCount: json['unreadCount'] as int,
  );
  Map<String, dynamic> toJson() => {
    'unreadCount': unreadCount,
  };
}

class HistoryEntryRequest {
  final String vertical;
  final String place;
  final String start;
  final String? end;
  final String? startTime;
  final String? endTime;
  final int? party;
  const HistoryEntryRequest({required this.vertical, required this.place, required this.start, this.end, this.startTime, this.endTime, this.party});
  factory HistoryEntryRequest.fromJson(Map<String, dynamic> json) => HistoryEntryRequest(
    vertical: json['vertical'] as String,
    place: json['place'] as String,
    start: json['start'] as String,
    end: json['end'] == null ? null : json['end'] as String,
    startTime: json['startTime'] == null ? null : json['startTime'] as String,
    endTime: json['endTime'] == null ? null : json['endTime'] as String,
    party: json['party'] == null ? null : json['party'] as int,
  );
  Map<String, dynamic> toJson() => {
    'vertical': vertical,
    'place': place,
    'start': start,
    if (end != null) 'end': end,
    if (startTime != null) 'startTime': startTime,
    if (endTime != null) 'endTime': endTime,
    if (party != null) 'party': party,
  };
}

class HistoryEntry {
  final String id;
  final String vertical;
  final String place;
  final String start;
  final String? end;
  final String? startTime;
  final String? endTime;
  final int? party;
  const HistoryEntry({required this.id, required this.vertical, required this.place, required this.start, this.end, this.startTime, this.endTime, this.party});
  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    id: json['id'] as String,
    vertical: json['vertical'] as String,
    place: json['place'] as String,
    start: json['start'] as String,
    end: json['end'] == null ? null : json['end'] as String,
    startTime: json['startTime'] == null ? null : json['startTime'] as String,
    endTime: json['endTime'] == null ? null : json['endTime'] as String,
    party: json['party'] == null ? null : json['party'] as int,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'vertical': vertical,
    'place': place,
    'start': start,
    if (end != null) 'end': end,
    if (startTime != null) 'startTime': startTime,
    if (endTime != null) 'endTime': endTime,
    if (party != null) 'party': party,
  };
}

class HistoryEntryList {
  final List<HistoryEntry> items;
  const HistoryEntryList({required this.items});
  factory HistoryEntryList.fromJson(Map<String, dynamic> json) => HistoryEntryList(
    items: (json['items'] as List).map((entry) => HistoryEntry.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class FareWatchRequest {
  final String origin;
  final String destination;
  final String startDate;
  final String? endDate;
  final String cabin;
  final int guests;
  const FareWatchRequest({required this.origin, required this.destination, required this.startDate, this.endDate, required this.cabin, required this.guests});
  factory FareWatchRequest.fromJson(Map<String, dynamic> json) => FareWatchRequest(
    origin: json['origin'] as String,
    destination: json['destination'] as String,
    startDate: json['startDate'] as String,
    endDate: json['endDate'] == null ? null : json['endDate'] as String,
    cabin: json['cabin'] as String,
    guests: json['guests'] as int,
  );
  Map<String, dynamic> toJson() => {
    'origin': origin,
    'destination': destination,
    'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
    'cabin': cabin,
    'guests': guests,
  };
}

class FareWatch {
  final String id;
  final String origin;
  final String destination;
  final String startDate;
  final String? endDate;
  final String cabin;
  final int guests;
  const FareWatch({required this.id, required this.origin, required this.destination, required this.startDate, this.endDate, required this.cabin, required this.guests});
  factory FareWatch.fromJson(Map<String, dynamic> json) => FareWatch(
    id: json['id'] as String,
    origin: json['origin'] as String,
    destination: json['destination'] as String,
    startDate: json['startDate'] as String,
    endDate: json['endDate'] == null ? null : json['endDate'] as String,
    cabin: json['cabin'] as String,
    guests: json['guests'] as int,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'origin': origin,
    'destination': destination,
    'startDate': startDate,
    if (endDate != null) 'endDate': endDate,
    'cabin': cabin,
    'guests': guests,
  };
}

class FareWatchList {
  final List<FareWatch> items;
  const FareWatchList({required this.items});
  factory FareWatchList.fromJson(Map<String, dynamic> json) => FareWatchList(
    items: (json['items'] as List).map((entry) => FareWatch.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class SupportMessage {
  final String id;
  final String author;
  final String body;
  final String createdAt;
  const SupportMessage({required this.id, required this.author, required this.body, required this.createdAt});
  factory SupportMessage.fromJson(Map<String, dynamic> json) => SupportMessage(
    id: json['id'] as String,
    author: json['author'] as String,
    body: json['body'] as String,
    createdAt: json['createdAt'] as String,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'author': author,
    'body': body,
    'createdAt': createdAt,
  };
}

class SupportPreview {
  final String author;
  final String body;
  const SupportPreview({required this.author, required this.body});
  factory SupportPreview.fromJson(Map<String, dynamic> json) => SupportPreview(
    author: json['author'] as String,
    body: json['body'] as String,
  );
  Map<String, dynamic> toJson() => {
    'author': author,
    'body': body,
  };
}

class SupportCase {
  final String id;
  final String reference;
  final String topic;
  final String subject;
  final String priority;
  final String status;
  final int version;
  final String? bookingId;
  final String? bookingTitle;
  final String createdAt;
  final String updatedAt;
  final int messageCount;
  final SupportPreview? lastMessage;
  final List<SupportMessage>? messages;
  const SupportCase({required this.id, required this.reference, required this.topic, required this.subject, required this.priority, required this.status, required this.version, required this.bookingId, required this.bookingTitle, required this.createdAt, required this.updatedAt, required this.messageCount, this.lastMessage, this.messages});
  factory SupportCase.fromJson(Map<String, dynamic> json) => SupportCase(
    id: json['id'] as String,
    reference: json['reference'] as String,
    topic: json['topic'] as String,
    subject: json['subject'] as String,
    priority: json['priority'] as String,
    status: json['status'] as String,
    version: json['version'] as int,
    bookingId: json['bookingId'] as String?,
    bookingTitle: json['bookingTitle'] as String?,
    createdAt: json['createdAt'] as String,
    updatedAt: json['updatedAt'] as String,
    messageCount: json['messageCount'] as int,
    lastMessage: json['lastMessage'] == null ? null : SupportPreview.fromJson(json['lastMessage'] as Map<String, dynamic>),
    messages: json['messages'] == null ? null : (json['messages'] as List).map((entry) => SupportMessage.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  /// [topic] as a [SupportTopic], or null when this client does not know the value.
  SupportTopic? get topicValue => SupportTopic.tryParse(topic);
  Map<String, dynamic> toJson() => {
    'id': id,
    'reference': reference,
    'topic': topic,
    'subject': subject,
    'priority': priority,
    'status': status,
    'version': version,
    'bookingId': bookingId,
    'bookingTitle': bookingTitle,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
    'messageCount': messageCount,
    if (lastMessage != null) 'lastMessage': lastMessage?.toJson(),
    if (messages != null) 'messages': messages?.map((e) => e.toJson()).toList(),
  };
}

class SupportCaseList {
  final List<SupportCase> items;
  const SupportCaseList({required this.items});
  factory SupportCaseList.fromJson(Map<String, dynamic> json) => SupportCaseList(
    items: (json['items'] as List).map((entry) => SupportCase.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'items': items.map((e) => e.toJson()).toList(),
  };
}

class OpenSupportCase {
  final String? topic;
  final String subject;
  final String message;
  final String? bookingId;
  final String? priority;
  const OpenSupportCase({this.topic, required this.subject, required this.message, this.bookingId, this.priority});
  factory OpenSupportCase.fromJson(Map<String, dynamic> json) => OpenSupportCase(
    topic: json['topic'] == null ? null : json['topic'] as String,
    subject: json['subject'] as String,
    message: json['message'] as String,
    bookingId: json['bookingId'] as String?,
    priority: json['priority'] == null ? null : json['priority'] as String,
  );
  /// [topic] as a [SupportTopic], or null when this client does not know the value.
  SupportTopic? get topicValue => SupportTopic.tryParse(topic);
  Map<String, dynamic> toJson() => {
    if (topic != null) 'topic': topic,
    'subject': subject,
    'message': message,
    if (bookingId != null) 'bookingId': bookingId,
    if (priority != null) 'priority': priority,
  };
}

class SupportReply {
  final String message;
  const SupportReply({required this.message});
  factory SupportReply.fromJson(Map<String, dynamic> json) => SupportReply(
    message: json['message'] as String,
  );
  Map<String, dynamic> toJson() => {
    'message': message,
  };
}

class AssistantTurn {
  final String role;
  final String text;
  const AssistantTurn({required this.role, required this.text});
  factory AssistantTurn.fromJson(Map<String, dynamic> json) => AssistantTurn(
    role: json['role'] as String,
    text: json['text'] as String,
  );
  Map<String, dynamic> toJson() => {
    'role': role,
    'text': text,
  };
}

class AssistantRequest {
  /// 1 to 20 turns, starting and ending with the traveler.
  final List<AssistantTurn> messages;
  const AssistantRequest({required this.messages});
  factory AssistantRequest.fromJson(Map<String, dynamic> json) => AssistantRequest(
    messages: (json['messages'] as List).map((entry) => AssistantTurn.fromJson(entry as Map<String, dynamic>)).toList(),
  );
  Map<String, dynamic> toJson() => {
    'messages': messages.map((e) => e.toJson()).toList(),
  };
}

class AssistantReply {
  final String text;
  final String topic;
  final bool suggestCase;
  final String provider;
  const AssistantReply({required this.text, required this.topic, required this.suggestCase, required this.provider});
  factory AssistantReply.fromJson(Map<String, dynamic> json) => AssistantReply(
    text: json['text'] as String,
    topic: json['topic'] as String,
    suggestCase: json['suggestCase'] as bool,
    provider: json['provider'] as String,
  );
  /// [topic] as a [SupportTopic], or null when this client does not know the value.
  SupportTopic? get topicValue => SupportTopic.tryParse(topic);
  Map<String, dynamic> toJson() => {
    'text': text,
    'topic': topic,
    'suggestCase': suggestCase,
    'provider': provider,
  };
}

typedef Transport = Future<Map<String, dynamic>> Function(String method, String path, Map<String, dynamic>? body, Map<String, String> headers);
class DjlClient {
  final Transport transport;
  const DjlClient(this.transport);
  Future<PasskeyChallenge> passkeyChallenge(PasskeyChallengeRequest body) async => PasskeyChallenge.fromJson(await transport('POST', '/v1/session/challenge', body.toJson(), const {}));
  Future<Empty> enrollPasskey(PasskeyEnrollment body) async => Empty.fromJson(await transport('POST', '/v1/session/enroll', body.toJson(), const {}));
  Future<Session> signIn(Login body) async => Session.fromJson(await transport('POST', '/v1/session', body.toJson(), const {}));
  Future<SessionInfo> currentSession() async => SessionInfo.fromJson(await transport('GET', '/v1/session', null, const {}));
  Future<Empty> signOut() async => Empty.fromJson(await transport('DELETE', '/v1/session', null, const {}));
  Future<Session> createTraveler(TravelerCredentials body) async => Session.fromJson(await transport('POST', '/v1/travelers', body.toJson(), const {}));
  Future<FactorState> authenticatorStatus() async => FactorState.fromJson(await transport('GET', '/v1/account/authenticator', null, const {}));
  Future<FactorState> changeAuthenticator(FactorChange body) async => FactorState.fromJson(await transport('POST', '/v1/account/authenticator', body.toJson(), const {}));
  Future<Session> signInWithPassword(TravelerCredentials body) async => Session.fromJson(await transport('POST', '/v1/session/password', body.toJson(), const {}));
  Future<Account> account() async => Account.fromJson(await transport('GET', '/v1/account', null, const {}));
  Future<Account> saveAccount(Account body) async => Account.fromJson(await transport('PUT', '/v1/account', body.toJson(), const {}));
  Future<Empty> stepUp(Assertion body) async => Empty.fromJson(await transport('POST', '/v1/session/step-up', body.toJson(), const {}));
  Future<OfferPage> hotels([Map<String,String> query = const {}]) async => OfferPage.fromJson(await transport('GET', Uri.parse('/v1/hotels').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<OfferPage> flights([Map<String,String> query = const {}]) async => OfferPage.fromJson(await transport('GET', Uri.parse('/v1/flights').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  /// Query must include pickup, pickupDate, pickupTime, dropoffDate, dropoffTime.
  Future<OfferPage> cars(Map<String,String> query) async => OfferPage.fromJson(await transport('GET', Uri.parse('/v1/cars').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<Offer> offer(String id, [Map<String,String> query = const {}]) async => Offer.fromJson(await transport('GET', Uri.parse('/v1/offers/${Uri.encodeComponent(id)}').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  /// Query must include pickup, pickupDate, dropoffDate, age, residence.
  Future<RentalRates> carRates(Map<String,String> query) async => RentalRates.fromJson(await transport('GET', Uri.parse('/v1/car-rates').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<RentalReservation> rentalQuote(RentalQuoteRequest body) async => RentalReservation.fromJson(await transport('POST', '/v1/rental-quotes', body.toJson(), const {}));
  Future<RentalReservation> reserveRental(ReserveRental body) async => RentalReservation.fromJson(await transport('POST', '/v1/rentals', body.toJson(), const {}));
  Future<RentalList> rentals() async => RentalList.fromJson(await transport('GET', '/v1/rentals', null, const {}));
  Future<RentalReservation> cancelRental(String id, Empty body) async => RentalReservation.fromJson(await transport('POST', '/v1/rentals/${Uri.encodeComponent(id)}/cancel', body.toJson(), const {}));
  Future<TravelCapabilities> travelCapabilities() async => TravelCapabilities.fromJson(await transport('GET', '/v1/capabilities', null, const {}));
  Future<PaymentConfig> paymentConfig() async => PaymentConfig.fromJson(await transport('GET', '/v1/payment-config', null, const {}));
  Future<Quote> quote(QuoteRequest body) async => Quote.fromJson(await transport('POST', '/v1/quotes', body.toJson(), const {}));
  Future<Trip> purchase(Purchase body, String idempotencyKey) async => Trip.fromJson(await transport('POST', '/v1/bookings', body.toJson(), {'Idempotency-Key': idempotencyKey}));
  Future<TripPage> trips([Map<String,String> query = const {}]) async => TripPage.fromJson(await transport('GET', Uri.parse('/v1/trips').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<Trip> trip(String id) async => Trip.fromJson(await transport('GET', '/v1/trips/${Uri.encodeComponent(id)}', null, const {}));
  Future<Trip> receipt(String id) async => Trip.fromJson(await transport('GET', '/v1/trips/${Uri.encodeComponent(id)}/receipt', null, const {}));
  Future<CancellationQuote> cancellationQuote(String id, Empty body) async => CancellationQuote.fromJson(await transport('POST', '/v1/trips/${Uri.encodeComponent(id)}/cancellation-quote', body.toJson(), const {}));
  Future<Trip> cancel(String id, Cancel body) async => Trip.fromJson(await transport('POST', '/v1/trips/${Uri.encodeComponent(id)}/cancel', body.toJson(), const {}));
  Future<StaffWorkspace> workspace() async => StaffWorkspace.fromJson(await transport('GET', '/v1/staff', null, const {}));
  Future<StaffItem> inviteStaff(StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/access', body.toJson(), const {}));
  Future<StaffPage> listAccess([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/access').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffPage> listCases([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/cases').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffItem> getCases(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/cases/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffItem> actCases(String id, StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/cases/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<StaffPage> listRisk([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/risk').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffItem> getRisk(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/risk/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffItem> actRisk(String id, StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/risk/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<StaffPage> listRefunds([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/refunds').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffItem> getRefunds(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/refunds/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffItem> actRefunds(String id, StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/refunds/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<StaffItem> getAccess(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/access/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffItem> actAccess(String id, StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/access/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<StaffPage> listAudit([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/audit').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffItem> getAudit(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/audit/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffPage> listSupport([Map<String,String> query = const {}]) async => StaffPage.fromJson(await transport('GET', Uri.parse('/v1/staff/support').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<StaffItem> getSupport(String id) async => StaffItem.fromJson(await transport('GET', '/v1/staff/support/${Uri.encodeComponent(id)}', null, const {}));
  Future<StaffItem> actSupport(String id, StaffCommand body) async => StaffItem.fromJson(await transport('POST', '/v1/staff/support/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<Health> health() async => Health.fromJson(await transport('GET', '/health', null, const {}));
  Future<Liveness> liveness() async => Liveness.fromJson(await transport('GET', '/livez', null, const {}));
  Future<Readiness> readiness() async => Readiness.fromJson(await transport('GET', '/readyz', null, const {}));
  Future<GuidePage> travelGuide([Map<String,String> query = const {}]) async => GuidePage.fromJson(await transport('GET', Uri.parse('/v1/discovery/guide').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<DiscoveryHome> discoveryHome([Map<String,String> query = const {}]) async => DiscoveryHome.fromJson(await transport('GET', Uri.parse('/v1/discovery/home').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<DestinationList> discoveryCollection(String id, [Map<String,String> query = const {}]) async => DestinationList.fromJson(await transport('GET', Uri.parse('/v1/discovery/collections/${Uri.encodeComponent(id)}').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<DriveList> weekendDrives([Map<String,String> query = const {}]) async => DriveList.fromJson(await transport('GET', Uri.parse('/v1/discovery/weekend-drives').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<OfferPage> flightDeals([Map<String,String> query = const {}]) async => OfferPage.fromJson(await transport('GET', Uri.parse('/v1/discovery/flight-deals').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<DestinationList> destinations([Map<String,String> query = const {}]) async => DestinationList.fromJson(await transport('GET', Uri.parse('/v1/destinations').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<DestinationList> popularDestinations([Map<String,String> query = const {}]) async => DestinationList.fromJson(await transport('GET', Uri.parse('/v1/destinations/popular').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<Destination> destination(String id, [Map<String,String> query = const {}]) async => Destination.fromJson(await transport('GET', Uri.parse('/v1/destinations/${Uri.encodeComponent(id)}').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<GuestSession> guestSession(Empty body) async => GuestSession.fromJson(await transport('POST', '/v1/guest-sessions', body.toJson(), const {}));
  Future<FavoriteList> favorites() async => FavoriteList.fromJson(await transport('GET', '/v1/favorites', null, const {}));
  Future<FavoriteList> saveFavorite(String domain, String type, String id, Empty body) async => FavoriteList.fromJson(await transport('PUT', '/v1/favorites/${Uri.encodeComponent(domain)}/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}', body.toJson(), const {}));
  Future<FavoriteList> deleteFavorite(String domain, String type, String id) async => FavoriteList.fromJson(await transport('DELETE', '/v1/favorites/${Uri.encodeComponent(domain)}/${Uri.encodeComponent(type)}/${Uri.encodeComponent(id)}', null, const {}));
  Future<FavoriteList> mergeFavorites(MergeFavorites body) async => FavoriteList.fromJson(await transport('POST', '/v1/favorites/merge', body.toJson(), const {}));
  Future<TravelerPreferences> preferences() async => TravelerPreferences.fromJson(await transport('GET', '/v1/preferences', null, const {}));
  Future<TravelerPreferences> updatePreferences(TravelerPreferences body) async => TravelerPreferences.fromJson(await transport('PUT', '/v1/preferences', body.toJson(), const {}));
  Future<HistoryEntryList> searchHistory() async => HistoryEntryList.fromJson(await transport('GET', '/v1/search-history', null, const {}));
  Future<HistoryEntryList> saveSearch(HistoryEntryRequest body) async => HistoryEntryList.fromJson(await transport('POST', '/v1/search-history', body.toJson(), const {}));
  Future<HistoryEntryList> clearSearches() async => HistoryEntryList.fromJson(await transport('DELETE', '/v1/search-history', null, const {}));
  Future<HistoryEntryList> deleteSearch(String id) async => HistoryEntryList.fromJson(await transport('DELETE', '/v1/search-history/${Uri.encodeComponent(id)}', null, const {}));
  Future<NotificationPage> notifications([Map<String,String> query = const {}]) async => NotificationPage.fromJson(await transport('GET', Uri.parse('/v1/notifications').replace(queryParameters: query.isEmpty ? null : query).toString(), null, const {}));
  Future<UnreadCount> unreadCount() async => UnreadCount.fromJson(await transport('GET', '/v1/notifications/unread-count', null, const {}));
  Future<UnreadCount> readNotification(String id, Empty body) async => UnreadCount.fromJson(await transport('PUT', '/v1/notifications/${Uri.encodeComponent(id)}/read', body.toJson(), const {}));
  Future<UnreadCount> readAllNotifications(Empty body) async => UnreadCount.fromJson(await transport('POST', '/v1/notifications/read-all', body.toJson(), const {}));
  Future<UnreadCount> dismissNotification(String id) async => UnreadCount.fromJson(await transport('DELETE', '/v1/notifications/${Uri.encodeComponent(id)}', null, const {}));
  Future<FareWatchList> fareWatches() async => FareWatchList.fromJson(await transport('GET', '/v1/fare-watches', null, const {}));
  Future<FareWatchList> watchFare(FareWatchRequest body) async => FareWatchList.fromJson(await transport('POST', '/v1/fare-watches', body.toJson(), const {}));
  Future<FareWatchList> unwatchFare(String id) async => FareWatchList.fromJson(await transport('DELETE', '/v1/fare-watches/${Uri.encodeComponent(id)}', null, const {}));
  Future<SupportCaseList> supportCases() async => SupportCaseList.fromJson(await transport('GET', '/v1/support/cases', null, const {}));
  Future<SupportCase> openSupportCase(OpenSupportCase body) async => SupportCase.fromJson(await transport('POST', '/v1/support/cases', body.toJson(), const {}));
  Future<SupportCase> supportCase(String id) async => SupportCase.fromJson(await transport('GET', '/v1/support/cases/${Uri.encodeComponent(id)}', null, const {}));
  Future<SupportCase> replySupportCase(String id, SupportReply body) async => SupportCase.fromJson(await transport('POST', '/v1/support/cases/${Uri.encodeComponent(id)}/messages', body.toJson(), const {}));
  Future<SupportCase> closeSupportCase(String id, Empty body) async => SupportCase.fromJson(await transport('POST', '/v1/support/cases/${Uri.encodeComponent(id)}/close', body.toJson(), const {}));
  Future<AssistantReply> supportAssistant(AssistantRequest body) async => AssistantReply.fromJson(await transport('POST', '/v1/support/assistant', body.toJson(), const {}));
}
