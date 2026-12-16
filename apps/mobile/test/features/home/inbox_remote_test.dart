// The Home inbox backed by the server (discovery enabled): pages and Load
// more, grouping by day, read and read-all, removal with undo and its
// commit, failures with Retry, fare alerts, and the reset on sign-out.

import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/core/traveler_session.dart';
import 'package:djl_travel/features/home/presentation/pages/home_inbox.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_transport.dart';
import '../../support/fakes.dart';

Map<String, dynamic> _item(
  String id, {
  String kind = 'booking',
  String title = 'Booking confirmed',
  String detail = 'Coal Harbour House',
  String createdAt = '2027-01-07T15:00:00Z',
  bool read = false,
  String target = 'saved',
  String? resourceId,
}) => {
  'id': id,
  'kind': kind,
  'title': title,
  'detail': detail,
  'target': target,
  'resourceId': resourceId,
  'createdAt': createdAt,
  'read': read,
};

void main() {
  late FakeTransport t;
  late TravelerSession session;
  late AppServices services;
  late HomeInboxController inbox;
  late List<Map<String, dynamic>> first;
  late List<Map<String, dynamic>> second;
  late int unread;
  late bool failList;
  late bool failChange;
  late List<Map<String, dynamic>> watches;

  Future<void> pump(WidgetTester tester, {String? signedInAs}) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(420, 2400);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    failList = failChange = false;
    t = FakeTransport()
      ..on(
        'POST',
        '/v1/guest-sessions',
        (_) => {
          'token': 'synthetic-guest',
          'expiresAt': '2099-01-01T00:00:00Z',
        },
      )
      ..on('GET', '/v1/notifications', (r) {
        if (failList) throw const TravelFailure('offline');
        final more = r.uri.queryParameters['cursor'] == 'page-2';
        return {
          'items': more ? second : first,
          'nextCursor': more || second.isEmpty ? null : 'page-2',
          'unreadCount': unread,
        };
      })
      ..on('PUT', '/v1/notifications/n1/read', (_) {
        if (failChange) throw const TravelFailure('offline');
        unread--;
        return {'unreadCount': unread};
      })
      ..on('POST', '/v1/notifications/read-all', (_) {
        if (failChange) throw const TravelFailure('offline');
        unread = 0;
        return {'unreadCount': 0};
      })
      ..on('DELETE', '/v1/notifications/n2', (_) {
        if (failChange) throw const TravelFailure('offline');
        unread = 0;
        return {'unreadCount': unread};
      })
      ..on('GET', '/v1/favorites', (_) => {'items': []})
      ..on('GET', '/v1/preferences', (_) => {'syncHistory': false})
      ..on('GET', '/v1/fare-watches', (_) => {'items': watches})
      ..on('DELETE', '/v1/fare-watches/w1', (_) {
        if (failChange) throw const TravelFailure('offline');
        watches = [];
        return {'items': watches};
      })
      ..on('DELETE', '/v1/session', (_) => <String, dynamic>{});
    session = await testSession(transport: t, signedInAs: signedInAs);
    services = AppServices.live(
      session,
      enableDiscovery: true,
      clock: () => DateTime.utc(2027, 1, 7, 18),
    );
    addTearDown(() => services.discovery!.dispose());
    await services.discovery!.refreshAccount();
    inbox = HomeInboxController(services);
    addTearDown(inbox.dispose);
    await tester.pumpWidget(
      TestApp(
        services: services,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () async {
                  final target = await Navigator.of(context).push<String>(
                    MaterialPageRoute(
                      builder: (_) => HomeInboxPage(controller: inbox),
                    ),
                  );
                  if (context.mounted && target != null) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text('went to $target')));
                  }
                },
                child: const Text('Open inbox'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open inbox'));
    await tester.pumpAndSettle();
  }

  setUp(() {
    first = [
      _item('n1'),
      _item(
        'n2',
        kind: 'saved',
        title: 'Destination saved',
        detail: 'banff national park',
        createdAt: '2027-01-06T15:00:00Z',
      ),
      _item(
        'n3',
        title: 'Fare changed',
        detail: 'YYZ → YVR',
        createdAt: '2027-01-04T15:00:00Z',
        read: true,
      ),
    ];
    second = [
      _item(
        'n4',
        title: 'Refund sent',
        detail: 'Air Meridian',
        createdAt: '2026-12-01T15:00:00Z',
        read: true,
      ),
    ];
    unread = 2;
    watches = [];
  });

  testWidgets('groups by day, title-cases saved places and pages with Load '
      'more', (tester) async {
    await pump(tester);
    expect(find.text('Notifications'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Earlier this week'), findsOneWidget);
    expect(find.text('Banff National Park'), findsOneWidget);
    expect(inbox.unread, 2);
    expect(inbox.more, isTrue);

    await tester.tap(find.text('Load more'));
    await tester.pumpAndSettle();
    expect(find.text('Older'), findsOneWidget);
    expect(find.text('Air Meridian'), findsOneWidget);
    expect(find.text('Load more'), findsNothing);
    expect(
      t.requests.where((r) => r.uri.queryParameters['cursor'] == 'page-2'),
      hasLength(1),
    );
    // Guest notification requests carry the guest identity only.
    for (final r in t.requests.where(
      (r) => r.uri.path == '/v1/notifications',
    )) {
      expect(r.headers['X-DJL-Guest'], 'synthetic-guest');
    }
  });

  testWidgets('opening an item marks it read on the server and returns its '
      'target', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Coal Harbour House'));
    await tester.pumpAndSettle();
    expect(find.text('went to saved'), findsOneWidget);
    expect(
      t.requests.where((r) => r.uri.path == '/v1/notifications/n1/read'),
      hasLength(1),
    );
    expect(inbox.unread, 1);
  });

  testWidgets('Mark all as read clears the count', (tester) async {
    await pump(tester);
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(inbox.unread, 0);
    expect(find.text('Mark all as read'), findsNothing);
  });

  testWidgets('a failed read says the inbox could not refresh, and Retry '
      'reloads it', (tester) async {
    await pump(tester);
    failChange = true;
    await tester.tap(find.text('Mark all as read'));
    await tester.pumpAndSettle();
    expect(inbox.failed, isTrue);
    expect(inbox.unread, 2);
    expect(find.text('Couldn’t refresh notifications.'), findsOneWidget);

    failChange = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t refresh notifications.'), findsNothing);
  });

  testWidgets('a failed single read keeps the item unread', (tester) async {
    await pump(tester);
    failChange = true;
    await tester.tap(find.text('Coal Harbour House'));
    await tester.pumpAndSettle();
    expect(find.text('went to saved'), findsOneWidget);
    expect(inbox.failed, isTrue);
    expect(inbox.unread, 2);
  });

  testWidgets('a list that does not load offers Retry', (tester) async {
    first = [];
    second = [];
    unread = 0;
    await pump(tester);
    expect(find.text('You’re all caught up'), findsOneWidget);
    failList = true;
    await inbox.refresh();
    await tester.pump();
    expect(find.text('Couldn’t refresh notifications.'), findsOneWidget);
  });

  testWidgets('a removed item can be undone; otherwise the server deletes '
      'it after five seconds', (tester) async {
    await pump(tester);
    await tester.drag(find.text('Banff National Park'), const Offset(-620, 0));
    await tester.pumpAndSettle();
    expect(find.text('Notification removed'), findsOneWidget);
    expect(find.text('Banff National Park'), findsNothing);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Banff National Park'), findsOneWidget);

    await tester.drag(find.text('Banff National Park'), const Offset(-620, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(
      t.requests.where(
        (r) => r.method == 'DELETE' && r.uri.path == '/v1/notifications/n2',
      ),
      hasLength(1),
    );
    expect(find.text('Banff National Park'), findsNothing);
  });

  testWidgets('a removal the server refuses brings the item back', (
    tester,
  ) async {
    await pump(tester);
    failChange = true;
    await tester.drag(find.text('Banff National Park'), const Offset(-620, 0));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(find.text('Banff National Park'), findsOneWidget);
    expect(inbox.failed, isTrue);
  });

  testWidgets('signed in: fare alerts list the watches, open fares, and '
      'stop watching', (tester) async {
    watches = [
      {
        'id': 'w1',
        'origin': 'YYZ',
        'destination': 'YVR',
        'startDate': '2027-02-01',
        'endDate': '2027-02-05',
        'cabin': 'premium_economy',
        'guests': 2,
      },
    ];
    await pump(tester, signedInAs: 'traveler_K3J9QX');
    expect(find.text('Fare alerts'), findsOneWidget);
    expect(
      find.text('Fare changes of 5% or more appear in Notifications.'),
      findsOneWidget,
    );
    expect(find.text('YYZ → YVR'), findsWidgets);
    expect(
      find.text('2027-02-01 · 2027-02-05 · premium economy · 2'),
      findsOneWidget,
    );

    failChange = true;
    await tester.tap(find.byTooltip('Stop watching'));
    await tester.pumpAndSettle();
    expect(find.text('Couldn’t update. Please retry.'), findsOneWidget);

    failChange = false;
    await tester.tap(find.byTooltip('Stop watching'));
    await tester.pumpAndSettle();
    expect(find.text('No fare alerts yet.'), findsOneWidget);
  });

  testWidgets('tapping a fare alert opens fares with that watch selected', (
    tester,
  ) async {
    watches = [
      {
        'id': 'w1',
        'origin': 'YYZ',
        'destination': 'YVR',
        'startDate': '2027-02-01',
        'cabin': 'economy',
        'guests': 1,
      },
    ];
    await pump(tester, signedInAs: 'traveler_K3J9QX');
    await tester.tap(find.text('2027-02-01 · economy · 1'));
    await tester.pumpAndSettle();
    expect(find.text('went to fares'), findsOneWidget);
    expect(inbox.selectedWatch?.id, 'w1');
  });

  testWidgets('signing out empties the inbox', (tester) async {
    await pump(tester, signedInAs: 'traveler_K3J9QX');
    expect(inbox.unread, 2);
    await session.signOut();
    await tester.pumpAndSettle();
    expect(inbox.unread, 0);
    expect(inbox.more, isFalse);
  });
}
