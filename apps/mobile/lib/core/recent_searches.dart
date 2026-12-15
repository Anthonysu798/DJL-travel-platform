import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'clock.dart';
import 'install_check.dart';
import 'traveler_session.dart';

export 'install_check.dart'
    show FileInstallMarker, InstallMarker, installMarkerPath;

/// One search the traveler ran on this device: the product, the place,
/// the dates and the party, and nothing that identifies the traveler (PM
/// decisions 61 and 69). A car search keeps its pick-up and drop-off times
/// with its dates, so restoring it sets the whole search (PM decision 125).
@immutable
class RecentSearch {
  const RecentSearch({
    required this.vertical,
    required this.place,
    required this.start,
    this.end,
    this.party,
    this.startTime,
    this.endTime,
  });

  /// "hotel", "flight" or "car".
  final String vertical;

  /// What the traveler searched for: a destination, "YYZ-BZE", a counter
  /// ("YYZ"), or a one-way rental's two counters ("YYZ-YVR").
  final String place;

  /// The first calendar day of the search (check-in, departure, pick-up).
  final DateTime start;
  final DateTime? end;

  /// Guests or passengers.
  final int? party;

  /// A car search's pick-up and drop-off times ("10:00"), local to their
  /// counters; null for the other products, and for a car search kept
  /// before times were.
  final String? startTime;
  final String? endTime;

  /// "HH:mm", 24-hour.
  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  Map<String, Object?> toJson() => {
    'vertical': vertical,
    'place': place,
    'start': calendarDate(start),
    if (end != null) 'end': calendarDate(end!),
    if (party != null) 'party': party,
    if (startTime != null) 'startTime': startTime,
    if (endTime != null) 'endTime': endTime,
  };

  /// Null for an entry this build cannot read (a damaged or older record),
  /// which is dropped rather than shown. A car entry kept before times were
  /// reads with no times.
  static RecentSearch? fromJson(Object? json) {
    if (json is! Map) return null;
    final vertical = json['vertical'];
    final place = json['place'];
    final start = DateTime.tryParse('${json['start']}');
    final end = json['end'] == null
        ? null
        : DateTime.tryParse('${json['end']}');
    final party = json['party'];
    final startTime = json['startTime'];
    final endTime = json['endTime'];
    if (vertical is! String || place is! String || start == null) return null;
    if (json['end'] != null && end == null) return null;
    if (party != null && party is! int) return null;
    for (final time in [startTime, endTime]) {
      if (time != null && (time is! String || !_time.hasMatch(time))) {
        return null;
      }
    }
    return RecentSearch(
      vertical: vertical,
      place: place,
      start: start,
      end: end,
      party: party as int?,
      startTime: startTime as String?,
      endTime: endTime as String?,
    );
  }

  /// Two entries are the same search when everything they keep matches.
  bool sameSearch(RecentSearch other) =>
      vertical == other.vertical &&
      place.trim().toLowerCase() == other.place.trim().toLowerCase() &&
      calendarDate(start) == calendarDate(other.start) &&
      (end == null) == (other.end == null) &&
      (end == null || calendarDate(end!) == calendarDate(other.end!)) &&
      party == other.party &&
      startTime == other.startTime &&
      endTime == other.endTime;
}

/// The traveler's recent searches, kept on this device only (PM decision
/// 61): at most [limit] entries, newest first, in the app's secure storage
/// (flutter_secure_storage, the same store as the session). An entry whose
/// start date has passed is dropped when the list is read. Each entry can be
/// removed, and every sign-out clears them all, including a session the
/// server ended (PM decision 69).
///
/// They never outlive the install (PM decisions 102 and 132 (1)): Android
/// backups and device transfers leave the secure storage out (the app's
/// backup rules), and nothing is read or written before the app's first-run
/// check ([installCheck]) has run, which clears the whole store after a
/// fresh install. A store that check could not clear reads as no entries.
///
/// Explore's "Continue your search" and the destination picker read it;
/// an optional account bridge syncs only newly completed searches after
/// explicit consent. Guest history is never bulk uploaded.
class RecentSearches extends ChangeNotifier {
  RecentSearches({
    FlutterSecureStorage? storage,
    this.clock = systemClock,
    TravelerSession? clearOnSignOut,
    InstallCheck? installCheck,
    InstallMarker? installMarker,
  }) : _storage = storage ?? appSecureStorage,
       _session = clearOnSignOut,
       installCheck =
           installCheck ??
           (installMarker == null
               ? null
               : InstallCheck(
                   marker: installMarker,
                   storage: storage ?? appSecureStorage,
                 )) {
    _alias = clearOnSignOut?.alias;
    clearOnSignOut?.addListener(_sessionChanged);
  }

  /// The most entries kept.
  static const limit = 5;

  /// The secure storage key.
  static const storageKey = 'djl.recent-searches';

