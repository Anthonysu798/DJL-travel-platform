import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'install_check.dart';
import 'travel_api.dart';

class SubmittedPurchase {
  const SubmittedPurchase(this.key, this.purchase, {this.offer});

  factory SubmittedPurchase.start(Purchase purchase, {String? offer}) {
    final random = Random.secure();
    final bytes = List<int>.generate(24, (_) => random.nextInt(256));
    return SubmittedPurchase(base64UrlEncode(bytes), purchase, offer: offer);
  }

  factory SubmittedPurchase.fromJson(Map<String, dynamic> json) =>
      SubmittedPurchase(
        json['key'] as String,
        Purchase.fromJson(json['purchase'] as Map<String, dynamic>),
        offer: json['offer'] is String ? json['offer'] as String : null,
      );

  final String key;
  final Purchase purchase;

  /// What the purchase's quote was issued for (checkout's offer key, PM
  /// decision 132 (5)): checkout recovers only the stored purchase of the
  /// offer it opens. Null for a purchase stored before it was recorded.
  final String? offer;

  Map<String, dynamic> toJson() => {
    'key': key,
    'purchase': purchase.toJson(),
    'offer': ?offer,
  };
}

class TravelerSession extends ChangeNotifier {
  TravelerSession(this.api, {FlutterSecureStorage? storage, this.installCheck})
    : _storage = storage ?? appSecureStorage {
    api.onUnauthorized = () => unawaited(_clearAfterExpiry());
  }

  final TravelApi api;
  final FlutterSecureStorage _storage;
  FlutterSecureStorage get storage => _storage;

