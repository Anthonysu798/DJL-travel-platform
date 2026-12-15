import 'dart:async';
import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';

import '../../../core/clock.dart';
import '../../../core/install_check.dart';
import '../../../core/recent_searches.dart';
import '../../../core/travel_api.dart';
import '../../../core/traveler_session.dart';

/// A single public catalog per Travel instance. Private state is bound to
/// the session generation; it never follows a sign-in or a sign-out.
class DiscoveryController extends ChangeNotifier {
  DiscoveryController({
    required this.session,
    required this.recents,
    this.clock = systemClock,
    String Function(String)? preferenceKey,
  }) : _legacyKey = (preferenceKey ?? (key) => key)(
         'djl.home.savedDestinations',
       ),
       _generation = session.generation,
       _guestKey = (preferenceKey ?? (key) => key)(
         'djl.discovery.guest.${session.api.origin}',
       ) {
    session.addListener(_sessionChanged);
  }

  final TravelerSession session;
  final RecentSearches? recents;
  final Clock clock;
  final String _guestKey;
  final String _legacyKey;
  String get _pendingKey => '$_guestKey.pending.${jsonEncode(session.alias)}';
  String get _cacheKey => '$_guestKey.public.$_locale';
  final _pending = <String, bool>{};
  int _edit = 0;
  bool get pendingFavorites => _pending.isNotEmpty;
  Future<void> _persistQueue(String key, Map<String, bool> edits) async {
    if (edits.isEmpty) {
      await session.storage.delete(key: key);
    } else {
      await session.storage.write(key: key, value: jsonEncode(edits));
    }
  }

  Future<void> _flush(int generation) async {
    final key = _pendingKey;
    final raw = await session.storage.read(key: key);
    if (!_current(generation)) return;
    if (raw != null) {
      final older = Map<String, bool>.from(jsonDecode(raw) as Map);
      for (final e in older.entries) {
        _pending.putIfAbsent(e.key, () => e.value);
      }
    }
    for (final e in _pending.entries.toList()) {
      if (!_current(generation)) return;
      await withIdentity(
        (client) => e.value
            ? client.saveFavorite('travel', 'destination', e.key, const Empty())
            : client.deleteFavorite('travel', 'destination', e.key),
      );
      if (!_current(generation)) return;
      if (_pending[e.key] == e.value) _pending.remove(e.key);
    }
    await _persistQueue(key, _pending);
  }

  // Never add this device's old guest favorites directly to a signed-in identity.
  Future<void> _importDevice(int generation) async {
    if (home == null || signedIn || !_current(generation)) return;
    final prefs = SharedPreferencesAsync();
    final names = await prefs.getStringList(_legacyKey) ?? [];
    if (names.isEmpty) return;
    final marker = '$_guestKey.imported';
    final done = (await prefs.getStringList(marker) ?? []).toSet();
    for (final name in names) {
      final item = destination(name);
      if (item == null || done.contains(item.id)) continue;
      if (!_current(generation) || signedIn) return;
      await withIdentity(
        (client) => client.saveFavorite(
          'travel',
          'destination',
          item.id,
          const Empty(),
        ),
      );
      done.add(item.id);
      await prefs.setStringList(marker, done.toList());
    }
  }

  int _generation;
  bool _disposed = false;
  String _locale = 'en';
  Future<void>? _loading, _accountLoad;
  Future<String>? _guestRequest;
  Future<void> _changes = Future.value();
  String? _guest;
  bool _restored = false;
  bool _mergeDismissed = false;
  int _request = 0;
  DiscoveryHome? home;
  bool catalogFailed = false;
  bool privateFailed = false;
  bool syncHistory = false;
  bool mergeAvailable = false;
  bool get offerMerge => mergeAvailable && !_mergeDismissed;
  bool get signedIn => session.alias != null;
  Set<String> favoriteIds = {};
  List<FareWatch> watches = [];
  final _history = <String, RecentSearch>{};
  DjlClient get _client => session.api.client;

  Destination? destination(String name) => home?.destinations
      .where(
        (d) =>
            d.name == name ||
            d.code == name ||
            d.name.split(',').first == name.split(',').first,
      )
      .firstOrNull;

