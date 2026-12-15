import 'guide_repository.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/app_services.dart';
import 'explore_guide.dart';

/// Home and Explore observe the same device list. Authenticated platform
/// builds use DiscoveryController's identity, merge consent and retry queue.
class GuideSaves extends ChangeNotifier {
  static final _stores = Expando<GuideSaves>();
  static GuideSaves of(AppServices services) =>
      _stores[services.session] ??= GuideSaves._(services);
  GuideSaves._(this.services) {
    catalog.addListener(notifyListeners);
    final api = services.discovery;
    if (api != null) {
      api.addListener(notifyListeners);
    } else {
      services.session.addListener(_identity);
      _identity();
    }
  }
  final AppServices services;
  late final catalog = GuideRepository.of(services);
  List<GuidePlace> get places => catalog.items;
  Set<String> _ids = {};
  String? _key;
  int _revision = 0;
  Future<void> _writes = Future.value();
  Future<void> _ready = Future.value();
  Set<String> get ids => services.discovery?.favoriteIds ?? _ids;
  Set<String> get homeNames => services.discovery == null
      ? {
          for (final p in places)
            if (ids.contains(p.id)) p.localName,
        }
      : {
          for (final p in places)
            if (ids.contains(p.id)) p.name,
        };
  void _identity() {
    final owner = services.session.alias;
    final key =
        services.preferenceKey('djl.home.savedDestinations') +
        (owner == null ? '' : '.${services.session.api.origin}.$owner');
    if (_key == key) return;
    _key = key;
    _ids = {};
    _revision++;
    _ready = _load(key, _revision);
    notifyListeners();
  }

  Future<void> _load(String key, int generation) async {
    await _writes;
    List<String> stored = const [];
    try {
      stored = await SharedPreferencesAsync().getStringList(key) ?? const [];
    } catch (_) {
      // Device storage is optional. Home still needs a public place index
      // even if Explore hasn't been mounted yet.
    }
    if (generation != _revision) return;
    await catalog.load(preview: stored.isEmpty);
    if (generation != _revision) return;
    _ids = {
      for (final p in places)
        if (stored.contains(p.localName) || stored.contains(p.name)) p.id,
    };
    notifyListeners();
  }

  final savedChanges = ValueNotifier<int>(0);

  Future<bool> toggle(String id) async {
    if (services.discovery case final api?) {
      final generation = services.session.generation;
      final ok = await api.toggleFavorite(id);
      if (ok && generation == services.session.generation) {
        savedChanges.value++;
      }
      return ok;
    }
    final generation = _revision;
    await _ready;
    if (generation != _revision) return false;
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
    final names = homeNames.toList(), key = _key!;
    bool ok = true;
    _writes = _writes.then((_) async {
      try {
        await SharedPreferencesAsync().setStringList(key, names);
      } catch (_) {
        ok = false;
      }
    });
    await _writes;
    return ok;
  }
}
