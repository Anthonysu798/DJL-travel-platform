import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'dart:async';
import 'dart:convert';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../../../../core/app_router.dart';

import '../../../../core/app_services.dart';
import '../../../../core/i18n.dart';
import '../../../../core/install_check.dart';
import '../../../../core/travel_icons.dart';
import '../../../../shared/widgets/travel_widgets.dart' show money;
import '../../../../ui/ui.dart';
import '../../../trips/presentation/view_models/trip_labels.dart';

part 'inbox_row.dart';

typedef _Update = ({String key, String target, String title, String detail});

/// One inbox per session generation. The API exposes trip snapshots, not an
/// event log. Show only the latest status per booking. Persist read markers
/// in secure storage, never full trip responses, names or passenger details.
class HomeInboxController extends ChangeNotifier {
  HomeInboxController(this._services)
    : _generation = _services.session.generation,
      _key =
          'djl.inbox.v1.${_services.session.api.origin}.${jsonEncode(_services.session.alias)}' {
    _services.session.addListener(_sessionChanged);
    _ready = _services.discovery == null ? _restore() : Future.value();
  }

  final AppServices _services;
  final int _generation;
  final String _key;
  FlutterSecureStorage get _storage => _services.session.storage;
  FareWatch? selectedWatch;
  int? _count;
  String? _cursor;
  final _times = <String, DateTime>{};
  final _kinds = <String, String>{};
  final _hidden = <String>{};
  final _pending = <String, Timer>{};
  Future<void> _commits = Future.value();
  final _targets = <String, String>{};
  bool _mutating = false;
  bool get _remote => _services.discovery != null;
  bool get more => _cursor != null;
  bool get failed => _failed;

  Future<void> _page({bool append = false}) async {
    final api = _services.discovery!;
    if (!_active || _services.session.restoring || _services.session.changing) {
      return;
    }
    final page = await api.withIdentity(
      (client) => client.notifications({
        if (append && _cursor != null) 'cursor': _cursor!,
      }),
    );
    if (!_active) return;
    if (!append) {
      _trips = [];
      _read.clear();
      _targets.clear();
    }
    for (final item in page.items) {
      _times[item.id] = DateTime.parse(item.createdAt).toLocal();
      _kinds[item.id] = item.kind;
      if (item.read) _read.add(item.id);
      if (item.resourceId != null) _targets[item.id] = item.resourceId!;
      if (!_trips.any((entry) => entry.key == item.id)) {
        _trips.add((
          key: item.id,
          target: item.target,
          title: item.title,
          detail: item.kind == 'saved'
              ? item.detail
                    .split(' ')
                    .map(
                      (x) =>
                          x.isEmpty ? x : x[0].toUpperCase() + x.substring(1),
                    )
                    .join(' ')
              : item.detail,
        ));
      }
    }
    _count = page.unreadCount;
    _cursor = page.nextCursor;
    _failed = false;
  }

  Future<void> loadMore() async {
    if (!_active || _request != null || !more || _mutating) return;
    try {
      _request = _page(append: true);
      notifyListeners();
      await _request;
    } on Object {
      _failed = true;
    } finally {
      _request = null;
      if (_active) notifyListeners();
    }
  }

  Future<void> _remoteChange({String? id, bool remove = false}) async {
    if (!_active || _mutating) return;
    _mutating = true;
    try {
      await _request;
      if (!_active) return;
      final result = await _services.discovery!.withIdentity(
        (client) => id == null
            ? client.readAllNotifications(const Empty())
            : remove
            ? client.dismissNotification(id)
            : client.readNotification(id, const Empty()),
      );
      if (!_active) return;
      if (remove) {
        _trips.removeWhere((item) => item.key == id);
        _targets.remove(id);
      } else if (id == null) {
        _read.addAll(_trips.map((item) => item.key));
      } else {
        _read.add(id);
      }
      _count = result.unreadCount;
      _failed = false;
    } on Object {
      _failed = true;
    } finally {
      _mutating = false;
      if (_active) notifyListeners();
    }
  }

