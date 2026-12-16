import 'package:djl_travel/core/feedback.dart';
import 'package:djl_travel/core/travel_navigation.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/app_router.dart';
import '../../../../core/app_services.dart';
import '../../../../core/deadline_watch.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/travel_api.dart';
import '../../../../core/travel_format.dart' show zonedInstantTime;
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../core/validation/server_fields.dart';
import '../../../../core/traveler_session.dart';
import '../../../../shared/offer_kinds/offer_kind_view.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../../account/presentation/pages/sign_in_page.dart';
import '../../data/card_payments.dart';
import '../../data/checkout_repository.dart';
import '../widgets/checkout_document.dart';
import '../widgets/checkout_traveler_fields.dart';
import '../widgets/passenger_details.dart';

/// Test payment options for the mock payment provider. The token only selects
/// a simulated outcome; amounts and authorization stay on the server.
enum TestPayment {
  approved('Approved test payment', 'tok_mock_success'),
  decline('Declined test payment', 'tok_mock_decline'),
  verify('Test payment with verification', 'tok_mock_step_up');

  const TestPayment(this.label, this.token);
  final String label;
  final String token;
}

const _reselectCodes = {
  'sold_out',
  'offer_unavailable',
  'return_unavailable',
  'unavailable_return',
};

/// Shown above consent when a fresh quote replaces one the ended session took
/// with it: the earlier total and agreement no longer hold.
const quoteRenewedMessage =
    'Your session ended, so your earlier quote no longer holds. This is a '
    'fresh quote: check the total and agree again before you pay.';

/// Refusals that leave no payable quote: the expired state, with "Request
/// fresh quote" (mobile.md 6.10).
const _staleQuoteCodes = {
  'quote_expired',
  'offer_expired',
  'expired',
  'price_changed',
  'changed_price',
  'reprice',
};

/// Checkout's page body (mobile.md 5): `inPage()` in the tests scopes to it,
/// leaving out the price stub.
const checkoutPageBodyKey = ValueKey('page-body');

/// The traveler details' lead line when no one is signed in, the sign-in
/// form's own lead (mobile.md 6.2).
const checkoutSignInLead =
    'Sign in to book, see your trips and manage cancellations.';

/// What checkout shows, in the order the page decides it (mobile.md 6.10).
enum CheckoutStage {
  /// A kind this build cannot show: the notice, nothing to pay.
  unsupported,

  /// The invitation block in the traveler-details slot; no quote yet.
  signedOut,

  /// IDEMPOTENCY_CONFLICT or QUOTE_USED: the server's sentence, "Check My
  /// Trips" and "Back to results".
  conflict,

  /// A purchase whose outcome is unknown: "Retry same purchase".
  recovery,

  /// The quote, the form, the payment group, consent and Pay.
  quoted,

  /// The final quote is being requested.
  requesting,

  /// The offer or its dates were refused: the kind's way back.
  refused,

  /// The quote expired or its price changed: "Request fresh quote".
  expired,

  /// The quote request failed: its sentence and "Request fresh quote".
  failed,

  /// No quote and nothing to say (signed in again elsewhere).
  idle,
}

class CheckoutPage extends StatefulWidget {
  const CheckoutPage({
    required this.session,
    required this.repository,
    required this.offer,
    this.showDemoProfiles = false,
    this.cardPayments,
    super.key,
  });
  final TravelerSession session;
  final CheckoutRepository repository;
  final Offer offer;
  final bool showDemoProfiles;

  /// Card entry (contract v1.2.5). Null keeps the mock payment options with
  /// no request made.
  final CardPayments? cardPayments;

  @override
  State<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends State<CheckoutPage> {
  late final OfferKindView? _view = offerKindView(widget.offer.kind);
  late final _details = TravelerDetailsController(
    optional: true,
    nameRule: _view?.travelerName ?? TravelerNameRule.traveler,
  );
  final _retry = RetryGate();

  /// What this page's purchase is issued for ([checkoutOfferKey]).
  late final String? _offerKey = checkoutOfferKey(widget.offer);

  /// The stored purchase this page recovers: only one whose quote was
  /// issued for the offer opened here (PM decision 132 (5)), or, for a
  /// purchase stored before its offer was recorded, the one sent with the
  /// quote this page holds. Another offer's stored purchase is left to My
  /// Trips' pending panel: this page quotes its own offer as normal.
  SubmittedPurchase? _recoverable(TravelerSession session) {
    final pending = session.pendingPurchase;
    if (pending == null) return null;
    final offer = pending.offer;
    if (offer != null) return offer == _offerKey ? pending : null;
    final quote = _quote;
    return quote != null && quote.id == pending.purchase.quoteId
        ? pending
        : null;
  }

  /// The payment group, scrolled into view after a decline.
  final _paymentKey = GlobalKey(debugLabel: 'checkout-payment');

  /// Whether content has scrolled under the navigation bar (its hairline).
  final _scrolled = ValueNotifier(false);

  /// Server field names (Error.error.field) and the checkout input each
  /// belongs to.
  late final Map<String, ValidatedField> _serverInputs = ServerFields.map({
    ServerFields.travelerName: _details.nameField,
    ServerFields.contactEmail: _details.emailField,
  });

  /// Whether [problem] names the trip dates, which checkout cannot change:
  /// the traveler goes back to search for a fresh offer instead.
  static bool _namesTripDates(Object problem) =>
      problem is TravelFailure &&
      (ServerFields.pickupDate.contains(problem.field) ||
          ServerFields.dropoffDate.contains(problem.field));

  /// The traveler details the quote's supplier needs (contract v1.2.6),
  /// or null when it needs only the usual name and email. Kept while a
  /// fresh quote asks for the same details, so nothing entered is lost.
  PassengerDetailsController? _passengerDetails;

  PassengerDetailsController? _passengersFor(TravelerRequirements? needs) {
    if (needs == null) return null;
    final current = _passengerDetails;
    if (current != null &&
        PassengerDetailsController.shapeOf(current.requirements) ==
            PassengerDetailsController.shapeOf(needs)) {
      return current;
    }
    final replaced = PassengerDetailsController(needs);
    if (current != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => current.dispose());
    }
    return _passengerDetails = replaced;
  }

  /// The details this page asks for: the quote's requirements, or, while a
  /// stored purchase is corrected without its quote, what it sent.
  PassengerDetailsController? get _passengers {
    final sent = _correctingPending
        ? (_purchased?.submitted ?? _recoverable(widget.session))?.purchase
        : null;
    return _passengersFor(
      _quote?.travelerRequirements ??
          (sent == null ? null : requirementsOfPurchase(sent)),
    );
  }

  /// Validates the form the page shows: the supplier's details, or the
  /// usual name and email.
  bool _validateTraveler() => _passengers?.validate() ?? _details.validate();

  PricedQuote? _priced;
  Quote? get _quote => _priced?.quote;
  Account? _saved;
  TestPayment? _payment = TestPayment.approved;
  bool _accepted = false;

  /// How this deployment takes a payment: mock unless [CheckoutPage.
  /// cardPayments] reads otherwise; null while it is being read.
  PaymentMode? _mode = PaymentMode.mock;

