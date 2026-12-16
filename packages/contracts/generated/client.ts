// Generated from openapi.json by generate.py. Do not edit.

export const contractVersion = "1.5.0";

/** Product kind. Clients must tolerate kinds added in later minor versions and show a generic row for them. */
export type ProductKind = "hotel" | "flight" | "car";
export const productKindValues: readonly ProductKind[] = ["hotel", "flight", "car"];

export type TripStatus = "pending" | "held" | "declined" | "confirmed" | "ticketed" | "recovery_required" | "cancellation_pending" | "cancelled";
export const tripStatusValues: readonly TripStatus[] = ["pending", "held", "declined", "confirmed", "ticketed", "recovery_required", "cancellation_pending", "cancelled"];

export type SupplierStatus = "not_started" | "unknown" | "accepted" | "unavailable" | "cancelled";
export const supplierStatusValues: readonly SupplierStatus[] = ["not_started", "unknown", "accepted", "unavailable", "cancelled"];

export type PaymentStatus = "not_started" | "authorized" | "captured" | "voided" | "refunded" | "declined";
export const paymentStatusValues: readonly PaymentStatus[] = ["not_started", "authorized", "captured", "voided", "refunded", "declined"];

export type RiskStatus = "allow" | "hold" | "decline";
export const riskStatusValues: readonly RiskStatus[] = ["allow", "hold", "decline"];

export type Audience = "traveler" | "staff";
export const audienceValues: readonly Audience[] = ["traveler", "staff"];

export type PasskeyPurpose = "sign_in" | "step_up" | "enroll";
export const passkeyPurposeValues: readonly PasskeyPurpose[] = ["sign_in", "step_up", "enroll"];

export type VehicleClass = "economy" | "compact" | "midsize" | "fullsize" | "suv" | "premium" | "minivan";
export const vehicleClassValues: readonly VehicleClass[] = ["economy", "compact", "midsize", "fullsize", "suv", "premium", "minivan"];

export type Transmission = "automatic" | "manual";
export const transmissionValues: readonly Transmission[] = ["automatic", "manual"];

/** Driver age band. The default is 25_69. Under 21 is not offered and no date of birth is collected. */
export type DriverAgeBand = "21_24" | "25_69" | "70_plus";
export const driverAgeBandValues: readonly DriverAgeBand[] = ["21_24", "25_69", "70_plus"];

export type MileagePolicy = "unlimited" | "limited";
export const mileagePolicyValues: readonly MileagePolicy[] = ["unlimited", "limited"];

export type FuelPolicy = "full_to_full";
export const fuelPolicyValues: readonly FuelPolicy[] = ["full_to_full"];

export type RentalCounter = "in_terminal" | "shuttle";
export const rentalCounterValues: readonly RentalCounter[] = ["in_terminal", "shuttle"];

/** Synthetic rental company code. */
export type RentalSupplier = "maple_drive" | "northbound" | "harbour";
export const rentalSupplierValues: readonly RentalSupplier[] = ["maple_drive", "northbound", "harbour"];

/** Cancellation tier in force at an instant. free: cancelling costs nothing until deadlineAt. fee: the fixed hotel or flight cancellation fee applies until deadlineAt. late: the free window has ended and lateFeeMinor applies until deadlineAt (a car's pick-up). none: the trip cannot be cancelled now (nonrefundable, past the last deadline, or not in a serviceable state). */
export type CancellationTier = "free" | "fee" | "late" | "none";
export const cancellationTierValues: readonly CancellationTier[] = ["free", "fee", "late", "none"];

/** Passenger title as the airline requires it (v1.2.6). Duffel documents these five values. */
export type TravelerTitle = "mr" | "ms" | "mrs" | "miss" | "dr";
export const travelerTitleValues: readonly TravelerTitle[] = ["mr", "ms", "mrs", "miss", "dr"];

/** Passenger gender as the airline requires it (v1.2.6): m or f, the only values Duffel's order API documents. Label them for the traveler; never send another value. */
export type TravelerGender = "m" | "f";
export const travelerGenderValues: readonly TravelerGender[] = ["m", "f"];

/** A field TravelerRequirements.fields asks for on every Purchase.travelers entry (v1.2.6). Clients must tolerate a value they do not know: send the purchase without it and let the server name the field. */
export type TravelerDetailField = "title" | "givenName" | "familyName" | "gender" | "bornOn";
export const travelerDetailFieldValues: readonly TravelerDetailField[] = ["title", "givenName", "familyName", "gender", "bornOn"];

/** A Purchase contact field the supplier requires (v1.2.6). */
export type ContactDetailField = "contactEmail" | "contactPhone";
export const contactDetailFieldValues: readonly ContactDetailField[] = ["contactEmail", "contactPhone"];

/** Kind of supplier document (v1.2.6). e_ticket: an airline electronic ticket number. voucher: a hotel or rental voucher reference. Show an unknown type with a generic label. */
export type SupplierDocumentType = "e_ticket" | "voucher";
export const supplierDocumentTypeValues: readonly SupplierDocumentType[] = ["e_ticket", "voucher"];

/** How checkout takes a payment in this deployment (GET /v1/payment-config, v1.2.5). mock: the synthetic tok_mock_ choices. stripe: Stripe card entry with publishableKey; the web sends a ConfirmationToken id (ctoken_), the mobile app a PaymentMethod id (pm_). unavailable: no payment can be taken by this client now. Treat a value this client does not know as unavailable. */
export type CheckoutPaymentProvider = "mock" | "stripe" | "unavailable";
export const checkoutPaymentProviderValues: readonly CheckoutPaymentProvider[] = ["mock", "stripe", "unavailable"];

