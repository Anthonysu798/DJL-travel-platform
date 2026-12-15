import 'dart:convert';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_services.dart';
import 'explore_guide.dart';

/// Cache only the public guide. A partial refresh never replaces a good snapshot.
class GuideRepository extends ChangeNotifier {
  static final _instances = Expando<GuideRepository>();
  static GuideRepository of(AppServices s) =>
      _instances[s] ??= GuideRepository._(s);
  GuideRepository._(this.services);
  final AppServices services;
  List<GuidePlace> items = const [];
  bool loading = false, failed = false, cached = false;
  int total = 0;
  Future<void>? _flight;
  String get _key =>
      services.preferenceKey('guide.v1.${services.session.api.origin}');
  GuidePage? _snapshot;
  bool get awaitingFirstPage =>
      items.isEmpty && !failed && (loading || _snapshot == null);
  bool get hasMore => _snapshot?.nextCursor != null;
  Future<void> load({bool force = false, bool preview = false}) {
    final pending = _flight;
    if (pending != null) {
      if (preview) return pending;
      return pending.then((_) {
        if (hasMore && !failed) return load();
      });
    }
    if (!force && items.isNotEmpty && !failed && (preview || !hasMore)) {
      return Future.value();
    }
    final resume = !force && !failed && hasMore;
    return _flight = _read(
      preview: preview,
      resume: resume,
    ).whenComplete(() => _flight = null);
  }

  GuidePlace _parse(GuideEntry e) {
    if (!RegExp(r'^[a-z0-9-]{1,100}$').hasMatch(e.id) ||
        ![2, 3, 4, 6].contains(e.nights) ||
        !RegExp('^[A-Z]{3}\$').hasMatch(e.airport)) {
      throw const FormatException();
    }
    String path(String url) {
      final uri = services.session.api.origin.resolve(url);
      if (uri.origin != services.session.api.origin.origin ||
          !uri.path.startsWith('/v1/media/')) {
        throw const FormatException();
      }
      return uri.toString();
    }

    return GuidePlace(
      e.id,
      e.name,
      e.country,
      e.airport,
      e.nights,
      e.moods,
      e.idea,
      e.plan,
      gateway: e.gateway,
      region: e.region,
      entry: e,
      url: e.bundled ? null : path(e.photo),
      thumb: e.bundled ? null : path(e.thumbnail),
    );
  }

  void _show(GuidePage page) {
    final parsed = page.items.map(_parse).toList();
    _snapshot = page;
    items = parsed;
    total = page.total;
  }

  Future<void> _read({required bool preview, required bool resume}) async {
    loading = true;
    failed = false;
    notifyListeners();
    if (items.isEmpty) {
      try {
        final raw = await SharedPreferencesAsync().getString(_key);
        if (raw != null) {
          _show(GuidePage.fromJson(jsonDecode(raw) as Map<String, dynamic>));
          cached = true;
          notifyListeners();
        }
      } catch (_) {}
    }
    final prior = _snapshot;
    final rows = <String, GuideEntry>{
      if (resume && prior != null)
        for (final e in prior.items) e.id: e,
    };
    try {
      String? cursor = resume ? prior?.nextCursor : null;
      String? revision = resume ? prior?.revision : null;
      final seen = <String>{?cursor};
      while (true) {
        final page = await services.session.api.client.travelGuide({
          'limit': cursor == null ? '12' : '32',
          'cursor': ?cursor,
        });
        revision ??= page.revision;
        if (revision != page.revision || page.total > 5000 || page.total < 0) {
          throw const FormatException();
        }
        if (!resume &&
            cursor == null &&
            prior?.revision == revision &&
            prior?.nextCursor == null &&
            prior?.items.length == page.total) {
          cached = false;
          return;
        }
        for (final row in page.items) {
          rows[row.id] = row;
        }
        cursor = page.nextCursor;
        if (rows.length > page.total ||
            (cursor != null && (!seen.add(cursor) || page.items.isEmpty)) ||
            (cursor == null && rows.length != page.total)) {
          throw const FormatException();
        }
        final snapshot = GuidePage(
          revision: revision,
          total: page.total,
          items: rows.values.toList(),
          nextCursor: cursor,
        );
        final done =
            cursor == null ||
            (preview && (prior == null || prior.nextCursor != null));
        if (done || items.isEmpty) {
          _show(snapshot);
          cached = false;
          notifyListeners();
        }
        if (done) {
          try {
            await SharedPreferencesAsync().setString(
              _key,
              jsonEncode(snapshot.toJson()),
            );
          } catch (_) {}
          break;
        }
      }
    } catch (_) {
      failed = true;
      cached = prior != null;
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