  DiscoveryImage? imageFor(String name) =>
      destination(name)?.image ??
      home?.routes
          .where((route) => route.destination == name || route.city == name)
          .firstOrNull
          ?.image ??
      home?.drives.where((drive) => drive.place == name).firstOrNull?.image;

  String? cityFor(String code) =>
      home?.routes
          .where((route) => route.destination == code)
          .firstOrNull
          ?.city ??
      destination(code)?.name;

  // Never expose guest or session headers to media hosts. Relative media
  // URLs must resolve under the configured API's dedicated public path.
  Uri? mediaUri(DiscoveryImage image, {bool small = false}) {
    final source = small ? image.small : image.large;
    final parsed = Uri.tryParse(source.isEmpty ? image.url : source);
    if (parsed == null || parsed.userInfo.isNotEmpty || parsed.hasFragment) {
      return null;
    }
    if (parsed.scheme == 'https' && parsed.host.isNotEmpty) return parsed;
    if (parsed.hasScheme ||
        parsed.hasAuthority ||
        !parsed.path.startsWith('/v1/media/')) {
      return null;
    }
    final resolved = session.api.origin.resolveUri(parsed);
    return resolved.path.startsWith('/v1/media/') &&
            resolved.origin == session.api.origin.origin
        ? resolved
        : null;
  }