export type TravelProfile = "mock" | "sandbox" | "unavailable";
export const travelProfileValues: readonly TravelProfile[] = ["mock", "sandbox", "unavailable"];

export type SupportTopic = "receipt" | "cancellation" | "pending" | "refund" | "checkIn" | "carReturn" | "other";
export const supportTopicValues: readonly SupportTopic[] = ["receipt", "cancellation", "pending", "refund", "checkIn", "carReturn", "other"];

export interface Offer {
  id: string;
  kind: ProductKind;
  title: string;
  subtitle: string;
  currency: string;
  /** Amount due online in minor units. Separate property fees and car counter deposits are excluded from online authorization and capture. */
  totalMinor: number;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  baseMinor: number;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  taxMinor: number;
  /** Additional amount due at the property in minor units. */
  propertyFeeMinor: number;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  unitMinor: number;
  terms: string;
  capabilities: Array<string>;
  /** For hotels stayTotalMinor includes the online amount and separate property fee. Hotel fields include local checkIn/checkOut dates, nights, room and IANA timeZone. Flight segments pair departureLocal and arrivalLocal wall times with departureTimeZone and arrivalTimeZone, dayOffset, stops and elapsed durationMinutes. Present each airport in its own zone. Car details follow CarDetails: each counter in its own zone, the deposit held at the counter and never charged online. v1.2.2: every kind's offer responses carry cancellation (CancellationStatus), the tier in force at the request instant; a cancellation deadline that has passed is omitted. */
  details: Record<string, unknown>;
  scenario?: string;
  /** Sent on car offers: true when the rate has free cancellation. Every kind also signals this with the cancel capability. */
  refundable?: boolean;
}

export interface Quote {
  id: string;
  offerId: string;
  currency: string;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  totalMinor: number;
  /** Absolute UTC expiry. A purchase at or beyond the deadline requires a fresh quote. v1.2.2: never later than details.cancellation.deadlineAt (or the offer's cancellationDeadlineAt), so a quote cannot be bought after the cancellation tier it shows has ended; a fresh quote then shows the tier in force. */
  expiresAt: string;
  terms: string;
  /** v1.2.2: details.cancellation (CancellationStatus) is the cancellation tier in force when the quote was issued. Omitted when the supplier's terms cannot be read in time; then show the generic terms text, never a deadline of your own. */
  details?: QuoteDetails;
  /** v1.2.6: the traveler details this quote's supplier needs to book. Omitted when the supplier needs nothing beyond the optional passengerName and contactEmail; then show the usual checkout fields only. */
  travelerRequirements?: TravelerRequirements;
}

/** Server-computed facts about the quoted offer. Clients render them and compute no cancellation rules. */
export interface QuoteDetails {
  cancellation?: CancellationStatus;
}

export interface Trip {
  id: string;
  kind: ProductKind;
  title: string;
  status: TripStatus;
  /** SupplierStatus value. not_started until the order worker fulfils a pending trip (a few seconds after purchase); accepted whenever status is confirmed or ticketed. */
  supplierStatus: string;
  /** PaymentStatus value. authorized from the purchase response on when checkout authorized the exact total; not_started while an unknown authorization outcome awaits reconciliation and for held or declined purchases; captured once the trip is confirmed or ticketed. */
  paymentStatus: string;
  riskStatus: RiskStatus;
  currency: string;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  totalMinor: number;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  refundedMinor: number;
  version: number;
  terms: string;
  /** The booked offer's details plus capabilities, passengerName (owner only), refundStatus and cancellation (CancellationStatus, the tier in force now; omitted when supplier terms are unavailable). Car trips follow CarDetails with those additions. */
  details: Record<string, unknown>;
  /** v1.2.6, owner only (GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and the purchase and cancel responses; never on GET /v1/trips list rows): the supplier's own references, saved when the supplier confirmed the booking. Omitted until then and when the supplier sent none. Show them on the receipt with a copy action; never put them in a URL, a log or analytics. */
  supplierReferences?: SupplierReferences;
}

/** Supplier references for a booked trip (v1.2.6). Synthetic in mock mode. */
export interface SupplierReferences {
  /** The supplier's booking reference the traveler quotes to the supplier: the airline booking reference (record locator) for a flight, the property's confirmation code for a hotel, the rental company's confirmation for a car. Omitted when the supplier has not sent one. */
  confirmationCode?: string;
  /** Issued documents in the supplier's order: one e_ticket per ticketed passenger for a flight, a voucher for a stay or rental when the supplier issues one. Empty when none were issued. */
  documents: Array<SupplierDocument>;
}

export interface SupplierDocument {
  type: SupplierDocumentType;
  /** The document number: an airline ticket number (13 digits) or a voucher reference. */
  reference: string;
}

/** What the quote's supplier needs to book (v1.2.6), computed by the server from the supplier's documented order rules. Hotels never ask for a date of birth. Ask only for what is listed; the server refuses a purchase without it (INVALID_TRAVELER with error.field). */
export interface TravelerRequirements {
  /** How many Purchase.travelers entries the purchase must send, in the quote's passenger order. */
  travelers: number;
  /** Fields every Purchase.travelers entry must carry. givenName and familyName are always listed. */
  fields: Array<TravelerDetailField>;
  /** Purchase contact fields that become required (contactEmail, contactPhone). */
  contact: Array<ContactDetailField>;
  /** Sent when fields lists bornOn: the earliest date of birth accepted. */
  bornOnEarliest?: string;
  /** Sent when fields lists bornOn: the latest date of birth accepted (every passenger is an adult, 18 or older on the first travel date). */
  bornOnLatest?: string;
}