  final _read = <String>{};
  final _local = <_Update>[];
  List<_Update> _trips = [];
  final _prices = <String, int>{};
  final _routes = <String, ({String from, String to})>{};
  ({String from, String to})? selectedRoute;
  late final Future<void> _ready;
  Future<void> _writes = Future.value();
  Future<void>? _request;
  bool _disposed = false;
  bool _failed = false;

  bool get _active => !_disposed && _generation == _services.session.generation;
  Iterable<_Update> get _items => _active
      ? [..._local, ..._trips].where((e) => !_hidden.contains(e.key))
      : const [];
  void undo(String id) {
    if (!_active || !_pending.containsKey(id)) return;
    _pending.remove(id)?.cancel();
    _hidden.remove(id);
    notifyListeners();
  }

  void dismiss(String id) {
    if (!_active || !_hidden.add(id)) return;
    notifyListeners();
    _pending[id] = Timer(const Duration(seconds: 5), () {
      _pending.remove(id);
      _commits = _commits.then((_) async {
        if (!_active) return;
        try {
          if (_remote) {
            await _request;
            if (!_active) return;
            final response = await _services.discovery!.withIdentity(
              (client) => client.dismissNotification(id),
            );
            if (!_active) return;
            _count = response.unreadCount;
            _trips.removeWhere((e) => e.key == id);
            _targets.remove(id);
            _hidden.remove(id);
          } else {
            await _ready;
            if (!_active) return;
            final check = _services.session.installCheck;
            if (check != null && !await storeReadable(check)) {
              throw StateError('unavailable');
            }
            await _storage.write(
              key: '$_key.dismissed',
              value: jsonEncode(
                _hidden
                    .where((x) => !_pending.containsKey(x))
                    .toList()
                    .reversed
                    .take(240)
                    .toList(),
              ),
            );
          }
        } catch (_) {
          _hidden.remove(id);
          _failed = true;
        }
        if (_active) notifyListeners();
      });
    });
  }

  int get unread => !_active
      ? 0
      : _count == null
      ? _items.where((e) => !_read.contains(e.key)).length
      : (_count! -
                _trips
                    .where(
                      (e) => _hidden.contains(e.key) && !_read.contains(e.key),
                    )
                    .length)
            .clamp(0, _count!);

  void _sessionChanged() {
    if (!_active && !_disposed) {
      _trips = [];
      _local.clear();
      _prices.clear();
      _routes.clear();
      selectedRoute = null;
      selectedWatch = null;
      _count = 0;
      _targets.clear();
      _cursor = null;
      _read.clear();
      notifyListeners();
    } else if (_remote &&
        _active &&
        !_services.session.restoring &&
        !_services.session.changing) {
      unawaited(refresh());
    }
  }

  Future<void> _restore() async {
    try {
      final check = _services.session.installCheck;
      if (check != null && !await storeReadable(check)) return;
      final dismissed = await _storage.read(key: '$_key.dismissed');
      if (!_active) return;
      if (dismissed != null) {
        _hidden.addAll((jsonDecode(dismissed) as List).whereType<String>());
      }
      final serialized = await _storage.read(key: _key);
      if (!_active || serialized == null) return;
      final data = jsonDecode(serialized);
      if (data is List) {
        _read.addAll(data.whereType<String>());
        notifyListeners();
      }
    } on Object {
      // Unavailable device storage must never block opening the inbox.
    }
  }

  Future<void> _mark(Iterable<_Update> items) {
    if (_remote) return _remoteChange(id: items.first.key);
    if (!_active) return Future.value();
    _read.addAll(items.map((item) => item.key));
    notifyListeners();
    return _writes = _writes.then((_) async {
      try {
        await _ready;
        if (!_active) return;
        final check = _services.session.installCheck;
        if (check != null && !await storeReadable(check)) return;
        if (!_active) return;
        final recent = _read.skip(_read.length > 120 ? _read.length - 120 : 0);
        await _storage.write(key: _key, value: jsonEncode(recent.toList()));
      } on Object {
        // Keep the read state in this session even if persistence fails.
      }
    });
  }

  Future<void> markAllRead() => _remote ? _remoteChange() : _mark(_items);