  /// Stripe mode: the card field holds a complete card.
  bool _cardComplete = false;

  bool get _stripe => _mode == PaymentMode.stripe;

  /// A payment can be sent: a test option chosen (mock), a complete card
  /// (Stripe). Never while the mode is read or unavailable.
  bool get _paymentReady => switch (_mode) {
    PaymentMode.mock => _payment != null,
    PaymentMode.stripe => _cardComplete,
    PaymentMode.unavailable || null => false,
  };

  /// A request is running ("Checking payment", "Checking purchase"). Kept
  /// in a notifier so the price details sheet follows it: while a payment
  /// is checked its stub shows the busy "Checking payment" and offers no
  /// live Pay (PM decision 129 (13)).
  final _busy = ValueNotifier<bool>(false);
  bool get _working => _busy.value;
  set _working(bool value) => _busy.value = value;
  bool _verify = false;
  bool _needAnotherOffer = false;
  bool _showPurchaseRecovery = false;

  /// A priced quote was lost when the server ended the session; the next
  /// fresh quote says so ([quoteRenewedMessage]).
  bool _lostQuote = false;
  bool _quoteRenewed = false;

  /// A purchase request is in flight. Back is held until it answers (PM
  /// decision 20): leaving then would drop the receipt of a payment that may
  /// succeed, and a checkout opened again could pay a second time.
  bool _paying = false;

  /// A same-key retry was refused on a traveler field and the key was kept
  /// (PM decision 23): the recovery screen shows the name and email sent, to
  /// correct and retry with the same key.
  bool _correctingPending = false;

  /// The purchase was answered 409 IDEMPOTENCY_CONFLICT or QUOTE_USED (PM
  /// decision 24): the key or its quote already belongs to a booking. The
  /// page ends there, like the web: the message, "Check My Trips" and "Back
  /// to results", with no quote, Pay or retry, so it never mints a new key
  /// and pays for this offer again. The stored key itself is released (PM
  /// decision 29), so the account can start a checkout for another offer.
  ///
  /// Bound to the account that sent the purchase: another account signing
  /// in on this page starts clean, and the same account signing in again
  /// finds the terminal state again.
  ({String owner, String message})? _conflictFor;

  bool get _conflict =>
      _conflictFor != null && _conflictFor!.owner == widget.session.alias;
  String? _error;

  /// The code behind [_error], which places it: under the payment choice
  /// (declined, step-up), as the expired quote, or as a notice.
  String? _errorCode;

  /// The quote's cancellation tier whose deadline passed while checkout was
  /// open. Shown as ended until a fresh quote brings the current tier.
  CancellationStatus? _endedTier;

  /// A watched instant reached while a payment was being checked. If that
  /// payment did not go through (and is not being recovered), the quote it
  /// used is expired once the answer arrives.
  DateTime? _reachedWhileWorking;

  /// The session generation this checkout last saw. When the session ends
  /// (expiry or sign-out), everything entered or quoted for that account is
  /// cleared; the page stays open and shows sign-in (PM decision 15).
  late int _generation;

  bool _current(int generation) =>
      mounted && widget.session.generation == generation;

  /// Whether no one was signed in at [_generation]: the page showed the
  /// sign-in invitation.
  late bool _signedOut;

  /// The sign-in sheet raised over this page, while it is open.
  bool _signInOpen = false;
  Route<Object?>? _signInRoute;

  /// The price details sheet, while it is open.
  Route<Object?>? _priceRoute;

  /// The purchase that went through, and the stage checkout showed while it
  /// was checked (PM decision 106). The page stays frozen in that
  /// purchase-complete state, its form, scroll and the stub's "Checking
  /// payment" as they were, while the receipt route covers it: nothing on
  /// the outgoing page clears or recomputes on screen, so a just-purchased
  /// quote never offers "Request fresh quote". The quote and the form are
  /// cleared when the covered page is disposed.
  ({CheckoutStage stage, SubmittedPurchase submitted})? _purchased;

  @override
  void initState() {
    super.initState();
    _generation = widget.session.generation;
    _signedOut = widget.session.alias == null;
    widget.session.addListener(_sessionChanged);
    if (widget.cardPayments != null) {
      _mode = null;
      unawaited(_readPaymentMode());
    }
    if (_view != null &&
        widget.session.alias != null &&
        _recoverable(widget.session) == null) {
      unawaited(_quoteOffer());
    }
  }

  @override
  void dispose() {
    // A purchased checkout lets go of its quote and form only now, once the
    // receipt has covered it (PM decision 106).
    if (_purchased != null) {
      _priced = null;
      _accepted = false;
      _details.clear();
      _passengerDetails?.clear();
    }
    widget.session.removeListener(_sessionChanged);
    _details.dispose();
    _passengerDetails?.dispose();
    _retry.dispose();
    _busy.dispose();
    _scrolled.dispose();
    super.dispose();
  }

  void _sessionChanged() {
    final session = widget.session;
    // A purchased checkout stays as it was while the receipt covers it.
    if (session.generation == _generation || !mounted || _purchased != null) {
      return;
    }
    _generation = session.generation;
    final wasSignedOut = _signedOut;
    _signedOut = session.alias == null;
    if (session.alias != null) {
      // A new session starts clean: a failure reported for the ended one
      // (such as the 401 that ended it, which arrives after the clear below)
      // never shows beside "Retry same purchase" once signed in again. A
      // purchase conflict (PM decision 24) stays with the account that sent
      // it (see [_conflictFor]): another account starts from its own stored
      // purchase or a fresh quote.
      if (_error != null) {
        setState(() {
          _error = null;
          _errorCode = null;
        });
      }
      // Signed in some other way while the sheet is up: it has done its job,
      // and closing it requests the quote (see [_openSignIn]).
      if (_signInOpen) {
        _afterFrame(() => _close(_signInRoute));
      } else if (wasSignedOut && _recoverable(session) == null) {
        // A session opened while this page showed sign-in with no sheet up:
        // the quote is requested again in place (PM decision 81).
        unawaited(_quoteOffer());
      }
      return;
    }
    _close(_priceRoute);
    _retry.release();
    if (session.ended && _priced != null) _lostQuote = true;
    setState(() {
      _quoteRenewed = false;
      _working = false;
      _paying = false;
      _payment = TestPayment.approved;
      _cardComplete = false;
      _needAnotherOffer = false;
      _priced = null;
      _saved = null;
      _accepted = false;
      _verify = false;
      _endedTier = null;
      _error = null;
      _errorCode = null;
      _showPurchaseRecovery = false;
      _correctingPending = false;
      _reachedWhileWorking = null;
      _details.clear();
      _passengerDetails?.clear();
    });
    // The server ended the session: the sign-in sheet rises over the page,
    // which keeps the quote's face (mobile.md 6.3). Signing out on purpose
    // leaves the invitation alone.
    if (session.ended) {
      _afterFrame(() {
        final current = ModalRoute.of(context)?.isCurrent ?? true;
        if (widget.session.alias == null && current) unawaited(_openSignIn());
      });
    }
  }