export interface CancellationQuote {
  id: string;
  tripId: string;
  currency: string;
  /** Fee withheld if this quote is accepted, in minor units: the tier's fee capped at the trip's remaining refundable balance (refunds already issued or pending are deducted first). */
  feeMinor: number;
  /** Refund to the original tender: the remaining refundable balance minus feeMinor. */
  refundMinor: number;
  /** Absolute UTC instant after which this quote can no longer be accepted (at most five minutes after it was issued, and never after deadlineAt). Cancelling at or after it returns QUOTE_EXPIRED. */
  expiresAt: string;
  /** Tier the fee comes from. The server sends only free, fee or late: past the last deadline the request is refused with CANCELLATION_DEADLINE. */
  tier: CancellationTier;
  /** End of the quoted tier (free deadline, car pickup, or hotel/flight deadline) as an absolute UTC instant. */
  deadlineAt: string;
  /** Refundable car rates only: the fee once the free window ends. */
  lateFeeMinor?: number;
}

export interface Session {
  token: string;
  alias: string;
  role: string;
  audience: Audience;
}

export interface Login {
  alias: string;
  audience: Audience;
  proof?: Assertion;
}

/** The server rebuilds and reprices the offer from these values and never trusts a client price. Dates are local calendar dates with no offset and are always required: a quote never falls back to sample dates. */
export interface QuoteRequest {
  offerId: string;
  /** Travelers (hotel guests or flight passengers). A car rental has one driver, so cars accept only 1. */
  quantity?: number;
  /** Required. Local start date: hotel check-in, flight departure or car pickup, not past and at most 550 days ahead. For a car it equals pickupDate when both are sent. */
  startDate: string;
  /** Local end date. Required for hotels (check-out) and cars (drop-off, unless dropoffDate is sent); a flight's return date, omitted for one way. For a car it equals dropoffDate when both are sent. */
  endDate?: string;
  /** Departure airport code. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination). */
  origin?: string;
  /** Arrival airport code. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination). */
  destination?: string;
  /** Requested cabin. Flights only. Other kinds accept a string of at most 120 characters and ignore it (the mobile hotel checkout sends the area as destination). */
  cabin?: string;
  /** Required for cars: the pickup counter code (YYZ, YVR, YYC, YUL, BZE, JFK, MIA, LHR). Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  pickup?: string;
  /** Drop-off counter code in the pickup's country. Omit to return to the pickup counter; a different counter adds the one-way fee. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  dropoff?: string;
  /** Pickup date in the pickup zone. startDate is still required and must equal it. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  pickupDate?: string;
  /** Required for cars: pickup time (HH:MM) in the pickup zone, within counter hours 07:00-23:00, otherwise OUTSIDE_COUNTER_HOURS. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  pickupTime?: string;
  /** Drop-off date in the drop-off zone. Stands in for endDate. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  dropoffDate?: string;
  /** Required for cars: drop-off time (HH:MM) in the drop-off zone, after pickup and within 30 started days. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  dropoffTime?: string;
  /** Driver age band; the default is 25_69. Anything else is DRIVER_AGE_UNSUPPORTED. Cars only. Other kinds accept a string of at most 120 characters and ignore it. */
  driverAge?: DriverAgeBand;
}

export interface Purchase {
  quoteId: string;
  /** The payment method reference a client SDK produced; never card data. It must match the deployment's GET /v1/payment-config provider: mock takes the tok_mock_ fixtures only, stripe takes a Stripe ConfirmationToken id (ctoken_, web Payment Element) or PaymentMethod id (pm_, mobile card field) only. Anything else is 400 INVALID_PAYMENT_TOKEN (v1.2.5). */
  paymentToken: string;
  /** Minor units. All v1 mock offers use USD or CAD, exponent 2. */
  acceptedTotalMinor: number;
  /** Lead traveler name. Optional for hotels and flights (2-90 characters when sent). Required for cars: the lead driver's name as written on their licence, 1-80 characters. No line breaks or hidden characters; otherwise INVALID_TRAVELER. */
  passengerName?: string;
  /** Optional booking contact email. Required when Quote.travelerRequirements.contact lists contactEmail. */
  contactEmail?: string;
  /** v1.2.6: booking contact phone in E.164 form (a plus sign, the country code and the number, digits only, as sent: clients remove spaces, dashes and brackets before sending). Required when Quote.travelerRequirements.contact lists contactPhone; otherwise optional and not stored. Anything else is INVALID_TRAVELER with field contactPhone. */
  contactPhone?: string;
  /** v1.2.6: one entry per passenger, in order, when Quote.travelerRequirements is present; exactly travelerRequirements.travelers entries (at most 9), each with every field it lists. Omit it for a quote without travelerRequirements (sending it then is INVALID_TRAVELER). A refused value names error.field travelers[<index>].<field>, for example travelers[0].bornOn. */
  travelers?: Array<PurchaseTraveler>;
}

/** One passenger or guest for the supplier (v1.2.6). Stored encrypted for the booking and removed once the supplier has the booking; never shown to staff or returned by the API. */
export interface PurchaseTraveler {
  title?: TravelerTitle;
  /** Given names as on the passport or ID, 1-60 characters after trimming, no line breaks or hidden characters. */
  givenName: string;
  /** Family name as on the passport or ID, same rule as givenName. */
  familyName: string;
  gender?: TravelerGender;
  /** Date of birth (YYYY-MM-DD), within TravelerRequirements.bornOnEarliest and bornOnLatest. */
  bornOn?: string;
}

export interface Cancel {
  quoteId: string;
}

export interface Empty {
}

export interface OfferPage {
  items: Array<Offer>;
  nextCursor: string | null;
}

export interface TripPage {
  items: Array<Trip>;
  nextCursor: string | null;
}