  Future<void> refresh() {
    if (!_active) return Future.value();
    return _request ??= _fetch().whenComplete(() {
      _request = null;
      if (_active) notifyListeners();
    });
  }

  Future<void> _fetch() async {
    await _ready;
    if (_remote) {
      try {
        await _page();
      } on Object {
        if (_active) _failed = true;
      }
      return;
    }
    if (!_active || _services.session.alias == null) return;
    try {
      final page = await _services.trips.list();
      if (!_active) return;
      for (final trip in page.items) {
        final key =
            'trip.${trip.id}.${trip.version}.${trip.status}.${refundLabel(trip)}';
        _targets[key] = trip.id;
        _kinds[key] = refundLabel(trip) == null ? trip.kind : 'refund';
      }
      _trips = [
        for (final trip in page.items)
          (
            key:
                'trip.${trip.id}.${trip.version}.${trip.status}.${refundLabel(trip)}',
            target: 'trips',
            title: refundLabel(trip) ?? tripStatus(trip),
            detail: trip.title,
          ),
      ];
      _failed = false;
    } on Object {
      if (_active) _failed = true;
    }
  }

  void updateSaved(String city, bool saved) {
    if (_remote) return;
    if (!_active) return;
    final key = 'saved.$city';
    _local.removeWhere((item) => item.key == key);
    if (saved) {
      _read.remove(key);
      _hidden.remove(key);
      _times[key] = _services.clock();
      _kinds[key] = 'saved';
      _local.insert(0, (
        key: key,
        target: 'saved',
        title: 'Destination saved',
        detail: city,
      ));
    }
    notifyListeners();
  }

  /// Compare the lowest totals on the same route, day, currency and cabin.
  /// On first load publish one useful fare rather than a burst of alerts.
  void updateFares(List<Offer> fares) {
    if (_remote || !_active || fares.isEmpty) return;
    final first = _prices.isEmpty;
    var changed = false;
    for (final fare in fares) {
      final d = fare.details;
      final from = d['origin'], to = d['destination'], date = d['startDate'];
      if (from is! String || to is! String || date is! String) continue;
      final route = '$from → $to';
      final key =
          'fare.$route.$date.${fare.currency}.${d['cabin']}.${d['passengers']}';
      final old = _prices[key];
      _prices[key] = fare.totalMinor;
      if ((old == null && (!first || changed)) || old == fare.totalMinor) {
        continue;
      }
      final price = money(fare.totalMinor, fare.currency);
      final label = old == null
          ? price
          : '${money(old, fare.currency)} → $price';
      _local.removeWhere((e) => e.key.startsWith('$key.'));
      final token = '$key.${fare.totalMinor}';
      _routes.removeWhere((item, _) => item.startsWith('$key.'));
      _times[token] = _services.clock();
      _kinds[token] = 'fare';
      _routes[token] = (from: from, to: to);
      if (old != null) _read.remove(token);
      _local.insert(0, (
        key: token,
        target: 'fares',
        title: old == null ? 'Flight fares available' : 'Fare changed',
        detail: '$route   ·   $date\n$label',
      ));
      changed = true;
    }
    if (changed) notifyListeners();
  }

  @override
  void dispose() {
    for (final timer in _pending.values) {
      timer.cancel();
    }
    _disposed = true;
    _services.session.removeListener(_sessionChanged);
    super.dispose();
  }
}

class HomeInboxPage extends StatefulWidget {
  const HomeInboxPage({required this.controller, this.refreshFares, super.key});
  final Future<void> Function()? refreshFares;
  final HomeInboxController controller;
  @override
  State<HomeInboxPage> createState() => _HomeInboxPageState();
}

class _HomeInboxPageState extends State<HomeInboxPage> {
  bool onlyUnread = false;
  HomeInboxController get inbox => widget.controller;

  @override
  void initState() {
    super.initState();
    unawaited(inbox.refresh());
  }

  String? opened;
  Timer? deadline;
  @override
  void dispose() {
    deadline?.cancel();
    super.dispose();
  }