  bool _disposed = false;
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    api.onUnauthorized = null;
    _forgetSession();
    super.dispose();
  }

  Future<void>? _restoration;
  bool restoreRefused = false;
  Future<void> get whenRestored => _restoration ?? Future<void>.value();

  // Changes to the session and purchase journal are ordered even across a
  // sign-out followed by a rapid sign-in. No network call holds this queue.
  Future<void> _storageTail = Future<void>.value();
  Future<T> _store<T>(Future<T> Function() action) {
    final result = _storageTail.then((_) => action());
    _storageTail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  static bool _validTraveler(String audience, String role, String alias) =>
      audience == 'traveler' &&
      role == 'traveler' &&
      alias.trim().isNotEmpty &&
      alias == alias.trim();
  static bool _validBearer(String token) =>
      RegExp(r'^[!-~]{1,4096}$').hasMatch(token);

  Future<SubmittedPurchase?> _readPending(String owner) async {
    final value = await _storage.read(key: _pendingKey(owner));
    return value == null
        ? null
        : SubmittedPurchase.fromJson(jsonDecode(value) as Map<String, dynamic>);
  }

  /// A host-supplied bearer is never restored from or written to disk.
  Future<void> restoreFromHost(Future<String?> Function() exchange) =>
      _restoration ??= _restore(exchange);

  /// The app's first-run check (PM decisions 102 and 132 (1)). Every read
  /// and write of the stored session and purchase keys waits for it, so a
  /// fresh install never restores the previous install's traveler; a store
  /// it could not clear is never read. Null (tests) reads the store as is.
  final InstallCheck? installCheck;
  String? alias;
  SubmittedPurchase? pendingPurchase;
  bool restoring = true;
  bool changing = false;
  // The account is already hidden while revocation finishes. Keep only
  // the state needed to explain why the sign-out action is unavailable.
  bool _signingOut = false;
  bool get signingOut => _signingOut;
  int generation = 0;
  String? error;

  /// Whether the last session ended because the server refused it (401):
  /// the app then says so and returns to sign-in instead of closing screens
  /// silently. Cleared by the next sign-in or sign-out.
  bool ended = false;

  /// What the traveler reads when the server ends their session.
  static const endedMessage = 'Your session ended. Sign in again.';

  /// The failure behind [error], so a sign-in form can map its field to an
  /// input and honour Retry-After. Never shown or logged as is.
  TravelFailure? failure;

  String get _sessionKey => 'djl.session.${api.origin}';
  String _pendingKey(String owner) => 'djl.purchase.${api.origin}.$owner';

  Future<void> restore() => _restoration ??= _restore(null);

  // A module can outlive its view in the host. A verified session on the
  // previous visit is not proof that its bearer is still valid.
  int _visibility = 0;
  Completer<bool>? _returnCheck;
  bool get resumeRequired => _returnCheck != null;

  void suspendView() {
    if (_disposed || alias == null) return;
    _visibility++;
    _returnCheck?.complete(false);
    _returnCheck = Completer<bool>();
  }

  /// Only foreground reads may wait here. Never replay a write or payment.
  /// A second suspension or change of owner cancels the queued read.
  void afterVerifiedReturn(VoidCallback read) {
    if (_disposed) return;
    final pending = _returnCheck;
    if (pending == null) return read();
    final epoch = generation;
    unawaited(
      pending.future.then((valid) {
        if (valid && !_disposed && !resumeRequired && generation == epoch) {
          read();
        }
      }),
    );
  }

  /// A temporary outage leaves the old view covered for retry. A denial
  /// or owner mismatch ends the session while retaining its purchase journal.
  Future<void> checkOnReturn() async {
    final owner = alias;
    final bearer = api.token;
    if (_disposed || !resumeRequired || owner == null || changing) return;
    final attempt = ++_visibility;
    final epoch = generation;
    bool current() =>
        !_disposed &&
        attempt == _visibility &&
        generation == epoch &&
        owner == alias &&
        bearer == api.token;
    try {
      if (bearer != null && _validBearer(bearer)) {
        final confirmed = await api.verifySession(bearer);
        if (!current()) return;
        if (confirmed.alias == owner &&
            _validTraveler(
              confirmed.audience,
              confirmed.role,
              confirmed.alias,
            )) {
          _returnCheck?.complete(true);
          _returnCheck = null;
          return;
        }
      }
    } on TravelFailure catch (failure) {
      if (!current() || !failure.denied) return;
    } on Object {
      return;
    }
    if (current()) await _clearAfterExpiry();
  }

  Future<void> continueAsGuest() async {
    if (!resumeRequired) return;
    final bearer = api.token;
    await _clearAfterExpiry(prompt: false);
    if (bearer != null && !_disposed) {
      unawaited(api.revokeSession(bearer).catchError((Object _) {}));
    }
  }

  Future<void> _restore(Future<String?> Function()? exchange) async {
    if (_disposed || changing || alias != null) return;
    try {
      final check = installCheck;
      if (check != null && !await storeReadable(check)) return;
      if (_disposed) return;
      final String? bearer;
      String? expectedAlias;
      if (exchange == null) {
        final data = await _store(() => _storage.read(key: _sessionKey));
        if (data == null || _disposed) return;
        final stored = Session.fromJson(
          jsonDecode(data) as Map<String, dynamic>,
        );
        if (!_validTraveler(stored.audience, stored.role, stored.alias)) {
          throw const TravelFailure('invalid_session');
        }
        bearer = stored.token;
        expectedAlias = stored.alias;
      } else {
        bearer = await exchange();
      }
      if (bearer == null || _disposed) return;
      if (!_validBearer(bearer)) throw const TravelFailure('invalid_session');
      final verified = await api.verifySession(bearer);
      if (_disposed) return;
      if (!_validTraveler(verified.audience, verified.role, verified.alias) ||
          (expectedAlias != null && verified.alias != expectedAlias)) {
        throw const TravelFailure('invalid_session');
      }
      final pending = await _store(() => _readPending(verified.alias));
      if (_disposed) return;
      api.token = bearer;
      alias = verified.alias;
      pendingPurchase = pending;
      generation++;
    } on Object catch (problem) {
      if (_disposed) return;
      restoreRefused = true;
      // Never show a previously stored identity offline. Preserve the
      // pending journal for a verified same-owner retry after sign-in.
      final revoked =
          problem is TravelFailure &&
          (problem.denied || problem.code == 'invalid_session');
      if (exchange == null && revoked) {
        try {
          await _store(() => _storage.delete(key: _sessionKey));
        } on PlatformException {
          // The next launch must independently verify the session again.
        }
      }
      error = problem is PlatformException
          ? 'Secure account storage is unavailable.'
          : 'Sign in to restore your account.';
    } finally {
      restoring = false;
      notifyListeners();
    }
  }

  /// Demo aliases offered only in development builds.
  static const demoAliases = {
    'traveler_A': 'Traveler A',
    'traveler_B': 'Traveler B',
  };

  /// A traveler-facing account label that never shows an email address.
  String get accountLabel => demoAliases[alias] ?? 'Signed in with email';

  /// Signs in as a synthetic demo traveler (development builds only).
  Future<bool> signIn(String nextAlias) => _open(
    () => api.client.signIn(Login(alias: nextAlias, audience: 'traveler')),
    expectedAlias: nextAlias,
  );

  /// Signs in with an email and password. The password is sent once over the
  /// guarded transport and is never stored.
  Future<bool> signInWithPassword(
    String email,
    String password, {
    String? code,
  }) => _open(
    () => api.client.signInWithPassword(
      TravelerCredentials(email: email.trim(), password: password, code: code),
    ),
  );

  /// Creates a traveler account and opens its session.
  Future<bool> createAccount(String email, String password) => _open(
    () => api.client.createTraveler(
      TravelerCredentials(email: email.trim(), password: password),
    ),
  );

  Future<bool> _open(
    Future<Session> Function() request, {
    String? expectedAlias,
  }) async {
    if (restoring && _restoration != null) await whenRestored;
    if (_disposed || changing || alias != null) return false;
    changing = true;
    error = null;
    failure = null;
    notifyListeners();
    try {
      final session = await request();
      if (!_validTraveler(session.audience, session.role, session.alias) ||
          !_validBearer(session.token) ||
          (expectedAlias != null && session.alias != expectedAlias)) {
        throw const TravelFailure('invalid_session');
      }
      // Purchase recovery is scoped to the account and backend origin.
      final check = installCheck;
      final readable = check == null || await storeReadable(check);
      final pending = await _store(() async {
        final purchase = readable ? await _readPending(session.alias) : null;
        if (!_disposed) {
          await _storage.write(
            key: _sessionKey,
            value: jsonEncode(session.toJson()),
          );
        }
        return purchase;
      });
      if (_disposed) return false;
      restoreRefused = false;
      api.token = session.token;
      alias = session.alias;
      pendingPurchase = pending;
      ended = false;
      generation++;
      return true;
    } on Object catch (problem) {
      error = problem is PlatformException
          ? 'Secure account storage is unavailable.'
          : errorMessage(problem);
      failure = problem is TravelFailure ? problem : null;
      return false;
    } finally {
      changing = false;
      notifyListeners();
    }
  }

  /// Clears a sign-in error shown by a form the traveler is editing again.
  void clearError() {
    if (error == null) return;
    error = null;
    notifyListeners();
  }

  /// Signs the traveler out on purpose. Their stored pending purchase goes
  /// with the session (PM decision 134 (4)): a purchase belongs to the
  /// traveler who made it, and an explicit sign-out ends what this device
  /// keeps for them. A session the server ended ([_clearAfterExpiry]) keeps
  /// it, so the same traveler signing in again can still retry it with the
  /// same key; another traveler never reads it (it is stored under its
  /// owner's alias).
  Future<void> signOut() async {
    final owner = alias;
    final credential = api.token;
    if (_disposed || changing || owner == null) return;
    _signingOut = true;
    changing = true;
    _forgetSession();
    ended = false;
    notifyListeners();
    final revoke = credential == null
        ? Future<void>.value()
        : api.revokeSession(credential).catchError((Object _) {
            // Local sign-out must complete even while offline.
          });
    try {
      await _store(() async {
        if (installCheck case final check?) await check.done;
        await _storage.delete(key: _sessionKey);
        await _storage.delete(key: _pendingKey(owner));
      });
    } on PlatformException {
      error = 'Secure storage is unavailable. Close the app and try again.';
    } finally {
      await revoke;
      _signingOut = false;
      changing = false;
      notifyListeners();
    }
  }

  Future<void> _clearAfterExpiry({bool prompt = true}) async {
    if (_disposed || changing || alias == null) return;
    changing = true;
    _forgetSession();
    ended = prompt;
    error = prompt ? endedMessage : null;
    notifyListeners();
    try {
      if (installCheck case final check?) await check.done;
      await _store(() => _storage.delete(key: _sessionKey));
    } on PlatformException {
      // The next authenticated request still checks session validity.
    } finally {
      changing = false;
      notifyListeners();
    }
  }

  void _forgetSession() {
    _returnCheck?.complete(false);
    _returnCheck = null;
    _visibility++;
    alias = null;
    api.token = null;
    pendingPurchase = null;
    error = null;
    generation++;
  }

  Future<Trip> submit(SubmittedPurchase submitted) async {
    final owner = alias;
    final sessionGeneration = generation;
    if (_disposed || changing || owner == null) {
      throw const TravelFailure('unauthorized');
    }
    if (pendingPurchase != null && pendingPurchase?.key != submitted.key) {
      throw const TravelFailure('purchase_unresolved', uncertain: true);
    }
    // A same-key retry: an earlier request with this key may have booked.
    final retrying = pendingPurchase?.key == submitted.key;
    pendingPurchase = submitted;
    await _store(() async {
      if (installCheck case final check?) await check.done;
      if (sessionGeneration != generation) {
        throw const TravelFailure('unauthorized');
      }
      await _storage.write(
        key: _pendingKey(owner),
        value: jsonEncode(submitted.toJson()),
      );
    });
    if (sessionGeneration != generation) {
      throw const TravelFailure('unauthorized');
    }

    try {
      final trip = await api.client.purchase(submitted.purchase, submitted.key);
      await _discardPending(owner, submitted.key);
      if (sessionGeneration != generation) {
        throw const TravelFailure('unauthorized', status: 401);
      }
      return trip;
    } on TravelFailure catch (problem) {
      if (!keepsPurchaseKey(problem, retrying: retrying)) {
        await _discardPending(owner, submitted.key);
      }
      rethrow;
    }
  }

  Future<void> _discardPending(String owner, String key) => _store(() async {
    // The same alias can be signed in again by the time a reply arrives.
    // Delete only the matching attempt, never a later unresolved purchase.
    if (installCheck case final check?) await check.done;
    final recorded = await _readPending(owner);
    if (recorded?.key == key) await _storage.delete(key: _pendingKey(owner));
    if (alias == owner && pendingPurchase?.key == key) pendingPurchase = null;
  });
}