export interface TravelCapabilities {
  profile: TravelProfile;
  flights: boolean;
  stays: boolean;
  /** Bookable car catalog. Never substitutes sandbox counter rates. */
  cars: boolean;
  /** Local supplier pay-at-counter reservations only. No prepaid or guaranteed rates. */
  counterRentals: boolean;
}

export interface PaymentConfig {
  provider: CheckoutPaymentProvider;
  /** Sent with provider stripe only: the Stripe publishable key of this deployment's mode (pk_test_ in a sandbox, pk_live_ in live mode). Load Stripe.js or the Stripe mobile SDK with it. Not a secret. */
  publishableKey?: string;
}

export interface ApiErrorBody {
  /** Branch on code. PRICE_CHANGED, QUOTE_EXPIRED, SOLD_OUT and STALE_REQUEST require a refreshed offer or record. PAYMENT_DECLINED and PAYMENT_STEP_UP_REQUIRED require an explicit new payment decision. IDEMPOTENCY_CONFLICT rejects key reuse with a different purchase. RATE_LIMITED, TOO_MANY_ATTEMPTS and SERVICE_BUSY carry Retry-After, as do provider 429 and 503 responses that bring a hint. 4xx validation errors carry field when the server names the request field. Unauthorized objects receive a uniform unavailable response. x-error-codes lists every code a client may branch on; any other code is sent only with a 5xx status and means the service is unavailable. */
  error: Record<string, unknown>;
}

/** Offer.details for kind car. A trip's details carry the same fields plus capabilities, passengerName (the lead driver, owner only), refundStatus and cancellation (CancellationStatus). Online amounts (baseMinor, feeMinor with youngDriverFeeMinor and oneWayFeeMinor, taxMinor, the cancellation fees) are in the offer currency and make up totalMinor. Counter amounts (depositMinor, extraKmMinor) are in depositCurrency and are never charged online. */
export interface CarDetails {
  /** Pickup counter code. */
  pickup: string;
  /** Drop-off counter code. */
  dropoff: string;
  pickupLabel: string;
  dropoffLabel: string;
  /** Pickup wall time in pickupZone. */
  pickupLocal: string;
  /** Drop-off wall time in dropoffZone. */
  dropoffLocal: string;
  /** IANA zone of the pickup counter. */
  pickupZone: string;
  /** IANA zone of the drop-off counter. */
  dropoffZone: string;
  /** Pickup local date. */
  startDate: string;
  /** Drop-off local date. */
  endDate: string;
  /** Started 24-hour periods between the pickup and drop-off instants. */
  rentalDays: number;
  vehicleClass: VehicleClass;
  /** Example vehicle, for example "Kia Rio or similar". */
  vehicleName: string;
  seats: number;
  bags: number;
  doors: number;
  transmission: Transmission;
  fuelPolicy: FuelPolicy;
  airConditioning: boolean;
  mileage: MileagePolicy;
  /** Total included kilometres for a limited-mileage rate; null when unlimited. */
  includedKm: number | null;
  /** Charge per kilometre beyond includedKm, paid at the counter in depositCurrency (not the offer currency). Never part of totalMinor. */
  extraKmMinor: number;
  counter: RentalCounter;
  /** Rental company display name. */
  supplier: string;
  supplierCode: RentalSupplier;
  driverAgeBand: DriverAgeBand;
  /** Always 1. */
  drivers: number;
  /** Security deposit held at the counter in depositCurrency. Never part of totalMinor and never charged online. */
  depositMinor: number;
  /** Currency of every amount paid or held at the counter (depositMinor, extraKmMinor). It can differ from the offer currency: show counter amounts in depositCurrency, never in Offer.currency. */
  depositCurrency: string;
  /** Charged online in the offer currency as part of totalMinor (not at the counter): 2500 per rental day for band 21_24. */
  youngDriverFeeMinor: number;
  /** Charged online in the offer currency as part of totalMinor (not at the counter) when the drop-off counter differs from pickup. */
  oneWayFeeMinor: number;
  /** Daily rate times rental days. */
  baseMinor: number;
  taxMinor: number;
  /** youngDriverFeeMinor plus oneWayFeeMinor. totalMinor = baseMinor + feeMinor + taxMinor. */
  feeMinor: number;
  pickupInstructions: string;
  /** Refundable rates only: the fee charged when cancelling within 24 hours before pickup. */
  lateCancellationFeeMinor?: number;
  /** Refundable rates only: end of free cancellation, local wall time in cancellationTimeZone. Omitted from offers and quotes once it has passed (v1.2.2): never show a passed deadline as a promise. */
  cancellationDeadline?: string;
  /** Refundable rates only: IANA zone of cancellationDeadline (the pick-up zone). Show it as a place ("Toronto time"), never as the raw id. Omitted with cancellationDeadline. */
  cancellationTimeZone?: string;
  /** Refundable rates only: end of free cancellation as an absolute UTC instant (24 elapsed hours before pick-up). Omitted with cancellationDeadline once it has passed. */
  cancellationDeadlineAt?: string;
  /** v1.2.2, offer responses only (search results and offer detail): the cancellation tier in force at the request instant, computed by the server from the counter-local pick-up. Inside 24 hours of pick-up a refundable rate is tier late (feeMinor and lateFeeMinor 1500, deadlineAt the pick-up) and the free-cancellation fields above are omitted. Optional: render the generic terms when it is absent. */
  cancellation?: CancellationStatus;
}