  void remove(_Update item) {
    setState(() => opened = null);
    TravelFeedback.mediumImpact();
    inbox.dismiss(item.key);
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    deadline?.cancel();
    deadline = Timer(const Duration(milliseconds: 4600), () {
      if (mounted) messenger.hideCurrentSnackBar();
    });
    messenger.showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 4),
        content: Text(trCopy(context, 'Notification removed')),
        action: SnackBarAction(
          label: trCopy(context, 'Undo'),
          onPressed: () => inbox.undo(item.key),
        ),
      ),
    );
  }

  Future<void> visit(_Update item) async {
    TravelFeedback.selectionClick();
    final id = inbox._targets[item.key];
    inbox.selectedRoute = inbox._routes[item.key];
    inbox.selectedWatch = inbox._services.discovery?.watches
        .where((w) => w.id == id)
        .firstOrNull;
    unawaited(inbox._mark([item]));
    if (item.target == 'trips' &&
        id != null &&
        inbox._services.session.alias != null &&
        inbox._kinds[item.key] != 'rental') {
      try {
        final trip = await inbox._services.trips.get(id);
        if (mounted && inbox._active && trip.id == id) {
          await AppNavigator.push(context, ReceiptRoute(trip));
        }
        return;
      } catch (_) {
        if (!mounted || !inbox._active) return;
      }
    }
    if (mounted) Navigator.pop(context, item.target);
  }

  String group(_Update item) {
    final time = inbox._times[item.key];
    if (time == null) return 'Booking updates';
    final now = inbox._services.clock().toLocal();
    final days = DateTime.utc(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime.utc(time.year, time.month, time.day)).inDays;
    return days == 0
        ? 'Today'
        : days == 1
        ? 'Yesterday'
        : days < 7
        ? 'Earlier this week'
        : 'Older';
  }

  Widget _selector(BuildContext c) {
    final t = DjlType.of(c);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: onlyUnread
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              curve: DjlMotion.ease,
              duration: DjlMotion.of(c, DjlMotion.state),
              child: FractionallySizedBox(
                widthFactor: .5,
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: DjlColor.ink,
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (final unread in [false, true])
                Expanded(
                  child: Pressable(
                    selected: onlyUnread == unread,
                    onTap: () {
                      TravelFeedback.selectionClick();
                      setState(() {
                        onlyUnread = unread;
                        opened = null;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              trCopy(c, unread ? 'Unread' : 'All'),
                              style: t.geist(
                                15,
                                650,
                                color: onlyUnread == unread
                                    ? DjlColor.paper
                                    : DjlColor.ink,
                              ),
                            ),
                          ),
                          if (unread && inbox.unread > 0) ...[
                            const SizedBox(width: 6),
                            Badge(
                              backgroundColor: DjlColor.error,
                              label: Text('${inbox.unread}'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return ListenableBuilder(
      listenable: inbox,
      builder: (context, _) {
        final entries = inbox._items
            .where((item) => !onlyUnread || !inbox._read.contains(item.key))
            .toList();
        return Scaffold(
          backgroundColor: TravelPalette.surface,
          appBar: AppBar(
            backgroundColor: TravelPalette.surface,
            surfaceTintColor: Colors.transparent,
            leading: IconButton(
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: () => Navigator.pop(context),
              icon: const TravelIcon(TravelIcons.back, color: DjlColor.ink),
            ),
            actions: [
              if (inbox.unread > 0)
                TextButton.icon(
                  onPressed: () {
                    TravelFeedback.lightImpact();
                    unawaited(inbox.markAllRead());
                  },
                  icon: const TravelIcon(TravelIcons.check, size: 18),
                  label: Text(
                    trCopy(context, 'Mark all as read'),
                    style: t.geist(14, 600),
                  ),
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: RefreshIndicator.adaptive(
                  onRefresh: () async {
                    TravelFeedback.mediumImpact();
                    await Future.wait([
                      inbox.refresh(),
                      if (inbox._services.discovery case final api?)
                        api.refreshAccount(),
                      if (widget.refreshFares case final refresh?) refresh(),
                    ]);
                  },
                  color: DjlColor.ink,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          trCopy(context, 'Notifications'),
                          style: t.largeTitle,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _selector(context),
                      const SizedBox(height: 14),
                      if (inbox._failed)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            trCopy(
                              context,
                              inbox._remote
                                  ? 'Couldn’t refresh notifications.'
                                  : 'Couldn’t refresh trips.',
                            ),
                          ),
                          trailing: TextButton(
                            onPressed: inbox.refresh,
                            child: Text(trCopy(context, 'Retry')),
                          ),
                        ),
                      if (entries.isEmpty && inbox._request != null)
                        const InboxLoading(),
                      if (entries.isEmpty &&
                          inbox._request == null &&
                          !inbox._failed)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 76,
                            horizontal: 18,
                          ),
                          child: Column(
                            children: [
                              TweenAnimationBuilder<double>(
                                duration: DjlMotion.of(
                                  context,
                                  DjlMotion.enter,
                                ),
                                curve: DjlMotion.ease,
                                tween: Tween(begin: .84, end: 1),
                                builder: (_, v, child) =>
                                    Transform.scale(scale: v, child: child),
                                child: const _InboxArt('empty', size: 126),
                              ),
                              const SizedBox(height: 19),
                              Text(
                                trCopy(context, 'You’re all caught up'),
                                textAlign: TextAlign.center,
                                style: t.title2,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                trCopy(
                                  context,
                                  'Saved places, fare changes and booking updates will appear here.',
                                ),
                                style: t.geist(
                                  15,
                                  450,
                                  height: 1.5,
                                  color: t.secondary,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      for (final label in [
                        'Today',
                        'Yesterday',
                        'Earlier this week',
                        'Older',
                        'Booking updates',
                      ])
                        if (entries.any((item) => group(item) == label)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 14, 0, 10),
                            child: Text(
                              trCopy(context, label),
                              style: t.geist(17, 700),
                            ),
                          ),
                          for (final item in entries.where(
                            (item) => group(item) == label,
                          ))
                            SizeMotion(
                              key: ValueKey(item.key),
                              child: Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _InboxRow(
                                  item: item,
                                  kind: inbox._kinds[item.key] ?? 'general',
                                  read: inbox._read.contains(item.key),
                                  open: opened == item.key,
                                  slide: (open) => setState(
                                    () => opened = open ? item.key : null,
                                  ),
                                  onTap: () => visit(item),
                                  onRemove: () => remove(item),
                                ),
                              ),
                            ),
                        ],
                      if (inbox.more)
                        TextButton(
                          onPressed: inbox._request == null
                              ? inbox.loadMore
                              : null,
                          child: Text(trCopy(context, 'Load more')),
                        ),
                      if (inbox._services.discovery case final api?)
                        if (api.signedIn)
                          ListenableBuilder(
                            listenable: api,
                            builder: (context, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 20),
                                Text(
                                  trCopy(context, 'Fare alerts'),
                                  style: t.title2,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  trCopy(
                                    context,
                                    api.watches.isEmpty
                                        ? 'No fare alerts yet.'
                                        : 'Fare changes of 5% or more appear in Notifications.',
                                  ),
                                  style: t.caption,
                                ),
                                for (final watch in api.watches)
                                  ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    title: Text(
                                      '${watch.origin} → ${watch.destination}',
                                    ),
                                    subtitle: Text(
                                      [
                                        watch.startDate,
                                        ?watch.endDate,
                                        watch.cabin.replaceAll('_', ' '),
                                        '${watch.guests}',
                                      ].join(' · '),
                                    ),
                                    trailing: IconButton(
                                      tooltip: trCopy(context, 'Stop watching'),
                                      icon: const TravelIcon(TravelIcons.close),
                                      onPressed: () async {
                                        if (!await api.unwatch(watch.id) &&
                                            context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                trCopy(
                                                  context,
                                                  'Couldn’t update. Please retry.',
                                                ),
                                              ),
                                            ),
                                          );
                                        }
                                      },
                                    ),
                                    onTap: () {
                                      inbox.selectedWatch = watch;
                                      Navigator.pop(context, 'fares');
                                    },
                                  ),
                              ],
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