  Future<void> _readPaymentMode() async {
    PaymentMode mode;
    try {
      mode = await widget.cardPayments!.mode();
    } on Object {
      mode = PaymentMode.unavailable;
    }
    if (mounted) setState(() => _mode = mode);
  }

  /// Sends [submitted]. In Stripe mode a 3-D Secure step-up is completed in
  /// the app with the PaymentIntent client secret (handleNextAction) and the
  /// same purchase is sent again under the same key and PaymentMethod, which
  /// books the intent the traveler verified (contract v1.2.5). Stripe-mode
  /// refusals read as card sentences, never the test payment ones.
  Future<Trip> _submit(
    TravelerSession session,
    SubmittedPurchase submitted,
  ) async {
    final cards = widget.cardPayments;
    if (!_stripe || cards == null) return session.submit(submitted);
    final generation = session.generation;
    try {
      try {
        return await session.submit(submitted);
      } on TravelFailure catch (problem) {
        final secret = problem.clientSecret;
        if (problem.code != 'payment_step_up_required' || secret == null) {
          rethrow;
        }
        if (!_current(generation)) throw const TravelFailure('unauthorized');
        final verified = await cards.completeStepUp(secret);
        if (!_current(generation)) throw const TravelFailure('unauthorized');
        if (!verified) {
          throw const TravelFailure(
            'payment_declined',
            status: 402,
            detail: CardPaymentCopy.stepUpRefused,
          );
        }
        return await session.submit(submitted);
      }
    } on TravelFailure catch (problem) {
      if (problem.detail != null) rethrow;
      final detail = switch (problem.code) {
        'payment_declined' => CardPaymentCopy.declined,
        'payment_step_up_required' => CardPaymentCopy.stepUpRefused,
        _ => null,
      };
      if (detail == null) rethrow;
      throw TravelFailure(
        problem.code == 'payment_step_up_required'
            ? 'payment_declined'
            : problem.code,
        status: problem.status,
        detail: detail,
      );
    }
  }