/** The cancellation tier in force at an instant, computed by the server; clients render it and compute no rules. Trip.details.cancellation: the tier when the trip was read, sent on GET /v1/trips/{id}, GET /v1/trips/{id}/receipt and POST /v1/trips/{id}/cancel. v1.2.2 adds the same object, with the same rule, to offer details (Offer.details.cancellation on GET /v1/hotels, /v1/flights and /v1/cars results and GET /v1/offers/{id}) and to Quote.details.cancellation, computed for the request instant from the counter-local pick-up (cars) or the property or airline deadline (hotels, flights); on offers and quotes feeMinor is not capped (nothing is refunded yet) and a nonrefundable rate is tier none. Omitted when the supplier's terms cannot be read right now (a supplier error, or no answer within 1.5 seconds: the response is returned on time without it); then show the generic terms, never a passed deadline as a promise. Hide the cancel action for tier none. Once the free deadline has passed the tier is late or none: never show a 'Free cancellation until' step then. For tier late, show that cancelling now costs feeMinor until deadlineAt (the pick-up) instead of the past free-cancellation deadline. Request a cancellation quote before cancelling: only a quote binds the fee. A pending or held trip should not show the tier line until it is confirmed. */
export interface CancellationStatus {
  tier: CancellationTier;
  /** Fee if cancelled now; absent when tier is none. Capped at the trip's remaining refundable balance, so it equals what a cancellation quote at the same instant would charge. */
  feeMinor?: number;
  /** End of the current tier as an absolute UTC instant; absent when tier is none. */
  deadlineAt?: string;
  /** Refundable car rates only: the fee once the free window ends. Also sent with tier none. */
  lateFeeMinor?: number;
}

export interface Assertion {
  challengeId: string;
  credentialId: string;
  clientData: string;
  authenticatorData: string;
  signature: string;
  userHandle?: string;
}

export interface PasskeyChallengeRequest {
  purpose: PasskeyPurpose;
  alias?: string;
  recoveryCode?: string;
}

export interface PasskeyChallenge {
  id: string;
  challenge: string;
  rpId: string;
  credentialId?: string;
  userHandle?: string;
}

export interface PasskeyEnrollment {
  challengeId: string;
  credentialId: string;
  clientData: string;
  attestationObject: string;
}

export interface TravelerCredentials {
  email: string;
  /** 15 to 128 characters after NFKC normalization when creating an account. */
  password: string;
  code?: string;
}

export interface FactorChange {
  action: "begin" | "confirm" | "disable";
  password?: string;
  code?: string;
}

export interface FactorState {
  enabled: boolean;
  secret?: string;
}

export interface SessionInfo {
  alias: string;
  role: string;
  audience: Audience;
}

export interface Account {
  saved: boolean;
  name?: string;
  email?: string;
}

export interface RentalRate {
  supplier: string;
  vehicle: string;
  category: string;
  transmission: string;
  seats: number;
  currency: string;
  totalMinor: number;
  paymentType: "prepaid" | "postpaid" | "guarantee";
  rateKey?: string;
}

export interface RentalRates {
  items: Array<RentalRate>;
  testLocation: boolean;
}

export interface RentalQuoteRequest {
  rateKey: string;
}

export interface RentalDriver {
  givenName: string;
  familyName: string;
  bornOn: string;
  email: string;
  phone: string;
}

export interface ReserveRental {
  quoteId: string;
  acceptedTotalMinor: number;
  currency: string;
  driver: RentalDriver;
}

export interface RentalReservation {
  id: string;
  status: string;
  vehicle: string;
  supplier: string;
  location: string;
  pickupDate: string;
  dropoffDate: string;
  age: number;
  residence: string;
  totalMinor: number;
  currency: string;
  terms: Array<string>;
  freeCancellation: boolean;
  expiresAt: string;
  confirmation?: string;
  driverName?: string;
  confirmedAt?: string;
}

export interface RentalList {
  items: Array<RentalReservation>;
}

export interface StaffItem {
  id: string;
  title: string;
  status: string;
  version: number;
  /** Minimal record facts for the staff role. Case, risk and refund rows carry kind (a ProductKind value: label the row by product and show a generic label for an unknown kind). Car rows on cases, risk and refunds add pickup and dropoff (counter code, local date and 24-hour time and the counter's place-style zone, for example "YYZ · Mon, Jan 11, 2027 · 10:00 (Toronto time)"; v1.2.2, previously "YYZ 2027-01-11 10:00 local"), vehicleClass and supplier; never the driver's name, age band or contact. Support desk rows (v1.5) carry reference, topic, priority (normal or urgent), kind and booking (empty when the case names no booking), messageCount, lastAuthor, openedAt and updatedAt; the detail adds messages (author traveler, agent or system; body; time). Never the traveler's alias or contact. */
  fields: Record<string, unknown>;
  actions: Array<string>;
}

export interface StaffPage {
  items: Array<StaffItem>;
  nextCursor: string | null;
}

export interface StaffCommand {
  action: string;
  version: number;
  reason?: string;
  amountMinor?: number;
  currency?: string;
  target?: string;
  role?: string;
  decision?: string;
  message?: string;
}

export interface StaffWorkspace {
  counts: Record<string, unknown>;
}

export interface Health {
  status: "ok";
  mode: "synthetic" | "production";
}

export interface Liveness {
  status: "live";
  build?: string;
  checks: Record<string, unknown>;
  uptimeSeconds: number;
}

export interface Readiness {
  status: "ready" | "not_ready";
  build?: string;
  /** Component codes: config, database, migrations (ok, ahead, pending or unknown), provider_<name> (blocking) and advisory_<name> (reported only). */
  checks: Record<string, unknown>;
}

export interface GuideEntry {
  id: string;
  name: string;
  country: string;
  region: string;
  airport: string;
  idea: string;
  plan: string;
  photo: string;
  thumbnail: string;
  credit: string;
  source: string;
  license: string;
  terms: string;
  updated: string;
  nights: number;
  moods: Array<string>;
  gateway: boolean;
  bundled: boolean;
}