/// Whether a purchase answered with [problem] keeps its stored idempotency
/// key, so a later retry sends the same key and the server replays a booking
/// that key may already have made (PM decisions 14 and 23).
///
/// Kept: an uncertain outcome (timeout, connection loss, 5xx); a 401 or 403,
/// which the server answers before it looks for an earlier booking with the
/// key; and, on a same-key retry ([retrying]), a rate limit (429) or a
/// refused traveler field (INVALID_TRAVELER, or a validation error naming the
/// name or email): an older server checks those before the key too, so the
/// refusal does not prove the earlier request booked nothing.
///
/// Released: a 409 IDEMPOTENCY_CONFLICT or QUOTE_USED, on a first request and
/// on a same-key retry alike (PM decision 29, replacing the key half of
/// decision 24). The key already has a booking, or its quote belongs to one,
/// so this key can never buy anything again and the outcome is no longer
/// uncertain; keeping it would only block the account's next checkout with
/// purchase_unresolved. Checkout still ends in decision 24's terminal state.
/// Any other definitive refusal (QUOTE_EXPIRED, a declined payment, a first
/// request's own field error) means nothing was booked with the key, which is
/// let go too.
bool keepsPurchaseKey(TravelFailure problem, {required bool retrying}) {
  if (problem.uncertain || problem.denied) return true;
  if (purchaseConflictCodes.contains(problem.code)) return false;
  if (!retrying) return false;
  // The profile guard runs before any lookup. The wrong service cannot
  // say whether an earlier submission reached the matching backend.
  if (problem.code == 'profile_mismatch' ||
      (problem.code == 'not_supported' && problem.status == 409)) {
    return true;
  }
  return problem.status == 429 || refusesTravelerField(problem);
}

/// Whether [problem] refuses the purchase's traveler name, contact email or
/// phone, or a traveler detail the supplier requires (contract v1.2.6).
bool refusesTravelerField(TravelFailure problem) =>
    problem.code == 'invalid_traveler' ||
    const {
      'passengerName',
      'contactEmail',
      'contactPhone',
      'travelers',
    }.contains(problem.field) ||
    (problem.field?.startsWith('travelers[') ?? false);

/// Purchase refusals that mean the key or its quote already belongs to a
/// booking (409 IDEMPOTENCY_CONFLICT and QUOTE_USED, PM decision 24). The key
/// is released (PM decision 29) and checkout ends in a state that sends the
/// traveler to My Trips or back to the results.
const purchaseConflictCodes = {'idempotency_conflict', 'quote_used'};