  void _afterFrame(VoidCallback action) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) action();
      });

  /// Closes [route] (a sheet this page opened) if it is still up.
  void _close(Route<Object?>? route) {
    if (route == null || !route.isActive) return;
    final navigator = route.navigator;
    if (navigator == null) return;
    if (route.isCurrent) {
      navigator.pop();
    } else {
      navigator.removeRoute(route);
    }
  }

  /// Closes the sheet [sheet] belongs to while it is the top route; false
  /// (and nothing closed) once it is already closing or covered.
  bool _closeSheet(BuildContext sheet) {
    final route = ModalRoute.of(sheet);
    if (route == null || !route.isCurrent) return false;
    Navigator.of(sheet).pop();
    return true;
  }

  /// The sign-in sheet over checkout: the one sign-in sheet of the app
  /// ([SignInRoute], mobile.md 6.2 and 6.3, PM decision 81), in [mode]. The
  /// quote is requested in place once the sheet has closed with a session
  /// open, unless a purchase of that account is still being recovered.
  Future<void> _openSignIn({AuthMode mode = AuthMode.signIn}) async {
    if (_signInOpen) return;
    final session = widget.session;
    setState(() => _signInOpen = true);
    final sheet = SignInRoute(mode: mode);
    final route =
        AppRouter.onGenerateRoute(
              RouteSettings(name: sheet.path, arguments: sheet),
            )!
            as Route<bool>;
    _signInRoute = route;
    await travelNavigator(context).push(route);
    if (identical(_signInRoute, route)) _signInRoute = null;
    if (!mounted) return;
    setState(() => _signInOpen = false);
    // Signed in from the sheet, or some other way while it was up (which
    // closed it): either way a session opened while this page showed
    // sign-in, so the quote is requested again (PM decision 81).
    if (session.alias != null && _recoverable(session) == null) {
      unawaited(_quoteOffer());
    }
  }

  Future<void> _quoteOffer() async {
    // The terminal conflict state (PM decision 24) never quotes this offer
    // again on this page.
    if (_working || _view == null || _retry.waiting || _conflict) return;
    final generation = widget.session.generation;
    _retry.release();
    setState(() {
      _working = true;
      _error = null;
      _errorCode = null;
      _priced = null;
      _accepted = false;
      _verify = false;
      _needAnotherOffer = false;
      _quoteRenewed = false;
    });
    try {
      final priced = await widget.repository.quote(widget.offer);
      if (!_current(generation)) return;
      final renewed = _lostQuote;
      _lostQuote = false;
      setState(() {
        _priced = priced;
        _endedTier = null;
        _quoteRenewed = renewed;
      });
      if (renewed) _announceOnIOS(quoteRenewedMessage);
      unawaited(_loadSaved());
    } on Object catch (problem) {
      if (_current(generation)) {
        _retry.holdFor(problem);
        setState(() {
          _error = errorMessage(problem);
          _errorCode = problem is TravelFailure ? problem.code : null;
          _needAnotherOffer =
              (problem is TravelFailure &&
                  _reselectCodes.contains(problem.code)) ||
              _namesTripDates(problem);
        });
      }
    } finally {
      if (_current(generation)) setState(() => _working = false);
    }
  }

  /// A watched instant of the open quote has passed while checkout was open:
  /// its expiry, or the end of its cancellation tier (the server bounds the
  /// expiry at that deadline). The quote is then expired, as if the server
  /// had refused it, and payment needs a fresh quote. A payment already in
  /// flight is left to the server, and the quote is expired after its answer
  /// unless it was accepted or is being recovered.
  void _onDeadline(DateTime reached) {
    final priced = _priced;
    if (priced == null) return;
    if (_working) {
      _reachedWhileWorking = reached;
      return;
    }
    if (_recoverable(widget.session) != null || !_endsBy(priced, reached)) {
      return;
    }
    final tier = priced.cancellation;
    final message = TravelFailure.messageForCode('quote_expired');
    // Nothing to pay on in the price details either.
    _close(_priceRoute);
    setState(() {
      _endedTier = hasEnded(tier, reached) ? tier : null;
      _priced = null;
      _accepted = false;
      _verify = false;
      _error = message;
      _errorCode = 'quote_expired';
    });
    // The quote expired in place (mobile.md 4.7 and 6.10): the warning
    // haptic, and VoiceOver hears the alert that replaced the focused Pay.
    unawaited(TravelFeedback.heavyImpact());
    _announceOnIOS(message);
  }

  static bool _endsBy(PricedQuote priced, DateTime reached) =>
      !stillAhead(priced.quote.expiresAt, reached) ||
      hasEnded(priced.cancellation, reached);

  Future<void> _loadSaved() async {
    final generation = widget.session.generation;
    final quote = _quote;
    try {
      final saved = await widget.repository.savedDetails();
      if (_current(generation) && identical(quote, _quote)) {
        setState(() => _saved = saved);
      }
    } on Object {
      // Saved details only prefill the form; checkout works without them.
    }
  }

  bool get _repriced =>
      _quote?.totalMinor != widget.offer.totalMinor ||
      _quote?.currency != widget.offer.currency ||
      _quote?.terms != widget.offer.terms;

  Future<void> _purchase({bool verified = false}) async {
    final session = widget.session;
    final generation = session.generation;
    final owner = session.alias;
    if (owner == null || session.changing) return;
    final quote = _quote;
    // Another offer's stored purchase is not this page's to retry: a new
    // purchase is started, which the session refuses until that one is
    // checked on My Trips (PM decision 132 (5)).
    final pending = _recoverable(session);
    if (_working || _retry.waiting || _conflict) return;
    if (pending == null) {
      if (quote == null || !_accepted || !_paymentReady) return;
      if (!_validateTraveler()) return;
    } else if (_correctingPending && !_validateTraveler()) {
      return;
    }
    // Stripe mode: the card field's card becomes a PaymentMethod inside the
    // SDK; only its id is sent.
    String? cardToken;
    if (pending == null && _stripe) {
      setState(() {
        _working = true;
        _error = null;
        _errorCode = null;
      });
      try {
        cardToken = await widget.cardPayments!.createPaymentMethod();
      } on Object catch (problem) {
        if (_current(generation)) {
          setState(() {
            _working = false;
            _error = problem is CardEntryFailure
                ? problem.message
                : CardPaymentCopy.unreadable;
            _errorCode = 'card_entry';
          });
        }
        return;
      }
      if (!_current(generation)) return;
    }
    final passengers = _passengers;
    final SubmittedPurchase submitted;
    if (pending == null) {
      submitted = SubmittedPurchase.start(
        Purchase(
          quoteId: quote!.id,
          paymentToken:
              cardToken ??
              (verified ? 'tok_mock_step_up_complete' : _payment!.token),
          acceptedTotalMinor: quote.totalMinor,
          passengerName: passengers == null ? _details.nameValue : null,
          contactEmail: passengers?.emailValue ?? _details.emailValue,
          contactPhone: passengers?.phoneValue,
          travelers: passengers?.travelers,
        ),
        offer: _offerKey,
      );
    } else if (_correctingPending) {
      // The same key and the same quote, total and payment; only the
      // corrected traveler fields change. A booking the key already made is
      // never paid twice: the server replays it or refuses the new fields.
      final sent = pending.purchase;
      submitted = SubmittedPurchase(
        pending.key,
        Purchase(
          quoteId: sent.quoteId,
          paymentToken: sent.paymentToken,
          acceptedTotalMinor: sent.acceptedTotalMinor,
          passengerName: passengers == null ? _details.nameValue : null,
          contactEmail: passengers?.emailValue ?? _details.emailValue,
          contactPhone: passengers?.phoneValue,
          travelers: passengers?.travelers,
        ),
        offer: pending.offer,
      );
    } else {
      submitted = pending;
    }

    setState(() {
      _working = true;
      _paying = true;
      _error = null;
      _errorCode = null;
    });
    final paying = _stage(session);
    try {
      final trip = await _submit(session, submitted);
      if (!mounted || session.generation != generation) return;
      // Frozen as it is, "Checking payment" included, until the receipt has
      // covered the page (PM decision 106): the session no longer holds the
      // purchase, so the stage and its purchase are kept here.
      _purchased = (stage: paying, submitted: submitted);
      // The success haptic (mobile.md 4.7), then the receipt takes the place
      // of every checkout route (PM decision 20): Back from it returns to the
      // offer details, never to a live checkout that could pay again.
      unawaited(TravelFeedback.mediumImpact());
      unawaited(AppNavigator.showReceipt(context, trip));
    } on TravelFailure catch (problem) {
      if (!_current(generation)) {
        // A definitive conflict for an expired session is still terminal
        // for its original owner. Never attach it to another account.
        if (mounted &&
            purchaseConflictCodes.contains(problem.code) &&
            ((session.alias == null && session.ended) ||
                (session.alias == owner &&
                    session.pendingPurchase == null &&
                    _quote == null))) {
          setState(
            () => _conflictFor = (owner: owner, message: problem.message),
          );
        }
        return;
      }
      _retry.holdFor(problem);
      // A same-key retry refused on a traveler field keeps its key (PM
      // decision 23): the fields sent are shown again to correct.
      final correcting =
          pending != null &&
          session.pendingPurchase?.key == submitted.key &&
          refusesTravelerField(problem);
      if (correcting) {
        _details.name.text = submitted.purchase.passengerName ?? '';
        _details.email.text = submitted.purchase.contactEmail ?? '';
        _details.errors.clear();
        passengers?.restore(submitted.purchase);
      }
      final conflict = purchaseConflictCodes.contains(problem.code);
      // A refused name or email shows under its input instead of the page.
      final mapped =
          !conflict &&
          (session.pendingPurchase == null || correcting) &&
          (passengers != null
              ? passengers.errors.showServer(problem, passengers.serverInputs)
              : _details.errors.showServer(problem, _serverInputs));
      final declined = problem.code == 'payment_declined';
      setState(() {
        if (conflict) {
          _conflictFor = (owner: owner, message: problem.message);
          _priced = null;
          _accepted = false;
          _verify = false;
          _error = problem.message;
          _errorCode = problem.code;
          _correctingPending = false;
          _showPurchaseRecovery = false;
          _details.errors.clear();
          passengers?.errors.clear();
          return;
        }
        _correctingPending = correcting;
        _error = mapped ? null : problem.message;
        _errorCode = mapped ? null : problem.code;
        if (_namesTripDates(problem)) {
          _priced = null;
          _accepted = false;
          _needAnotherOffer = true;
        }
        _showPurchaseRecovery = _recoverable(session) != null;
        _verify = !_stripe && problem.code == 'payment_step_up_required';
        // A decline clears the payment choice, the name, the email and the
        // consent together (PM decisions 61 (9) and 125 (1)): the traveler
        // chooses and accepts again before the next attempt.
        if (declined) {
          _payment = null;
          _accepted = false;
          _details.clear();
          passengers?.clear();
        }
        if (const [
          'quote_expired',
          'price_changed',
          'quote_used',
          'unavailable',
        ].contains(problem.code)) {
          _priced = null;
          _accepted = false;
        }
      });
      // A refusal that leaves no payable quote closes a price details sheet
      // opened during the check, as a watched expiry does: nothing to pay
      // on in it either.
      if (_priced == null) _close(_priceRoute);
      if (declined) {
        // The payment group comes into view with the decline at its top
        // and no choice made (mobile.md 6.10), with the warning haptic.
        unawaited(TravelFeedback.heavyImpact());
        _afterFrame(_showPaymentGroup);
      }
      // A quote the server refuses as expired or repriced takes the focused
      // Pay away as a watched expiry does (mobile.md 4.7 and 6.10, PM
      // decision 129 (13)): the warning haptic, and VoiceOver hears the
      // alert that replaced it. Android's live region reads it.
      final stale = !mapped && _staleQuoteCodes.contains(problem.code);
      if (stale) unawaited(TravelFeedback.heavyImpact());
      // The decline, the conflict and the stale quote all take the focused
      // Pay away; iOS does not read live regions, so VoiceOver is told the
      // message.
      if (declined || conflict || stale) {
        _announceOnIOS(problem.message);
      }
    } on Object catch (problem) {
      if (_current(generation)) {
        _retry.holdFor(problem);
        setState(() {
          _error = errorMessage(problem);
          _errorCode = null;
          _showPurchaseRecovery = _recoverable(session) != null;
        });
      }
    } finally {
      if (_current(generation)) {
        setState(() {
          // A purchase that went through keeps its busy stub (PM decision
          // 106); Back is no longer held.
          if (_purchased == null) _working = false;
          _paying = false;
        });
        if (_reachedWhileWorking case final DateTime reached
            when _purchased == null) {
          _reachedWhileWorking = null;
          _onDeadline(reached);
        }
      }
    }
  }

  void _showPaymentGroup() {
    final group = _paymentKey.currentContext;
    if (group == null) return;
    unawaited(
      Scrollable.ensureVisible(
        group,
        alignment: .1,
        duration: DjlMotion.of(context, DjlMotion.state),
        curve: DjlMotion.ease,
      ),
    );
  }

  void _announceOnIOS(String message) {
    if (Theme.of(context).platform != TargetPlatform.iOS) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final showing = _error ?? (_quoteRenewed ? quoteRenewedMessage : null);
      if (!mounted ||
          showing != message ||
          !MediaQuery.supportsAnnounceOf(context)) {
        return;
      }
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          message,
          Directionality.of(context),
        ),
      );
    });
  }

  CheckoutStage _stage(TravelerSession session) {
    if (_purchased case (:final stage, submitted: _)) return stage;
    if (_view == null) return CheckoutStage.unsupported;
    if (session.alias == null) return CheckoutStage.signedOut;
    if (_conflict) return CheckoutStage.conflict;
    if (_recoverable(session) != null &&
        (_showPurchaseRecovery || _quote == null)) {
      return CheckoutStage.recovery;
    }
    if (_quote != null) return CheckoutStage.quoted;
    if (_working) return CheckoutStage.requesting;
    if (_needAnotherOffer) return CheckoutStage.refused;
    if (_staleQuoteCodes.contains(_errorCode)) return CheckoutStage.expired;
    if (_error != null) return CheckoutStage.failed;
    return CheckoutStage.idle;
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return PopScope(
      // Back (the navigation bar, Android's system and predictive Back, the
      // iOS edge swipe) waits while a payment is checked; the receipt or the
      // recovery follows.
      canPop: !_paying,
      child: Scaffold(
        backgroundColor: DjlColor.desk,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ValueListenableBuilder(
              valueListenable: _scrolled,
              builder: (context, scrolled, _) => DjlNavBar(
                title: trCopy(context, 'Checkout'),
                hairline: scrolled,
              ),
            ),
            Expanded(
              // Wakes when the open quote expires or its cancellation tier
              // ends, so a checkout left open never offers payment on a
              // passed promise.
              child: DeadlineWatch(
                clock: clockIn(context),
                instants: [
                  _quote?.expiresAt,
                  _priced?.cancellation?.deadlineAt,
                ],
                onReached: _onDeadline,
                builder: (context) => ListenableBuilder(
                  listenable: Listenable.merge([session, _retry]),
                  builder: (context, _) => _page(context, session),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _page(BuildContext context, TravelerSession session) {
    final stage = _stage(session);
    final face = OfferFace.of(widget.offer, _view?.kind);
    final content = _content(context, session, stage, face);
    final stub = _stub(context, stage, face);
    // The end of the page clears the home indicator and the Android
    // gesture inset, also when the stub sits in the page as its last item
    // (mobile.md 5 PriceStub, 7.3): Pay never lies under the handle.
    final end = SizedBox(
      height: MediaQuery.paddingOf(context).bottom + DjlSpace.xxl,
    );
    if (stub == null) return _scroll(context, content, end);
    // The layout moves the stub into the page from 150% text and while the
    // keyboard is open (it reads the view's inset, which the Scaffold hides
    // from its body), and keeps the page's elements through that move, so a
    // focused field keeps its focus, its text and the scroll (mobile.md
    // 6.10, 7.3).
    return PriceStubLayout(
      stub: stub,
      builder: (context, footer) => _scroll(
        context,
        content,
        PriceStub.unpinned(context)
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [footer, end],
              )
            : footer,
      ),
    );
  }

  /// The page column: documents at 16 pt from the edges, text at 20, at most
  /// 640 wide (720 on large screens) and centred (mobile.md 3.6). It sorts
  /// before the price stub, so consent is read before Pay.
  Widget _scroll(BuildContext context, List<Widget> content, Widget footer) {
    final wide = MediaQuery.sizeOf(context).width >= 840;
    return Semantics(
      container: true,
      explicitChildNodes: true,
      sortKey: const OrdinalSortKey(0),
      // The bar's hairline shows once content is under it: on a scroll, and
      // when the page's size changes under a kept offset.
      child: NotificationListener<Notification>(
        onNotification: (note) {
          final metrics = switch (note) {
            ScrollUpdateNotification(depth: 0, :final metrics) => metrics,
            ScrollMetricsNotification(depth: 0, :final metrics) => metrics,
            _ => null,
          };
          if (metrics != null) _scrolled.value = metrics.pixels > 0;
          return false;
        },
        child: SafeArea(
          top: false,
          bottom: false,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.document,
              DjlSpace.xxs,
              DjlSpace.document,
              0,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 720 : 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Column(
                      key: checkoutPageBodyKey,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: content,
                    ),
                    footer,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Text-level content sits 4 pt further in than the documents, so its
  /// left edge meets the documents' text (mobile.md 4.3).
  static Widget _inset(Widget child, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: DjlSpace.xxs),
    child: child,
  );

  String get _travelerHeading => _passengers != null
      ? 'Passenger details'
      : _view?.travelerName == TravelerNameRule.leadDriver
      ? 'Lead driver'
      : 'Traveler details';

  /// The traveler inputs: the supplier's details when the quote asks for
  /// them (contract v1.2.6), otherwise the usual name and email.
  Widget _travelerFields() {
    final passengers = _passengers;
    if (passengers != null) {
      return PassengerDetailsFields(
        controller: passengers,
        flight: widget.offer.kind == 'flight',
        readOnly: _working,
        scrollPadding: _fieldScrollPadding,
      );
    }
    return CheckoutTravelerFields(
      controller: _details,
      readOnly: _working,
      scrollPadding: _fieldScrollPadding,
    );
  }

  void _useSaved() {
    _details.fill(_saved!);
    _passengers?.fill(_saved!);
  }

  /// Room for the floating stub under a focused field (mobile.md 7.3).
  EdgeInsets get _fieldScrollPadding => const EdgeInsets.fromLTRB(
    20,
    20,
    20,
    PriceStub.height * 2 + DjlSpace.xxl,
  );

  List<Widget> _content(
    BuildContext context,
    TravelerSession session,
    CheckoutStage stage,
    OfferFace face,
  ) {
    final view = _view;
    final route = view == null ? null : _route(context, view, face);
    switch (stage) {
      case CheckoutStage.unsupported:
        return [
          quoteFace(face),
          const SizedBox(height: DjlSpace.md),
          const UnsupportedKindNotice(unsupportedKindMessage),
        ];
      case CheckoutStage.signedOut:
        return [
          quoteFace(face, route: route),
          const SizedBox(height: DjlSpace.xxl),
          // The reason the session ended, once the sheet that says it is
          // closed (mobile.md 6.3).
          if (session.ended && !_signInOpen) ...[
            const InlineNotice(
              TravelerSession.endedMessage,
              tone: DjlTone.neutral,
            ),
            const SizedBox(height: DjlSpace.sm),
          ],
          InvitationBlock(
            lead: checkoutSignInLead,
            onSignIn: () => unawaited(_openSignIn()),
            onCreateAccount: () =>
                unawaited(_openSignIn(mode: AuthMode.create)),
          ),
        ];
      case CheckoutStage.conflict:
        return [
          _document(
            context,
            face,
            route,
            state: QuoteState.conflict,
            message:
                _conflictFor?.message ??
                TravelFailure.messageForCode('idempotency_conflict'),
          ),
          const SizedBox(height: DjlSpace.lg),
          DjlPill(
            'Check My Trips',
            large: true,
            expand: true,
            onPressed: () => AppNavigator.openMyTrips(context),
          ),
          const SizedBox(height: DjlSpace.xs),
          DjlPill(
            'Back to results',
            tone: PillTone.outline,
            large: true,
            expand: true,
            onPressed: () => AppNavigator.backToResults(context),
          ),
        ];
      case CheckoutStage.recovery:
        final pending = _purchased?.submitted ?? _recoverable(session)!;
        final quote = _quote;
        return [
          _document(
            context,
            face,
            route,
            state: QuoteState.pending,
            message:
                'Payment confirmation is pending. Retry to check the same purchase.',
            detail: _correctingPending
                ? 'Correct the traveler details, then retry the same purchase.'
                : _error,
            // The Retry-After wait sits under the stub's held "Retry same
            // purchase" (mobile.md 6.10).
            statusChildren: [
              if (quote?.id == pending.purchase.quoteId) ...[
                const SizedBox(height: DjlSpace.xs),
                LedgerRow(
                  'Accepted online total',
                  money(pending.purchase.acceptedTotalMinor, quote!.currency),
                ),
              ],
            ],
          ),
          if (_correctingPending) ...[
            const SizedBox(height: DjlSpace.xl),
            if (_error != null) ...[
              InlineNotice(_error!),
              const SizedBox(height: DjlSpace.md),
            ],
            _inset(
              CheckoutSectionHead(
                _travelerHeading,
                fieldLabel: DjlType.of(context).label,
              ),
            ),
            const SizedBox(height: 10),
            _inset(_travelerFields()),
          ],
          if (_working) const _LiveStatus('Checking purchase'),
        ];
      case CheckoutStage.quoted:
        return _quoted(context, view!, face, route);
      case CheckoutStage.requesting:
        return [_document(context, face, route, state: QuoteState.requesting)];
      case CheckoutStage.refused:
        return [
          _document(
            context,
            face,
            route,
            state: QuoteState.unavailable,
            message: _error,
          ),
        ];
      case CheckoutStage.expired:
        // The tier that ended with the quote reads as ended until the fresh
        // quote brings the current one. A Retry-After wait sits under the
        // stub's held "Request fresh quote" (mobile.md 6.10).
        final ended = _endedTier == null
            ? null
            : view!.cancellationSummary(
                widget.offer.details,
                _endedTier,
                widget.offer.currency,
                nowIn(context),
                refundable: widget.offer.capabilities.contains('cancel'),
              );
        return [
          _document(
            context,
            face,
            route,
            state: QuoteState.expired,
            message: _error,
            tier: ended == null ? null : tierBlock(ended),
          ),
        ];
      case CheckoutStage.failed:
        // The request failed, not the offer (mobile.md 6.15): in the money
        // area, a lost connection is a Warning notice with the wifi-off
        // glyph and any other failure an Error notice, each with its mapped
        // sentence; "Request fresh quote" on the stub is the retry, with
        // the Retry-After wait under it (mobile.md 6.10).
        final offline = _errorCode == 'offline';
        return [
          quoteFace(
            face,
            key: const ValueKey('quote-document'),
            route: route,
            footer: [
              const SizedBox(height: DjlSpace.md),
              InlineNotice(
                _error!,
                key: const ValueKey('quote-failure'),
                tone: offline ? DjlTone.warning : DjlTone.error,
                icon: offline ? TravelIcons.offline : null,
              ),
            ],
          ),
        ];
      case CheckoutStage.idle:
        return [quoteFace(face, route: route)];
    }
  }

  /// What and when: the dated routes of a stay or flight, or a rental's own
  /// pick-up and drop-off lines with what is paid at the counter.
  Widget? _route(BuildContext context, OfferKindView view, OfferFace face) {
    final routes = faceRoutes(context, face);
    if (routes != null) return routes;
    final sections = view.checkoutSections(context, widget.offer);
    if (sections.isEmpty) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: sections,
    );
  }

  Widget _document(
    BuildContext context,
    OfferFace face,
    Widget? route, {
    required QuoteState state,
    String? total,
    String? message,
    String? detail,
    List<Widget> rows = const [],
    String? expires,
    Widget? tier,
    Widget? terms,
    List<Widget> statusChildren = const [],
  }) => LayoutBuilder(
    // The stay's small photo stays only while every word of the title fits
    // beside it (facePhoto, PM decision 75).
    builder: (context, constraints) => QuoteDocument(
      key: const ValueKey('quote-document'),
      title: face.title,
      subtitle: face.subtitle.isEmpty ? null : face.subtitle,
      photo: facePhoto(context, face, constraints.maxWidth),
      route: route,
      zoneNote: face.zoneNote,
      state: state,
      total: total,
      message: message,
      detail: detail,
      rows: rows,
      expires: expires,
      tier: tier,
      terms: terms,
      statusChildren: statusChildren,
    ),
  );

  /// The pay-now, pay-at-property and stay-total rows of a stay with a fee
  /// collected at the property, above the double rule (mobile.md 6.10).
  List<Widget> _propertyRows(OfferKindView view, Quote quote) {
    final fee = view.hasPayAtProperty ? widget.offer.propertyFeeMinor : 0;
    if (fee <= 0) return const [];
    return [
      LedgerRow('Pay now', money(quote.totalMinor, quote.currency)),
      LedgerRow(
        'Pay at property',
        money(fee, quote.currency),
        tone: DjlTone.warning,
      ),
      LedgerRow(
        'Stay total',
        money(quote.totalMinor + fee, quote.currency),
        strong: true,
      ),
    ];
  }

  /// The quote's tier at the screen's clock, worded by the kind (PM
  /// decision 9: the summary follows the quote, never the offer read when
  /// the page opened).
  CancellationSummary? _tier(
    BuildContext context,
    OfferKindView view,
    Quote quote,
  ) => view.cancellationSummary(
    widget.offer.details,
    _priced?.cancellation,
    quote.currency,
    nowIn(context),
    refundable: widget.offer.capabilities.contains('cancel'),
  );

  List<Widget> _quoted(
    BuildContext context,
    OfferKindView view,
    OfferFace face,
    Widget? route,
  ) {
    final t = DjlType.of(context);
    final quote = _quote!;
    final total = money(quote.totalMinor, quote.currency);
    final tier = _tier(context, view, quote);
    // While the quote's tier says free cancellation is over (late or none),
    // or once its deadline has passed, the tier alone explains the fee and
    // the generic terms would read as a promise. A quote without a tier
    // shows its terms alone.
    final showTerms = !hidesGenericTerms(
      _priced?.cancellation,
      now: nowIn(context),
    );
    final terms = showTerms
        ? KeptText(
            trCopy(context, quote.terms),
            style: t.caption,
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          )
        : null;
    final paymentNotice = switch (_errorCode) {
      'payment_declined' ||
      'card_entry' when _error != null => InlineNotice(_error!),
      'payment_step_up_required' when _error != null => InlineNotice(
        _error!,
        tone: DjlTone.neutral,
      ),
      _ => null,
    };
    final notice = paymentNotice != null
        ? null
        : _error ?? (_quoteRenewed ? quoteRenewedMessage : null);
    return [
      _document(
        context,
        face,
        route,
        state: _repriced ? QuoteState.repriced : QuoteState.quoted,
        total: total,
        message: _repriced
            ? 'New quote. The previous total was ${money(widget.offer.totalMinor, widget.offer.currency)}.'
            : null,
        rows: _propertyRows(view, quote),
        expires: zonedInstantTime(
          quote.expiresAt,
          detailsZone(widget.offer.details),
        ),
        tier: tier == null ? null : tierBlock(tier),
        terms: terms,
      ),
      const SizedBox(height: DjlSpace.xxl),
      _inset(
        key: const ValueKey('traveler-heading'),
        CheckoutSectionHead(
          _travelerHeading,
          fieldLabel: t.label,
          action: (_saved?.saved ?? false) ? 'Use saved details' : null,
          onAction: _working ? null : _useSaved,
        ),
      ),
      const SizedBox(height: 10),
      _inset(key: const ValueKey('traveler-fields'), _travelerFields()),
      const SizedBox(height: DjlSpace.xxl),
      if (_mode != PaymentMode.mock)
        Column(
          key: _paymentKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: _cardPaymentGroup(t, paymentNotice),
        )
      else
        Column(
          key: _paymentKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _inset(
              CheckoutSectionHead(
                'Test payment',
                // The payment choices' labels ([ChoiceGroup] rows, 16 pt).
                fieldLabel: t.geist(16, 500, height: 1.3),
              ),
            ),
            const SizedBox(height: DjlSpace.xxs),
            // The group says its own name to screen readers.
            _inset(
              ExcludeSemantics(
                child: Text(
                  trCopy(context, 'Mock payment method'),
                  style: t.caption,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (paymentNotice != null) ...[
              paymentNotice,
              const SizedBox(height: DjlSpace.xs),
            ],
            ChoiceGroup<TestPayment>(
              label: 'Mock payment method',
              options: [
                for (final option in TestPayment.values)
                  ChoiceOption(option, option.label),
              ],
              value: _payment,
              onChanged: _working
                  ? null
                  : (value) => setState(() {
                      _payment = value;
                      _verify = false;
                      // Only the previous method's instructions are obsolete.
                      // Keep unrelated quote, retry and field errors intact.
                      if (_errorCode == 'payment_step_up_required' ||
                          _errorCode == 'payment_declined') {
                        _errorCode = null;
                        _error = null;
                      }
                    }),
            ),
          ],
        ),
      const SizedBox(height: 14),
      // A refusal's sentence sits above consent; its Retry-After wait sits
      // under the stub's held Pay (mobile.md 6.10).
      if (notice != null) ...[
        InlineNotice(notice, key: const ValueKey('checkout-notice')),
        const SizedBox(height: 14),
      ],
      DjlDocument(
        key: const ValueKey('consent-card'),
        radius: DjlRadius.inner,
        padding: const EdgeInsetsDirectional.fromSTEB(4, 4, 14, 4),
        child: ConsentRow(
          tileKey: const ValueKey('checkout-consent'),
          text: 'I accept the total of $total and the booking terms.',
          emphasis: total,
          value: _accepted,
          onChanged: _working
              ? null
              : (value) => setState(() => _accepted = value),
        ),
      ),
      if (_working) const _LiveStatus('Checking payment'),
    ];
  }

  /// The payment group outside mock mode (contract v1.2.5): Stripe's card
  /// field under the section head, a notice when no payment can be taken,
  /// or a caption while the mode is read.
  List<Widget> _cardPaymentGroup(DjlType t, Widget? paymentNotice) {
    final cards = widget.cardPayments;
    final generation = widget.session.generation;
    return [
      _inset(
        CheckoutSectionHead(
          CardPaymentCopy.heading,
          fieldLabel: t.geist(16, 500, height: 1.3),
        ),
      ),
      const SizedBox(height: 10),
      if (paymentNotice != null) ...[
        paymentNotice,
        const SizedBox(height: DjlSpace.xs),
      ],
      switch (_mode) {
        PaymentMode.stripe when cards != null => _inset(
          KeyedSubtree(
            key: ValueKey(generation),
            child: cards.cardField(
              enabled: !_working,
              onCompleteChanged: (complete) {
                if (_current(generation) && complete != _cardComplete) {
                  setState(() => _cardComplete = complete);
                }
              },
            ),
          ),
        ),
        null => _inset(Text(CardPaymentCopy.loading, style: t.caption)),
        _ => const InlineNotice(
          CardPaymentCopy.unavailable,
          tone: DjlTone.neutral,
        ),
      },
    ];
  }

  /// The labels the stub's action takes within the current phase (PM
  /// decision 74), so the pill keeps its width while its label changes in
  /// place (mobile.md 4.6) and the seam moves at most once between phases:
  /// paying ("Pay USD …", "Checking payment"; "Pay" with no amount while
  /// the quote is requested), the test verification ("Complete test
  /// verification", "Checking payment") and the retry ("Retry same
  /// purchase", "Checking purchase"). A phase with one label reserves
  /// nothing else.
  List<String> _reserveLabels(CheckoutStage stage) => switch (stage) {
    CheckoutStage.requesting => const ['Pay', 'Checking payment'],
    CheckoutStage.quoted when _verify => const [
      'Complete test verification',
      'Checking payment',
    ],
    CheckoutStage.quoted => [
      if (_quote case final Quote quote)
        'Pay ${money(quote.totalMinor, quote.currency)}',
      'Checking payment',
    ],
    CheckoutStage.recovery => const [
      'Retry same purchase',
      'Checking purchase',
    ],
    _ => const [],
  };

  /// The Retry-After wait of the stub's held action (mobile.md 6.10, PM
  /// decision 93): "Try again in N seconds.", tabular, read as "Retry
  /// paused" with the countdown as its value, in the stub's quiet tone on
  /// Ink. The stub keeps its layout: a stacked stub shows it under the
  /// action, a side-by-side one under the capsule, where the stub sets it in
  /// Secondary on the page. Null while the action may run. The page's stub
  /// [announce]s the pause once; the copy on the price details sheet's stub
  /// is read when focused.
  Widget? _waitNote({bool announce = true}) {
    final message = _retry.waitMessage;
    // An ended wait keeps its room, empty and silent, until the action runs
    // again (PM decision 134 (1)).
    if (message == null) {
      final ended = _retry.endedFrom;
      return ended == null
          ? null
          : WaitLine.ended(ended, key: const ValueKey('checkout-wait-ended'));
    }
    return WaitLine(
      message,
      key: ValueKey(announce ? 'checkout-wait' : 'checkout-wait-quiet'),
      announce: announce,
      color: DjlColor.onInkQuiet,
    );
  }

  /// The price stub for [stage]: the offer and its dates, and the one next
  /// action, with the Retry-After wait under it while a wait holds it. None
  /// while signed out, for a kind this build cannot show, or after a
  /// conflict (the stub retires). A stub is keyed by what its action does,
  /// so only a label that changes in place (Pay to "Checking payment",
  /// "Retry same purchase" to "Checking purchase") crossfades; a new state
  /// shows its action at once.
  PriceStub? _stub(BuildContext context, CheckoutStage stage, OfferFace face) {
    final view = _view;
    final waiting = _retry.waiting;
    // A held action's line keeps its room once its wait ends (134 (1)).
    final heldRoom = waiting || _retry.ended;
    final String family;
    final String action;
    VoidCallback? onAction;
    VoidCallback? onOpen;
    var busy = false;
    // Whether a Retry-After wait holds this stage's action.
    var held = false;
    switch (stage) {
      case CheckoutStage.unsupported:
      case CheckoutStage.signedOut:
      case CheckoutStage.conflict:
        return null;
      case CheckoutStage.recovery:
        family = 'retry';
        action = _working ? 'Checking purchase' : 'Retry same purchase';
        busy = _working;
        held = heldRoom;
        onAction = _working || waiting ? null : _purchase;
      case CheckoutStage.quoted:
        final quote = _quote!;
        final total = money(quote.totalMinor, quote.currency);
        family = 'pay';
        action = _working
            ? 'Checking payment'
            : _verify
            ? 'Complete test verification'
            : 'Pay $total';
        busy = _working;
        held = heldRoom;
        onAction = _working || !_accepted || !_paymentReady || waiting
            ? null
            : () => _purchase(verified: _verify);
        onOpen = () => _showPriceDetails(context, view!, face, quote);
      case CheckoutStage.requesting:
        // No amount until the quote answers; the offer total is never
        // shown as the quote.
        family = 'requesting';
        action = 'Pay';
      case CheckoutStage.refused:
        family = 'another';
        action = view!.chooseAnotherLabel;
        onAction = () => AppNavigator.backToResults(context);
      case CheckoutStage.expired:
      case CheckoutStage.failed:
      case CheckoutStage.idle:
        family = 'fresh';
        action = 'Request fresh quote';
        held = heldRoom;
        onAction = waiting ? null : _quoteOffer;
    }
    return PriceStub(
      key: ValueKey('stub-$family'),
      lead: face.title,
      leadIsAmount: false,
      caption: face.caption,
      action: action,
      onAction: onAction,
      onOpen: onOpen,
      busy: busy,
      ground: DjlColor.desk,
      reserveLabels: _reserveLabels(stage),
      footnote: held ? _waitNote() : null,
    );
  }

  /// The price details sheet from the stub's facts: only what the quote
  /// binds (the final total, and a stay's pay-now and pay-at-property rows),
  /// never the offer's base and tax rows, which a reprice makes stale
  /// (mobile.md 6.10). The tier in force, and the stub as its foot.
  void _showPriceDetails(
    BuildContext context,
    OfferKindView view,
    OfferFace face,
    Quote quote,
  ) {
    final total = money(quote.totalMinor, quote.currency);
    final tier = _tier(context, view, quote);
    unawaited(
      showPriceDetailsSheet(
        context,
        // Rebuilt as a Retry-After wait ends and as a payment check starts
        // or ends, so its stub follows the page's.
        ListenableBuilder(
          listenable: Listenable.merge([_retry, _busy]),
          builder: (sheet, _) {
            _priceRoute = ModalRoute.of(sheet);
            // While a payment is checked the sheet's stub is the page's busy
            // "Checking payment", with no live Pay (mobile.md 6.10, PM
            // decisions 106 and 129 (13)).
            final working = _working;
            final pay =
                !working && _accepted && _paymentReady && !_retry.waiting;
            return PriceDetailsSheet(
              rows: _propertyRows(view, quote),
              total: LedgerTotal('Final total', total),
              tier: tier == null ? null : tierBlock(tier),
              stub: Padding(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                child: PriceStub(
                  lead: face.title,
                  leadIsAmount: false,
                  caption: face.caption,
                  action: working
                      ? 'Checking payment'
                      : _verify
                      ? 'Complete test verification'
                      : 'Pay $total',
                  busy: working,
                  inFlow: true,
                  sheetOpen: true,
                  ground: DjlColor.paper,
                  reserveLabels: _reserveLabels(CheckoutStage.quoted),
                  footnote: _waitNote(announce: false),
                  onOpen: () => _closeSheet(sheet),
                  // Pay closes the sheet and pays from the page. A second
                  // tap while the sheet closes does nothing: it never pops
                  // the page under it, and the receipt takes checkout off
                  // the stack however far the sheet has closed (PM
                  // decision 125 (4)).
                  onAction: pay
                      ? () {
                          if (!_closeSheet(sheet)) return;
                          unawaited(_purchase(verified: _verify));
                        }
                      : null,
                ),
              ),
            );
          },
        ),
      ).whenComplete(() => _priceRoute = null),
    );
  }
}

/// A polite status that a running request reads once ("Checking payment"),
/// with nothing drawn: the pill already shows it (mobile.md 6.10, 7.4).
class _LiveStatus extends StatelessWidget {
  const _LiveStatus(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: trCopy(context, label),
    child: const SizedBox(width: double.infinity),
  );
}

/// A checkout section heading: the shared [SectionHead] (the section role,
/// a header for screen readers, the 1.5x title cap, fitted to its widest
/// word) that never renders smaller than the [fieldLabel]s of its section
/// (PM decision 132 (19)): past the size where the capped heading would
/// fall under its labels, which follow the reader's size, it grows with
/// them ([SectionHead.labels], PM decision 134 (1)).
class CheckoutSectionHead extends SectionHead {
  const CheckoutSectionHead(
    super.title, {
    required TextStyle fieldLabel,
    super.action,
    super.onAction,
    super.key,
  }) : super(labels: fieldLabel);

  /// The style of the section's field labels.
  TextStyle get fieldLabel => labels!;

  /// The most [heading] grows with [reader] so it is never drawn smaller
  /// than [label] ([SectionHead.capFor]).
  static double capFor(TextScaler reader, TextStyle heading, TextStyle label) =>
      SectionHead.capFor(reader, heading, label);
}