export interface GuidePage {
  revision: string;
  total: number;
  items: Array<GuideEntry>;
  nextCursor: string | null;
}

export interface DiscoveryImage {
  url: string;
  small: string;
  large: string;
  alt: string;
  credit: string;
}

export interface Destination {
  id: string;
  name: string;
  region: string;
  country: string;
  action: string;
  code: string;
  image: DiscoveryImage;
}

export interface DestinationList {
  items: Array<Destination>;
}

export interface DiscoveryRoute {
  origin: string;
  destination: string;
  city: string;
  image: DiscoveryImage;
}

export interface DiscoveryDrive {
  city: string;
  place: string;
  code: string;
  image: DiscoveryImage;
}

export interface DiscoveryWeekend {
  start: string;
  end: string;
}

export interface DiscoveryPlan {
  destinationId: string;
  start: string;
  end: string;
  guests: number;
}

export interface DiscoveryDefaults {
  origin: string;
  destination: string;
  flightDate: string;
  stayStart: string;
  stayEnd: string;
  pickup: string;
  guests: number;
  weekends: Array<DiscoveryWeekend>;
}

export interface DiscoveryHome {
  revision: string;
  destinations: Array<Destination>;
  routes: Array<DiscoveryRoute>;
  drives: Array<DiscoveryDrive>;
  plans: Array<DiscoveryPlan>;
  defaults: DiscoveryDefaults;
}

export interface DriveList {
  items: Array<DiscoveryDrive>;
}

export interface GuestSession {
  token: string;
  expiresAt: string;
}

export interface Favorite {
  domain: string;
  type: string;
  id: string;
}

export interface FavoriteList {
  items: Array<Favorite>;
}

export interface MergeFavorites {
  consent: boolean;
}

export interface TravelerPreferences {
  syncHistory: boolean;
}

export interface InboxItem {
  id: string;
  kind: string;
  title: string;
  detail: string;
  target: string;
  resourceId?: string;
  createdAt: string;
  read: boolean;
}

export interface NotificationPage {
  items: Array<InboxItem>;
  nextCursor: string | null;
  unreadCount: number;
}

export interface UnreadCount {
  unreadCount: number;
}

export interface HistoryEntryRequest {
  vertical: string;
  place: string;
  start: string;
  end?: string;
  startTime?: string;
  endTime?: string;
  party?: number;
}

export interface HistoryEntry {
  id: string;
  vertical: string;
  place: string;
  start: string;
  end?: string;
  startTime?: string;
  endTime?: string;
  party?: number;
}

export interface HistoryEntryList {
  items: Array<HistoryEntry>;
}

export interface FareWatchRequest {
  origin: string;
  destination: string;
  startDate: string;
  endDate?: string;
  cabin: string;
  guests: number;
}

export interface FareWatch {
  id: string;
  origin: string;
  destination: string;
  startDate: string;
  endDate?: string;
  cabin: string;
  guests: number;
}

export interface FareWatchList {
  items: Array<FareWatch>;
}

export interface SupportMessage {
  id: string;
  author: "traveler" | "agent" | "system";
  body: string;
  createdAt: string;
}

export interface SupportPreview {
  author: string;
  body: string;
}

export interface SupportCase {
  id: string;
  reference: string;
  topic: SupportTopic;
  subject: string;
  priority: "normal" | "urgent";
  status: "open" | "awaiting_traveler" | "resolved" | "closed";
  version: number;
  bookingId: string | null;
  bookingTitle: string | null;
  createdAt: string;
  updatedAt: string;
  messageCount: number;
  lastMessage?: SupportPreview;
  messages?: Array<SupportMessage>;
}

export interface SupportCaseList {
  items: Array<SupportCase>;
}

export interface OpenSupportCase {
  topic?: SupportTopic;
  subject: string;
  message: string;
  bookingId?: string | null;
  priority?: "normal" | "urgent";
}

export interface SupportReply {
  message: string;
}

export interface AssistantTurn {
  role: "user" | "assistant";
  text: string;
}

export interface AssistantRequest {
  /** 1 to 20 turns, starting and ending with the traveler. */
  messages: Array<AssistantTurn>;
}

export interface AssistantReply {
  text: string;
  topic: SupportTopic;
  suggestCase: boolean;
  provider: string;
}