  final FlutterSecureStorage _storage;
  final Clock clock;
  final TravelerSession? _session;
  String? _alias;
  bool _refused = false;
  String get _localKey =>
      _alias == null ? storageKey : '$storageKey.account.$_alias';
  Future<void> _writes = Future<void>.value();
  Future<void> _changeStore(Future<void> Function() change) {
    final result = _writes.then((_) => change());
    _writes = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  /// The app's first-run check, which every read and write waits for (the
  /// one the session shares in the app; one over [installMarker] alone
  /// otherwise). Null keeps whatever the store holds.
  final InstallCheck? installCheck;

  List<RecentSearch> _entries = const [];

  // Remote entries remain in memory, separate from local device history.
  // A sign-out, an account change or revoking consent detaches the bridge.
  List<RecentSearch> _remote = const [];
  Future<void> Function(RecentSearch search, bool remove)? _sync;

  void setAccountHistory(
    List<RecentSearch> items,
    Future<void> Function(RecentSearch, bool)? sync,
  ) {
    _remote = _current(items);
    _sync = sync;
    notifyListeners();
  }

  /// Moves on at every [clear], so a read or write that started before a
  /// sign-out never brings back what it forgot (PM decision 69).
  int _generation = 0;

  /// The entries as last read or written, newest first.
  List<RecentSearch> get entries => [
    ..._entries,
    for (final item in _remote)
      if (!_entries.any(item.sameSearch)) item,
  ];

  /// Reads the stored entries, dropping any whose start date has passed and
  /// any this build cannot read. Secure storage that is unavailable reads as
  /// no entries.
  Future<List<RecentSearch>> load() async {
    final generation = _generation;
    if (_session case final owner? when owner.restoring) {
      await owner.whenRestored;
    }
    await _writes;
    if (generation != _generation) return _entries;
    // Nothing is read before the first-run check, and nothing from a store
    // it could not clear.
    final check = installCheck;
    if (check != null && !await storeReadable(check)) {
      if (generation == _generation && _entries.isNotEmpty) {
        _entries = const [];
        notifyListeners();
      }
      return _entries;
    }
    List<RecentSearch> read;
    try {
      // Guest searches may remain when the guest signs in. New account
      // searches are isolated even if deleting an old record failed.
      final key = _localKey;
      final raw =
          await _storage.read(key: key) ??
          (key == storageKey || generation != _generation
              ? null
              : await _storage.read(key: storageKey));
      final decoded = raw == null ? const <Object?>[] : jsonDecode(raw);
      read = [
        if (decoded is List)
          for (final item in decoded) ?RecentSearch.fromJson(item),
      ];
    } on PlatformException {
      read = const [];
    } on FormatException {
      read = const [];
    }
    // Cleared while the read was in flight: what it read is gone.
    if (generation != _generation) return _entries;
    final current = _current(read);
    _entries = current;
    notifyListeners();
    if (current.length != read.length) await _write(current);
    return current;
  }

  /// Records [search] as the newest entry, replacing the same search and
  /// keeping at most [limit]. A search whose start date has passed is not
  /// kept.
  Future<void> add(RecentSearch search) async {
    final sync = _sync;
    final generation = _generation;
    final stored = await load();
    if (generation != _generation) return;
    final kept = [
      search,
      for (final entry in stored)
        if (!entry.sameSearch(search)) entry,
    ];
    _entries = _current(kept).take(limit).toList();
    notifyListeners();
    await _write(_entries);
    if (generation == _generation &&
        identical(sync, _sync) &&
        _entries.any(search.sameSearch)) {
      await sync?.call(search, false);
    }
  }

  /// Removes [search] (the picker's and Explore's remove action).
  Future<void> remove(RecentSearch search) async {
    final sync = _sync;
    final generation = _generation;
    final stored = await load();
    if (generation != _generation) return;
    _entries = [
      for (final entry in stored)
        if (!entry.sameSearch(search)) entry,
    ];
    notifyListeners();
    await _write(_entries);
    if (generation == _generation && identical(sync, _sync)) {
      await sync?.call(search, true);
    }
  }

  /// Forgets every entry.
  Future<void> clear() async {
    _generation++;
    _entries = const [];
    final key = _localKey;
    notifyListeners();
    try {
      await _changeStore(() async {
        if (installCheck case final check?) await check.done;
        if (key != storageKey) await _storage.delete(key: key);
        await _storage.delete(key: storageKey);
      });
    } on PlatformException {
      // Nothing more can be done; the next read finds whatever is left.
    }
  }

  List<RecentSearch> _current(List<RecentSearch> entries) {
    final today = calendarDay(clock());
    return [
      for (final entry in entries)
        if (!calendarDay(entry.start).isBefore(today)) entry,
    ];
  }

  Future<void> _write(List<RecentSearch> entries) async {
    // A write before the first-run check would be cleared by it, and one to
    // a store it could not clear would mix with what came back.
    final generation = _generation;
    final key = _localKey;
    final check = installCheck;
    if (check != null && !await storeReadable(check)) return;
    try {
      await _changeStore(() async {
        if (generation != _generation) return;
        if (entries.isEmpty) {
          await _storage.delete(key: key);
          if (key != storageKey) await _storage.delete(key: storageKey);
        } else {
          await _storage.write(
            key: key,
            value: jsonEncode([for (final entry in entries) entry.toJson()]),
          );
        }
      });
    } on PlatformException {
      // Recent searches are a convenience: failing to keep one never blocks
      // a search.
    }
  }

  /// Every sign-out clears every entry: one the traveler asked for, and a
  /// session the server ended (401), so the next traveler on this device
  /// never sees them (PM decision 69).
  void _sessionChanged() {
    final alias = _session!.alias;
    final refused = _session.restoreRefused;
    if ((_alias != null && alias != _alias) || (refused && !_refused)) {
      _remote = const [];
      _sync = null;
      unawaited(clear());
    }
    _refused = refused;
    _alias = alias;
  }

  @override
  void dispose() {
    _generation++;
    _entries = const [];
    _session?.removeListener(_sessionChanged);
    super.dispose();
  }
}