  bool _current(int generation) =>
      !_disposed &&
      generation == session.generation &&
      generation == _generation;
  void _emit() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (_disposed || session.restoring) return;
    if (_generation != session.generation) {
      _generation = session.generation;
      _accountLoad = null;
      _changes = Future.value();
      _history.clear();
      recents?.setAccountHistory(const [], null);
      _pending.clear();
      _edit++;
      favoriteIds = {};
      watches = [];
      _mergeDismissed = mergeAvailable = syncHistory = privateFailed = false;
      _restored = false;
      _emit();
    }
    if (!_restored && !session.changing) unawaited(refreshAccount());
  }

  Future<void> refresh({String? locale}) async {
    await Future.wait([
      loadCatalog(force: true, locale: locale),
      refreshAccount(),
    ]);
  }

  Future<void> loadCatalog({bool force = false, String? locale}) {
    if (_disposed) return Future.value();
    final changed = locale != null && locale != _locale;
    if (changed) _locale = locale;
    if (!changed && _loading != null) return _loading!;
    if (!changed && !force && home != null) return Future.value();
    final request = ++_request;
    return _loading = _loadCatalog(request).whenComplete(() {
      if (request == _request) _loading = null;
    });
  }

  Future<void> _loadCatalog(int request) async {
    try {
      final next = await _client.discoveryHome({'locale': _locale});
      if (request != _request || _disposed) return;
      final defaults = next.defaults;
      for (final day in [
        defaults.flightDate,
        defaults.stayStart,
        defaults.stayEnd,
        for (final weekend in defaults.weekends) ...[
          weekend.start,
          weekend.end,
        ],
        for (final plan in next.plans) ...[plan.start, plan.end],
      ]) {
        if (DateTime.tryParse(day) == null) {
          throw const TravelFailure('invalid_response');
        }
      }
      final first = home == null;
      home = next;
      catalogFailed = false;
      // Public search is usable before preference IO or guest sync completes.
      _emit();
      try {
        await SharedPreferencesAsync().setString(
          _cacheKey,
          jsonEncode(next.toJson()),
        );
      } on Object {
        /* Public cache is optional. */
      }
      if (first && !_disposed && !signedIn) {
        unawaited(_syncLegacyFavorites(_generation));
      }
      return;
    } on Object {
      if (request != _request || _disposed) return;
      catalogFailed = true;
      try {
        final data = await SharedPreferencesAsync().getString(_cacheKey);
        if (data != null && request == _request && !_disposed) {
          final cached = DiscoveryHome.fromJson(
            jsonDecode(data) as Map<String, dynamic>,
          );
          if (!DateTime.parse(
            cached.defaults.stayStart,
          ).isBefore(calendarDay(clock()))) {
            home ??= cached;
          }
        }
      } on Object {
        /* Leave search retry available. */
      }
    }
    _emit();
  }

  /// Account restoration may have started without a catalog. Only repeat
  /// it for legacy names that could not have been resolved at startup.
  Future<void> _syncLegacyFavorites(int generation) async {
    try {
      final prefs = SharedPreferencesAsync();
      final names = await prefs.getStringList(_legacyKey) ?? [];
      if (names.isEmpty) return;
      await _accountLoad;
      if (!_current(generation) || signedIn) return;
      final imported = await prefs.getStringList('$_guestKey.imported') ?? [];
      if (_current(generation) &&
          !signedIn &&
          names.any((name) {
            final city = destination(name);
            return city != null && !imported.contains(city.id);
          })) {
        await refreshAccount();
      }
    } on Object {
      // The existing import path retries on the next account refresh.
    }
  }

  Future<String> _guestCredential() =>
      _guestRequest ??= _openGuest().whenComplete(() => _guestRequest = null);
  Future<String> _openGuest() async {
    final install = session.installCheck;
    if (install != null && !await storeReadable(install)) {
      throw const TravelFailure('secure_storage');
    }
    _guest ??= await session.storage.read(key: _guestKey);
    if (_guest case final value?) return value;
    if (_disposed || signedIn) throw const TravelFailure('session_unavailable');
    final created = await _client.guestSession(const Empty());
    await session.storage.write(key: _guestKey, value: created.token);
    return _guest = created.token;
  }

  Future<void> _forgetGuest() async {
    _guest = null;
    await session.storage.delete(key: _guestKey);
  }

  /// Only endpoints shared between guests and travelers use this client.
  /// A rejected guest identity can be renewed once; never retry an account
  /// request as a guest or forward guest data through an account session.
  Future<T> withIdentity<T>(Future<T> Function(DjlClient) call) async {
    final generation = _generation;
    if (session.restoring || session.changing || !_current(generation)) {
      throw const TravelFailure('session_unavailable');
    }
    if (signedIn) return call(_client);
    for (var attempt = 0; ; attempt++) {
      final token = await _guestCredential();
      if (!_current(generation)) {
        throw const TravelFailure('session_unavailable');
      }
      try {
        return await call(session.api.guestClient(token));
      } on TravelFailure catch (problem) {
        if (problem.status != 401 || attempt != 0 || !_current(generation)) {
          rethrow;
        }
        if (_guest == token) await _forgetGuest();
      }
    }
  }

  /// Serialize account updates to protect like/unlike ordering and prevent
  /// a slow refresh from overwriting a more recent decision.
  Future<bool> _change(Future<void> Function(int) work) {
    final generation = _generation;
    final result = _changes.then((_) async {
      if (!_current(generation) || session.changing || session.restoring) {
        return false;
      }
      try {
        await work(generation);
        if (!_current(generation)) return false;
        privateFailed = false;
        _emit();
        return true;
      } on Object {
        if (_current(generation)) {
          privateFailed = true;
          _emit();
        }
        return false;
      }
    });
    _changes = result.then<void>((_) {});
    return result;
  }

  Future<void> refreshAccount() {
    if (_disposed || session.restoring || session.changing) {
      return Future.value();
    }
    final generation = _generation;
    return _accountLoad ??=
        _change((g) async {
          _restored = true;
          await _importDevice(g);
          if (!_current(g)) return;
          await _flush(g);
          if (!_current(g)) return;
          final revision = _edit;
          final favorites = await withIdentity((client) => client.favorites());
          if (!_current(g)) return;
          if (revision == _edit) {
            favoriteIds = {for (final item in favorites.items) item.id};
          }
          if (!signedIn) return;
          final guest = _guest ?? await session.storage.read(key: _guestKey);
          if (!_current(g)) return;
          if (guest != null && !_mergeDismissed) {
            try {
              final local = await session.api.guestClient(guest).favorites();
              if (!_current(g)) return;
              _guest = guest;
              mergeAvailable = local.items.isNotEmpty;
            } on TravelFailure catch (e) {
              if (e.status != 401 || !_current(g)) rethrow;
              await _forgetGuest();
            }
          }
          if (!_current(g)) return;
          final prefs = await _client.preferences();
          if (!_current(g)) return;
          await _applyHistoryPref(g, prefs.syncHistory);
          if (!_current(g)) return;
          final list = await _client.fareWatches();
          if (_current(g)) watches = list.items;
        }).then<void>((_) {}).whenComplete(() {
          if (_current(generation)) _accountLoad = null;
        });
  }

  Future<bool> toggleFavorite(String id) async {
    if (session.changing || session.restoring || _disposed) return false;
    final generation = _generation;
    final key = _pendingKey;
    final wanted = !favoriteIds.contains(id);
    final revision = ++_edit;
    if (wanted) {
      favoriteIds.add(id);
    } else {
      favoriteIds.remove(id);
    }
    _emit();
    final success = await _change((g) async {
      _pending[id] = wanted;
      await _persistQueue(key, _pending);
      try {
        final response = await withIdentity(
          (client) => wanted
              ? client.saveFavorite('travel', 'destination', id, const Empty())
              : client.deleteFavorite('travel', 'destination', id),
        );
        if (!_current(g)) return;
        _pending.remove(id);
        if (revision == _edit && _pending.isEmpty) {
          favoriteIds = {for (final item in response.items) item.id};
        }
      } on TravelFailure catch (e) {
        if (!_current(g)) return;
        if (e.status != null && e.status! < 500 && e.status != 429) {
          _pending.remove(id);
          if (revision == _edit) {
            if (wanted) {
              favoriteIds.remove(id);
            } else {
              favoriteIds.add(id);
            }
          }
          await _persistQueue(key, _pending);
        }
        rethrow;
      }
      await _persistQueue(key, _pending);
    });
    return !_current(generation) || success;
  }

  void deferMerge() {
    _mergeDismissed = true;
    _emit();
  }

  Future<bool> mergeGuest() => _change((g) async {
    final token = _guest;
    if (!signedIn || token == null || !mergeAvailable) {
      throw const TravelFailure('session_unavailable');
    }
    final response = await session.api
        .guestClient(token)
        .mergeFavorites(const MergeFavorites(consent: true));
    if (!_current(g)) return;
    favoriteIds = {for (final item in response.items) item.id};
    mergeAvailable = false;
    await _forgetGuest();
  });

  Future<void> _applyHistoryPref(int generation, bool enabled) async {
    syncHistory = enabled;
    if (!enabled) {
      _history.clear();
      recents?.setAccountHistory(const [], null);
      return;
    }
    final response = await _client.searchHistory();
    if (_current(generation)) _updateHistory(response);
  }

  Future<bool> setHistorySync(bool enabled) => _change((g) async {
    final prefs = await _client.updatePreferences(
      TravelerPreferences(syncHistory: enabled),
    );
    if (_current(g)) await _applyHistoryPref(g, prefs.syncHistory);
  });

  void _updateHistory(HistoryEntryList response) {
    _history.clear();
    for (final item in response.items) {
      final entry = RecentSearch.fromJson(item.toJson());
      if (entry != null) _history[item.id] = entry;
    }
    recents?.setAccountHistory(_history.values.toList(), _syncHistory);
  }

  Future<void> _syncHistory(RecentSearch search, bool remove) async {
    await _change((g) async {
      if (!syncHistory || !signedIn) return;
      final existing = _history.entries
          .where((e) => e.value.sameSearch(search))
          .firstOrNull;
      if (remove && existing == null) return;
      final response = remove
          ? await _client.deleteSearch(existing!.key)
          : await _client.saveSearch(
              HistoryEntryRequest.fromJson(search.toJson()),
            );
      if (_current(g)) _updateHistory(response);
    });
  }

  Future<bool> clearHistory() => _change((g) async {
    if (syncHistory && signedIn) {
      final response = await _client.clearSearches();
      if (!_current(g)) return;
      _updateHistory(response);
    }
    await recents?.clear();
  });

  Future<bool> watch(FareWatchRequest request) => _change((g) async {
    final response = await _client.watchFare(request);
    if (_current(g)) watches = response.items;
  });

  Future<bool> unwatch(String id) => _change((g) async {
    final response = await _client.unwatchFare(id);
    if (_current(g)) watches = response.items;
  });
}