export type Transport = (method: string, path: string, body?: unknown, headers?: Record<string,string>) => Promise<unknown>;
export class DjlClient {
  constructor(private readonly transport: Transport) {}
  passkeyChallenge(body: PasskeyChallengeRequest): Promise<PasskeyChallenge> { return this.transport('POST', `/v1/session/challenge`, body) as Promise<PasskeyChallenge>; }
  enrollPasskey(body: PasskeyEnrollment): Promise<Empty> { return this.transport('POST', `/v1/session/enroll`, body) as Promise<Empty>; }
  signIn(body: Login): Promise<Session> { return this.transport('POST', `/v1/session`, body) as Promise<Session>; }
  currentSession(): Promise<SessionInfo> { return this.transport('GET', `/v1/session`) as Promise<SessionInfo>; }
  signOut(): Promise<Empty> { return this.transport('DELETE', `/v1/session`) as Promise<Empty>; }
  createTraveler(body: TravelerCredentials): Promise<Session> { return this.transport('POST', `/v1/travelers`, body) as Promise<Session>; }
  authenticatorStatus(): Promise<FactorState> { return this.transport('GET', `/v1/account/authenticator`) as Promise<FactorState>; }
  changeAuthenticator(body: FactorChange): Promise<FactorState> { return this.transport('POST', `/v1/account/authenticator`, body) as Promise<FactorState>; }
  signInWithPassword(body: TravelerCredentials): Promise<Session> { return this.transport('POST', `/v1/session/password`, body) as Promise<Session>; }
  account(): Promise<Account> { return this.transport('GET', `/v1/account`) as Promise<Account>; }
  saveAccount(body: Account): Promise<Account> { return this.transport('PUT', `/v1/account`, body) as Promise<Account>; }
  stepUp(body: Assertion): Promise<Empty> { return this.transport('POST', `/v1/session/step-up`, body) as Promise<Empty>; }
  hotels(query: Record<string,string> = {}): Promise<OfferPage> { return this.transport('GET', `/v1/hotels` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<OfferPage>; }
  flights(query: Record<string,string> = {}): Promise<OfferPage> { return this.transport('GET', `/v1/flights` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<OfferPage>; }
  /** Query must include pickup, pickupDate, pickupTime, dropoffDate, dropoffTime. */
  cars(query: Record<string,string>): Promise<OfferPage> { return this.transport('GET', `/v1/cars` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<OfferPage>; }
  offer(id: string, query: Record<string,string> = {}): Promise<Offer> { return this.transport('GET', `/v1/offers/${encodeURIComponent(id)}` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<Offer>; }
  /** Query must include pickup, pickupDate, dropoffDate, age, residence. */
  carRates(query: Record<string,string>): Promise<RentalRates> { return this.transport('GET', `/v1/car-rates` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<RentalRates>; }
  rentalQuote(body: RentalQuoteRequest): Promise<RentalReservation> { return this.transport('POST', `/v1/rental-quotes`, body) as Promise<RentalReservation>; }
  reserveRental(body: ReserveRental): Promise<RentalReservation> { return this.transport('POST', `/v1/rentals`, body) as Promise<RentalReservation>; }
  rentals(): Promise<RentalList> { return this.transport('GET', `/v1/rentals`) as Promise<RentalList>; }
  cancelRental(id: string, body: Empty): Promise<RentalReservation> { return this.transport('POST', `/v1/rentals/${encodeURIComponent(id)}/cancel`, body) as Promise<RentalReservation>; }
  travelCapabilities(): Promise<TravelCapabilities> { return this.transport('GET', `/v1/capabilities`) as Promise<TravelCapabilities>; }
  paymentConfig(): Promise<PaymentConfig> { return this.transport('GET', `/v1/payment-config`) as Promise<PaymentConfig>; }
  quote(body: QuoteRequest): Promise<Quote> { return this.transport('POST', `/v1/quotes`, body) as Promise<Quote>; }
  purchase(body: Purchase, idempotencyKey: string): Promise<Trip> { return this.transport('POST', `/v1/bookings`, body, {'Idempotency-Key': idempotencyKey}) as Promise<Trip>; }
  trips(query: Record<string,string> = {}): Promise<TripPage> { return this.transport('GET', `/v1/trips` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<TripPage>; }
  trip(id: string): Promise<Trip> { return this.transport('GET', `/v1/trips/${encodeURIComponent(id)}`) as Promise<Trip>; }
  receipt(id: string): Promise<Trip> { return this.transport('GET', `/v1/trips/${encodeURIComponent(id)}/receipt`) as Promise<Trip>; }
  cancellationQuote(id: string, body: Empty): Promise<CancellationQuote> { return this.transport('POST', `/v1/trips/${encodeURIComponent(id)}/cancellation-quote`, body) as Promise<CancellationQuote>; }
  cancel(id: string, body: Cancel): Promise<Trip> { return this.transport('POST', `/v1/trips/${encodeURIComponent(id)}/cancel`, body) as Promise<Trip>; }
  workspace(): Promise<StaffWorkspace> { return this.transport('GET', `/v1/staff`) as Promise<StaffWorkspace>; }
  inviteStaff(body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/access`, body) as Promise<StaffItem>; }
  listAccess(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/access` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  listCases(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/cases` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  getCases(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/cases/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  actCases(id: string, body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/cases/${encodeURIComponent(id)}`, body) as Promise<StaffItem>; }
  listRisk(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/risk` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  getRisk(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/risk/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  actRisk(id: string, body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/risk/${encodeURIComponent(id)}`, body) as Promise<StaffItem>; }
  listRefunds(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/refunds` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  getRefunds(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/refunds/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  actRefunds(id: string, body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/refunds/${encodeURIComponent(id)}`, body) as Promise<StaffItem>; }
  getAccess(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/access/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  actAccess(id: string, body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/access/${encodeURIComponent(id)}`, body) as Promise<StaffItem>; }
  listAudit(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/audit` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  getAudit(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/audit/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  listSupport(query: Record<string,string> = {}): Promise<StaffPage> { return this.transport('GET', `/v1/staff/support` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<StaffPage>; }
  getSupport(id: string): Promise<StaffItem> { return this.transport('GET', `/v1/staff/support/${encodeURIComponent(id)}`) as Promise<StaffItem>; }
  actSupport(id: string, body: StaffCommand): Promise<StaffItem> { return this.transport('POST', `/v1/staff/support/${encodeURIComponent(id)}`, body) as Promise<StaffItem>; }
  health(): Promise<Health> { return this.transport('GET', `/health`) as Promise<Health>; }
  liveness(): Promise<Liveness> { return this.transport('GET', `/livez`) as Promise<Liveness>; }
  readiness(): Promise<Readiness> { return this.transport('GET', `/readyz`) as Promise<Readiness>; }
  travelGuide(query: Record<string,string> = {}): Promise<GuidePage> { return this.transport('GET', `/v1/discovery/guide` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<GuidePage>; }
  discoveryHome(query: Record<string,string> = {}): Promise<DiscoveryHome> { return this.transport('GET', `/v1/discovery/home` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<DiscoveryHome>; }
  discoveryCollection(id: string, query: Record<string,string> = {}): Promise<DestinationList> { return this.transport('GET', `/v1/discovery/collections/${encodeURIComponent(id)}` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<DestinationList>; }
  weekendDrives(query: Record<string,string> = {}): Promise<DriveList> { return this.transport('GET', `/v1/discovery/weekend-drives` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<DriveList>; }
  flightDeals(query: Record<string,string> = {}): Promise<OfferPage> { return this.transport('GET', `/v1/discovery/flight-deals` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<OfferPage>; }
  destinations(query: Record<string,string> = {}): Promise<DestinationList> { return this.transport('GET', `/v1/destinations` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<DestinationList>; }
  popularDestinations(query: Record<string,string> = {}): Promise<DestinationList> { return this.transport('GET', `/v1/destinations/popular` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<DestinationList>; }
  destination(id: string, query: Record<string,string> = {}): Promise<Destination> { return this.transport('GET', `/v1/destinations/${encodeURIComponent(id)}` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<Destination>; }
  guestSession(body: Empty): Promise<GuestSession> { return this.transport('POST', `/v1/guest-sessions`, body) as Promise<GuestSession>; }
  favorites(): Promise<FavoriteList> { return this.transport('GET', `/v1/favorites`) as Promise<FavoriteList>; }
  saveFavorite(domain: string, type: string, id: string, body: Empty): Promise<FavoriteList> { return this.transport('PUT', `/v1/favorites/${encodeURIComponent(domain)}/${encodeURIComponent(type)}/${encodeURIComponent(id)}`, body) as Promise<FavoriteList>; }
  deleteFavorite(domain: string, type: string, id: string): Promise<FavoriteList> { return this.transport('DELETE', `/v1/favorites/${encodeURIComponent(domain)}/${encodeURIComponent(type)}/${encodeURIComponent(id)}`) as Promise<FavoriteList>; }
  mergeFavorites(body: MergeFavorites): Promise<FavoriteList> { return this.transport('POST', `/v1/favorites/merge`, body) as Promise<FavoriteList>; }
  preferences(): Promise<TravelerPreferences> { return this.transport('GET', `/v1/preferences`) as Promise<TravelerPreferences>; }
  updatePreferences(body: TravelerPreferences): Promise<TravelerPreferences> { return this.transport('PUT', `/v1/preferences`, body) as Promise<TravelerPreferences>; }
  searchHistory(): Promise<HistoryEntryList> { return this.transport('GET', `/v1/search-history`) as Promise<HistoryEntryList>; }
  saveSearch(body: HistoryEntryRequest): Promise<HistoryEntryList> { return this.transport('POST', `/v1/search-history`, body) as Promise<HistoryEntryList>; }
  clearSearches(): Promise<HistoryEntryList> { return this.transport('DELETE', `/v1/search-history`) as Promise<HistoryEntryList>; }
  deleteSearch(id: string): Promise<HistoryEntryList> { return this.transport('DELETE', `/v1/search-history/${encodeURIComponent(id)}`) as Promise<HistoryEntryList>; }
  notifications(query: Record<string,string> = {}): Promise<NotificationPage> { return this.transport('GET', `/v1/notifications` + (Object.keys(query).length ? '?' + new URLSearchParams(query).toString() : '')) as Promise<NotificationPage>; }
  unreadCount(): Promise<UnreadCount> { return this.transport('GET', `/v1/notifications/unread-count`) as Promise<UnreadCount>; }
  readNotification(id: string, body: Empty): Promise<UnreadCount> { return this.transport('PUT', `/v1/notifications/${encodeURIComponent(id)}/read`, body) as Promise<UnreadCount>; }
  readAllNotifications(body: Empty): Promise<UnreadCount> { return this.transport('POST', `/v1/notifications/read-all`, body) as Promise<UnreadCount>; }
  dismissNotification(id: string): Promise<UnreadCount> { return this.transport('DELETE', `/v1/notifications/${encodeURIComponent(id)}`) as Promise<UnreadCount>; }
  fareWatches(): Promise<FareWatchList> { return this.transport('GET', `/v1/fare-watches`) as Promise<FareWatchList>; }
  watchFare(body: FareWatchRequest): Promise<FareWatchList> { return this.transport('POST', `/v1/fare-watches`, body) as Promise<FareWatchList>; }
  unwatchFare(id: string): Promise<FareWatchList> { return this.transport('DELETE', `/v1/fare-watches/${encodeURIComponent(id)}`) as Promise<FareWatchList>; }
  supportCases(): Promise<SupportCaseList> { return this.transport('GET', `/v1/support/cases`) as Promise<SupportCaseList>; }
  openSupportCase(body: OpenSupportCase): Promise<SupportCase> { return this.transport('POST', `/v1/support/cases`, body) as Promise<SupportCase>; }
  supportCase(id: string): Promise<SupportCase> { return this.transport('GET', `/v1/support/cases/${encodeURIComponent(id)}`) as Promise<SupportCase>; }
  replySupportCase(id: string, body: SupportReply): Promise<SupportCase> { return this.transport('POST', `/v1/support/cases/${encodeURIComponent(id)}/messages`, body) as Promise<SupportCase>; }
  closeSupportCase(id: string, body: Empty): Promise<SupportCase> { return this.transport('POST', `/v1/support/cases/${encodeURIComponent(id)}/close`, body) as Promise<SupportCase>; }
  supportAssistant(body: AssistantRequest): Promise<AssistantReply> { return this.transport('POST', `/v1/support/assistant`, body) as Promise<AssistantReply>; }
}
