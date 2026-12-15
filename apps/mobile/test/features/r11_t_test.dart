// Round R11, lane T (PM decision 135 (7)): the C-5 surfaces join the
// RetryWait surface tests, and a source scan proves every countdown line is
// drawn under the ended-room rule.
//
// (a) C-5. For each held action a Retry-After wait can hold, and that the
//     R10 surface table (r10_s_test.dart) did not cover: the sign-in sheet's
//     held primary (then a 401), the My Trips list failure, the pending
//     purchase panel's Retry same purchase, the receipt's Review
//     cancellation, the saved details' remove notice and the details
//     editor's Save. Each surface is checked
//     - during the wait: the countdown shows and is read as "Retry paused";
//     - when it ends: the line keeps its room, empty, not announced and not
//       read, no new sentence, and nothing on the page moves;
//     - after the held action runs again and succeeds: the room is gone;
//     - after it runs again and fails without Retry-After (a new notice):
//       no room, and the action can run again at once;
//     on TargetPlatform.iOS and TargetPlatform.android at 100% and 200% and
//     on iOS at AX5 (312%), with animations on and with disableAnimations.
// (b) Every WaitLine in lib is drawn through RetryWait, except the two
//     listed below with their reason, and each of those takes its ended
//     room only from the gate's endedFrom (null unless the wait ended), so
//     a new countdown cannot skip the ended-room rule (PM decision 134 (1),
//     FAB-2 and FAM-4).
import 'dart:io';

import 'package:djl_contracts/djl_contracts.dart';
import 'package:djl_travel/app/travel_app.dart';
import 'package:djl_travel/core/app_router.dart';
import 'package:djl_travel/core/app_services.dart';
import 'package:djl_travel/core/travel_failure.dart';
import 'package:djl_travel/features/account/presentation/pages/saved_details_page.dart';
import 'package:djl_travel/features/account/presentation/pages/sign_in_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/receipt_page.dart';
import 'package:djl_travel/features/trips/presentation/pages/trips_page.dart';
import 'package:djl_travel/features/trips/presentation/widgets/cancellation_sheet.dart';
import 'package:djl_travel/features/trips/presentation/widgets/receipt_parts.dart'
    show FailureNotice;
import 'package:djl_travel/ui/ui.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import '../goldens/harness.dart' show loadBrandFonts;
import '../support/fake_transport.dart';
import '../support/fakes.dart';
import '../support/finders.dart' show field;
import '../support/fixtures.dart';
import 'trips/trip_fixtures.dart';

/// A golden device's screen: logical size, safe areas and platform.
class _Device {
  const _Device(this.name, this.size, this.top, this.bottom, this.platform);

  final String name;
  final Size size;
  final double top;
  final double bottom;
  final TargetPlatform platform;

  bool get ios => platform == TargetPlatform.iOS;
}

const _iPhone = _Device('iOS', Size(402, 874), 62, 34, TargetPlatform.iOS);
const _android = _Device(
  'Android',
  Size(411, 914),
  36,
  24,
  TargetPlatform.android,
);
const _devices = [_iPhone, _android];

/// 100% and 200% on both platforms, and AX5 (312%) on the iPhone.
List<double> _scales(_Device device) => [1, 2, if (device.ios) 3.12];

String _pct(double scale) => '${(scale * 100).round()}%';

String _motion(bool reduced) => 'animations ${reduced ? 'off' : 'on'}';

/// A 429 with a Retry-After of [seconds].
TravelFailure _limited(int seconds) => TravelFailure.fromResponse(429, {
  'error': {'code': 'RATE_LIMITED', 'message': 'x'},
}, retryAfter: '$seconds');

/// A failure the held action can repeat at once: no Retry-After.
const _busy = TravelFailure('service_busy', status: 503);

/// What the held action answers when it runs again after the wait.
enum _Then { succeeds, failsWithoutWait }

/// The app as these tests drive it: the production router, the app's theme
/// and the reader's motion setting.
class _App extends StatelessWidget {
  const _App({
    required this.services,
    required this.home,
    required this.platform,
    required this.reduced,
    super.key,
  });

  final AppServices services;
  final Widget home;
  final TargetPlatform platform;
  final bool reduced;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: MaterialApp(
      theme: travelAppTheme(platform: platform),
      onGenerateRoute: AppRouter.onGenerateRoute,
      onUnknownRoute: AppRouter.onUnknownRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(supportsAnnounce: true, disableAnimations: reduced),
        child: child!,
      ),
      home: home,
    ),
  );
}

void _view(WidgetTester tester, _Device device, double scale) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = device.size;
  final padding = FakeViewPadding(top: device.top, bottom: device.bottom);
  tester.view.padding = padding;
  tester.view.viewPadding = padding;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _pumpApp(
  WidgetTester tester,
  _Device device,
  AppServices services,
  Widget home, {
  required bool reduced,
}) async {
  await tester.pumpWidget(
    _App(
      key: UniqueKey(),
      services: services,
      platform: device.platform,
      reduced: reduced,
      home: home,
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _push(
  WidgetTester tester,
  _Device device,
  AppServices services,
  AppRoute<Object?> route, {
  required bool reduced,
}) async {
  await _pumpApp(
    tester,
    device,
    services,
    const Scaffold(body: Center(child: Text('Under the page'))),
    reduced: reduced,
  );
  AppNavigator.push(tester.element(find.text('Under the page')), route);
  await tester.pumpAndSettle();
}

Finder _downScroll() => find
    .byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.down,
    )
    .hitTestable()
    .last;

/// Taps [finder] once it is in view. With [settle] false (a tap that starts
/// a wait) it pumps 800 ms of frames instead of settling: a drain inside a
/// held action animates for the whole wait.
Future<void> _tapVisible(
  WidgetTester tester,
  Finder finder, {
  bool settle = true,
}) async {
  if (finder.evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 200, scrollable: _downScroll());
  }
  await tester.ensureVisible(finder.last);
  await tester.pumpAndSettle();
  await tester.tap(finder.last, warnIfMissed: false);
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await _frames(tester);
  }
}

/// 800 ms of frames: long enough for a sheet, dialog or notice to finish
/// its transition, short of the 12-second wait's first second.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Whether the control labelled [label] can run now.
bool _enabled(WidgetTester tester, String label) {
  final pill = find.ancestor(
    of: find.text(label),
    matching: find.byType(DjlPill),
  );
  if (pill.evaluate().isNotEmpty) {
    return tester.widget<DjlPill>(pill.first).onPressed != null;
  }
  final retry = find.ancestor(
    of: find.text(label),
    matching: find.byType(NoticeRetry),
  );
  if (retry.evaluate().isNotEmpty) {
    return tester.widget<NoticeRetry>(retry.first).onPressed != null;
  }
  final button = find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
  );
  return tester.widget<ButtonStyleButton>(button.first).onPressed != null;
}

/// One surface: how to open it with a 12-second wait running, and how the
/// held action runs again and what is checked after it.
class _Held {
  _Held({
    required this.action,
    required this.succeeded,
    required this.failed,
    this.beforeRetry,
  });

  /// The held action's label.
  final String action;

  /// Run before the held action is tapped again (the sign-in sheet clears
  /// the password after a failed attempt).
  final Future<void> Function(WidgetTester tester)? beforeRetry;

  /// Checks once the action ran again and succeeded.
  final void Function(WidgetTester tester, String when) succeeded;

  /// Checks once it ran again and failed without Retry-After.
  final void Function(WidgetTester tester, String when) failed;
}

typedef _Open =
    Future<_Held> Function(
      WidgetTester tester,
      _Device device,
      bool reduced,
      _Then then,
    );

/// An answer that throws a 12-second wait first, then [then].
Future<T> Function() _script<T>(_Then then, T Function() success) {
  var calls = 0;
  return () async {
    if (calls++ == 0) throw _limited(12);
    if (then == _Then.failsWithoutWait) throw _busy;
    return success();
  };
}

const _email = 'traveler@example.com';
const _password = 'harbour lantern pebble';

const _saved = Account(
  saved: true,
  name: 'Example Traveler',
  email: 'traveler@example.com',
);

/// The busy notice's sentence.
final _busySentence = errorMessage(_busy);

final _surfaces = <String, _Open>{
  'the sign-in sheet, its held primary (then a 401)':
      (tester, device, reduced, then) async {
        final transport = FakeTransport();
        final session = await testSession(transport: transport);
        var calls = 0;
        transport.on('POST', '/v1/session/password', (_) {
          if (calls++ == 0) throw _limited(12);
          if (then == _Then.failsWithoutWait) {
            throw TravelFailure.fromResponse(401, {
              'error': {
                'code': 'SESSION_UNAVAILABLE',
                'message': 'Check your email and password, then try again.',
              },
            });
          }
          return sessionJson('traveler_A');
        });
        await _push(
          tester,
          device,
          testServices(session),
          const SignInRoute(),
          reduced: reduced,
        );
        Future<void> fill(WidgetTester tester) async {
          await tester.enterText(field('Email'), _email);
          await tester.enterText(field('Password'), _password);
          await tester.pump();
        }

        await fill(tester);
        await _tapVisible(
          tester,
          find.text('Sign in with email'),
          settle: false,
        );
        return _Held(
          action: 'Sign in with email',
          beforeRetry: fill,
          succeeded: (tester, when) {
            expect(session.alias, 'traveler_A', reason: when);
            expect(find.byType(SignInPage), findsNothing, reason: when);
          },
          failed: (tester, when) {
            expect(session.alias, isNull, reason: when);
            expect(
              find.text('Check your email and password, then try again.'),
              findsOneWidget,
              reason: when,
            );
            expect(_enabled(tester, 'Sign in with email'), isTrue);
          },
        );
      },
  'My Trips, the list failure': (tester, device, reduced, then) async {
    final session = await testSession(signedInAs: 'traveler_A');
    final list = _script(
      then,
      () => TripPage(items: ledgerTrips(), nextCursor: null),
    );
    final trips = FakeTripsRepository(onList: (_) => list());
    await _pumpApp(
      tester,
      device,
      testServices(session, trips: trips),
      Scaffold(
        body: SafeArea(
          child: TripsPage(
            session: session,
            repository: trips,
            displayed: true,
          ),
        ),
      ),
      reduced: reduced,
    );
    expect(find.byType(FailureNotice), findsOneWidget);
    return _Held(
      action: 'Retry',
      succeeded: (tester, when) {
        expect(find.byType(FailureNotice), findsNothing, reason: when);
        expect(trips.cursors, hasLength(2), reason: when);
      },
      failed: (tester, when) {
        expect(find.text(_busySentence), findsOneWidget, reason: when);
        expect(_enabled(tester, 'Retry'), isTrue, reason: when);
      },
    );
  },
  'My Trips, the pending purchase panel\'s Retry same purchase':
      (tester, device, reduced, then) async {
        final transport = FakeTransport();
        final session = await sessionWithPendingPurchase(transport: transport);
        var calls = 0;
        transport.on('POST', '/v1/bookings', (_) {
          if (calls++ == 0) {
            throw const TravelFailure(
              'rate_limited',
              status: 429,
              retryAfter: Duration(seconds: 12),
            );
          }
          if (then == _Then.failsWithoutWait) {
            throw const TravelFailure(
              'service_busy',
              status: 503,
              uncertain: true,
            );
          }
          return stayTrip().toJson();
        });
        final trips = FakeTripsRepository(
          onList: (_) async => const TripPage(items: [], nextCursor: null),
        );
        await _pumpApp(
          tester,
          device,
          testServices(session, trips: trips),
          Scaffold(
            body: SafeArea(
              child: TripsPage(
                session: session,
                repository: trips,
                displayed: true,
              ),
            ),
          ),
          reduced: reduced,
        );
        await _tapVisible(
          tester,
          find.text('Retry same purchase'),
          settle: false,
        );
        expect(session.pendingPurchase, isNotNull);
        return _Held(
          action: 'Retry same purchase',
          succeeded: (tester, when) {
            expect(session.pendingPurchase, isNull, reason: when);
            expect(find.byType(ReceiptPage), findsOneWidget, reason: when);
          },
          failed: (tester, when) {
            expect(session.pendingPurchase, isNotNull, reason: when);
            expect(
              find.text('Retry same purchase', skipOffstage: false),
              findsOneWidget,
              reason: when,
            );
            expect(_enabled(tester, 'Retry same purchase'), isTrue);
          },
        );
      },
  'the receipt, Review cancellation': (tester, device, reduced, then) async {
    final quote = _script(then, stayQuote);
    final services = testServices(
      await testSession(signedInAs: 'traveler_A'),
      trips: FakeTripsRepository(
        onGet: (_) async => stayTrip(),
        onCancellationQuote: (_) => quote(),
      ),
    );
    await _push(
      tester,
      device,
      services,
      ReceiptRoute(stayTrip()),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Review cancellation'), settle: false);
    expect(find.byType(CancellationSheet), findsNothing);
    return _Held(
      action: 'Review cancellation',
      succeeded: (tester, when) {
        expect(find.byType(CancellationSheet), findsOneWidget, reason: when);
      },
      failed: (tester, when) {
        expect(find.byType(CancellationSheet), findsNothing, reason: when);
        expect(find.text(_busySentence), findsOneWidget, reason: when);
        expect(_enabled(tester, 'Review cancellation'), isTrue);
      },
    );
  },
  'saved details, the remove notice': (tester, device, reduced, then) async {
    final account = FakeAccountRepository(
      onLoad: () async => _saved,
      onRemove: _script(then, () => const Account(saved: false)),
    );
    await _push(
      tester,
      device,
      testServices(
        await testSession(signedInAs: 'traveler_A'),
        account: account,
      ),
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Remove saved details'));
    await tester.tap(
      find.descendant(
        of: find.byWidgetPredicate(
          (widget) => widget is AlertDialog || widget is CupertinoActionSheet,
        ),
        matching: find.text('Remove'),
      ),
    );
    await _frames(tester);
    expect(account.removes, 1);
    return _Held(
      action: 'Retry removing details',
      succeeded: (tester, when) {
        expect(account.removes, 2, reason: when);
        expect(find.text('Retry removing details'), findsNothing);
        expect(find.text('Add traveler details'), findsOneWidget);
      },
      failed: (tester, when) {
        expect(find.text(_busySentence), findsOneWidget, reason: when);
        expect(_enabled(tester, 'Retry removing details'), isTrue);
      },
    );
  },
  'saved details, the editor\'s Save': (tester, device, reduced, then) async {
    final save = _script(then, () => _saved);
    final account = FakeAccountRepository(
      onLoad: () async => _saved,
      onSave: (_, _) => save(),
    );
    await _push(
      tester,
      device,
      testServices(
        await testSession(signedInAs: 'traveler_A'),
        account: account,
      ),
      const SavedDetailsRoute(),
      reduced: reduced,
    );
    await _tapVisible(tester, find.text('Edit'));
    expect(find.byType(SavedDetailsEditor), findsOneWidget);
    await _tapVisible(
      tester,
      find.text('Save traveler details'),
      settle: false,
    );
    expect(account.saves, hasLength(1));
    return _Held(
      action: 'Save traveler details',
      succeeded: (tester, when) {
        expect(account.saves, hasLength(2), reason: when);
        expect(find.byType(SavedDetailsEditor), findsNothing, reason: when);
      },
      failed: (tester, when) {
        expect(find.byType(SavedDetailsEditor), findsOneWidget, reason: when);
        expect(find.text(_busySentence), findsOneWidget, reason: when);
        expect(_enabled(tester, 'Save traveler details'), isTrue);
      },
    );
  },
};

/// Where everything on screen sits: every notice, card, pill and button
/// (its rect), and every line of text outside the countdown line (its words
/// and top left). Equal before and after the countdown ends means nothing
/// moved and no holder changed size.
List<String> _layout(WidgetTester tester) {
  final placed = <String>[];
  String rect(RenderBox box) {
    final at = box.localToGlobal(Offset.zero);
    return '(${at.dx.toStringAsFixed(2)}, ${at.dy.toStringAsFixed(2)}) '
        '${box.size.width.toStringAsFixed(2)} x '
        '${box.size.height.toStringAsFixed(2)}';
  }

  for (final type in const [InlineNotice, StatusCard, DjlPill, FilledButton]) {
    for (final element in find.byType(type).evaluate()) {
      final box = element.renderObject;
      if (box is RenderBox && box.attached && box.hasSize) {
        placed.add('$type ${rect(box)}');
      }
    }
  }
  for (final element in find.byType(RichText).evaluate()) {
    if (element.findAncestorWidgetOfExactType<WaitLine>() != null) continue;
    final box = element.renderObject;
    if (box is! RenderBox || !box.attached || !box.hasSize) continue;
    final at = box.localToGlobal(Offset.zero);
    placed.add(
      '"${(element.widget as RichText).text.toPlainText()}" at '
      '(${at.dx.toStringAsFixed(2)}, ${at.dy.toStringAsFixed(2)})',
    );
  }
  return placed;
}

/// Scrolls the countdown into view where the page builds it lazily or
/// below the fold.
Future<void> _reveal(WidgetTester tester) async {
  final line = find.byType(WaitLine);
  if (line.evaluate().isEmpty) {
    await tester.scrollUntilVisible(line, 100, scrollable: _downScroll());
  }
  await tester.ensureVisible(line.first);
  await tester.pump();
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(minutes: 3));
}

/// Every place lib builds a WaitLine: `WaitLine(`, `WaitLine.ended(` or a
/// tear-off, outside comments, as 'path:line kind argument'. The class's own
/// constructors (their parameters start with `this.`) are not counted.
List<({String path, int line, String kind, String argument})> waitLineSites(
  Directory lib,
) {
  final sites = <({String path, int line, String kind, String argument})>[];
  final files =
      lib
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  final comment = RegExp(r'(^|[\s;,(){}\[\]])//.*$', multiLine: true);
  final call = RegExp(r'\bWaitLine(\.(ended|new))?\s*\(\s*([^,)\s]*)');
  final tearOff = RegExp(r'\bWaitLine\.(ended|new)\b(?!\s*\()');
  for (final file in files) {
    final code = file.readAsStringSync().replaceAllMapped(
      comment,
      (match) => match[1]!,
    );
    final path = file.absolute.path.substring(
      lib.absolute.parent.path.length + 1,
    );
    int lineOf(int offset) =>
        '\n'.allMatches(code.substring(0, offset)).length + 1;
    for (final match in call.allMatches(code)) {
      final argument = match[3]!;
      if (argument.startsWith('this.')) continue;
      sites.add((
        path: path,
        line: lineOf(match.start),
        kind: match[2] ?? 'live',
        argument: argument,
      ));
    }
    for (final match in tearOff.allMatches(code)) {
      sites.add((
        path: path,
        line: lineOf(match.start),
        kind: 'tear-off ${match[1]}',
        argument: '',
      ));
    }
  }
  return sites;
}

/// Where a countdown line may be built outside RetryWait, and why. Each
/// draws the same three states RetryWait does from one RetryGate: the live
/// countdown from `waitMessage`, the ended room from `endedFrom` (null
/// unless the gate says the wait ended, and released when the held action
/// runs again or fails without a wait), and nothing otherwise.
const waitLineExceptions = {
  // RetryWait itself.
  'lib/shared/widgets/retry_wait.dart':
      'RetryWait: the one widget that draws a gate\'s countdown and its '
      'ended room.',
  // The price stub's footnote under the held Pay or Retry same purchase.
  'lib/features/checkout/presentation/pages/checkout_page.dart':
      'The price stub takes its footnote as null or a line: it pads itself '
      'and sets the line\'s tone (WaitLineTone) by whether there is one, so '
      'the footnote must be null while nothing waits, never a zero-height '
      'RetryWait. _waitNote builds the line from _retry.waitMessage and the '
      'ended room from _retry.endedFrom.',
  // The saved details' load notice.
  'lib/features/account/presentation/pages/saved_details_page.dart':
      'The load notice\'s footer is null or a line: InlineNotice sets a gap '
      'above a footer and moves Retry under it, and the failed re-read '
      'builds the body twice with one countdown (the RetryWait at the foot '
      'of the page belongs to removing). The footer is built from '
      '_retry.waitMessage and the ended room from _retry.endedFrom.',
};

/// [file]'s code with its line comments blanked, as [waitLineSites] reads it.
String _codeOf(File file) => file.readAsStringSync().replaceAllMapped(
  RegExp(r'(^|[\s;,(){}\[\]])//.*$', multiLine: true),
  (match) => match[1]!,
);

/// The sites that break the rule: outside RetryWait and the exceptions, a
/// tear-off anywhere but RetryWait, or an exception whose line is not fed
/// from one gate in the scope that builds it: the nearest declaration of
/// its ended room before it must read a gate's `endedFrom` (its live line
/// the gate's `waitMessage`) in a block still open where the line is built,
/// and the live line and the ended room of a file must read the same gate.
List<String> waitLineViolations(Directory lib) {
  final violations = <String>[];
  final gates = <String, Map<String, String>>{};
  for (final site in waitLineSites(lib)) {
    final where = '${site.path}:${site.line} WaitLine ${site.kind}';
    if (site.path == 'lib/shared/widgets/retry_wait.dart') continue;
    if (!waitLineExceptions.containsKey(site.path)) {
      violations.add('$where: not drawn through RetryWait');
      continue;
    }
    if (site.kind.startsWith('tear-off')) {
      violations.add('$where: a tear-off can be called from anywhere');
      continue;
    }
    final code = _codeOf(File('${lib.absolute.parent.path}/${site.path}'));
    final feeds = site.kind == 'ended' ? 'endedFrom' : 'waitMessage';
    final what = site.kind == 'ended' ? 'ended room' : 'countdown';
    final notFed =
        '$where: its $what ("${site.argument}") is not read from a gate\'s '
        '$feeds';
    if (!RegExp(r'^[_A-Za-z]\w*$').hasMatch(site.argument)) {
      violations.add(notFed);
      continue;
    }
    // The site: its line's first `WaitLine`.
    var at = 0;
    for (var line = 1; line < site.line; line++) {
      at = code.indexOf('\n', at) + 1;
    }
    at = code.indexOf('WaitLine', at);
    final name = RegExp.escape(site.argument);
    // The nearest declaration of the argument before the site.
    final declarations = RegExp(
      '\\b(?:final|var|[A-Za-z_][\\w<>?]*)\\s+$name\\s*=(?!=)',
    ).allMatches(code.substring(0, at)).toList();
    final fed = RegExp('^final $name = ([_A-Za-z][\\w.]*)\\.$feeds;');
    final declaration = declarations.isEmpty ? null : declarations.last;
    final gate = declaration == null
        ? null
        : fed.firstMatch(code.substring(declaration.start))?[1];
    if (declaration == null || gate == null) {
      violations.add(notFed);
      continue;
    }
    // Still in scope where the line is built: no block the declaration
    // sits in closes before it.
    var depth = 0;
    var open = true;
    for (final char in code.substring(declaration.end, at).split('')) {
      if (char == '{') depth++;
      if (char == '}' && --depth < 0) {
        open = false;
        break;
      }
    }
    if (!open) {
      violations.add(
        '$where: its $what ("${site.argument}") is declared in a block that '
        'has closed',
      );
      continue;
    }
    final read = gates.putIfAbsent(site.path, () => {});
    read[site.kind] = gate;
    if (read.values.toSet().length > 1) {
      violations.add(
        '$where: its live line and its ended room read different gates '
        '(${read.values.join(', ')})',
      );
    }
  }
  return violations;
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  // -------------------------------------------------------------------------
  // (a) C-5: the RetryWait surfaces R10 did not cover.
  // -------------------------------------------------------------------------
  group('135 (7) C-5: an ended countdown keeps its room, empty and silent; '
      'it goes once the held action runs again', () {
    for (final MapEntry(key: name, value: open) in _surfaces.entries) {
      for (final device in _devices) {
        for (final scale in _scales(device)) {
          testWidgets('$name: ${device.name} at ${_pct(scale)}, animations on '
              'and off', (tester) async {
            await tester.runAsync(loadBrandFonts);
            _view(tester, device, scale);
            final semantics = tester.ensureSemantics();
            for (final reduced in const [false, true]) {
              for (final then in _Then.values) {
                final when = '${_motion(reduced)}, then ${then.name}';
                final held = await open(tester, device, reduced, then);
                await _reveal(tester);

                // During the wait: the countdown, read as "Retry paused",
                // and the action held.
                final counting = find.byWidgetPredicate(
                  (widget) => widget is WaitLine && !widget.ended,
                );
                expect(counting, findsOneWidget, reason: when);
                expect(
                  find.textContaining(
                    RegExp(r'Try again in \d+\s+seconds\.'),
                    findRichText: true,
                  ),
                  findsWidgets,
                  reason: when,
                );
                expect(
                  find.bySemanticsLabel(retryPausedLabel),
                  findsWidgets,
                  reason: when,
                );
                expect(_enabled(tester, held.action), isFalse, reason: when);
                final before = _layout(tester);
                final line = tester.getSize(find.byType(WaitLine));
                for (var second = 0; second < 12; second++) {
                  await tester.pump(const Duration(seconds: 1));
                }
                tester.takeAnnouncements();
                await tester.pump(const Duration(seconds: 1));
                await tester.pump(const Duration(milliseconds: 600));

                // The wait is over: the room stays, empty, not announced and
                // not read; no new sentence; nothing moved.
                expect(counting, findsNothing, reason: when);
                expect(
                  find.byWidgetPredicate((w) => w is WaitLine && w.ended),
                  findsOneWidget,
                  reason: when,
                );
                expect(
                  tester.getSize(find.byType(WaitLine)),
                  line,
                  reason: when,
                );
                expect(_layout(tester), before, reason: when);
                expect(
                  find.textContaining(
                    RegExp(r'Try again|\d+.(seconds?|minutes?)\b'),
                    findRichText: true,
                  ),
                  findsNothing,
                  reason: when,
                );
                expect(
                  find.bySemanticsLabel(retryPausedLabel),
                  findsNothing,
                  reason: when,
                );
                expect(
                  tester.takeAnnouncements().map((a) => a.message),
                  isEmpty,
                  reason: when,
                );
                expect(_enabled(tester, held.action), isTrue, reason: when);

                // The held action runs again.
                await held.beforeRetry?.call(tester);
                await _tapVisible(tester, find.text(held.action));
                // Its room is gone, whether it succeeded or failed again
                // without a wait (a new notice).
                expect(
                  find.byType(WaitLine, skipOffstage: false),
                  findsNothing,
                  reason: when,
                );
                switch (then) {
                  case _Then.succeeds:
                    held.succeeded(tester, when);
                  case _Then.failsWithoutWait:
                    held.failed(tester, when);
                }
                expect(tester.takeException(), isNull, reason: when);
                await _close(tester);
              }
            }
            semantics.dispose();
          }, variant: TargetPlatformVariant.only(device.platform));
        }
      }
    }
  });

  // -------------------------------------------------------------------------
  // (b) Every WaitLine is drawn under the ended-room rule.
  // -------------------------------------------------------------------------
  group('135 (7): every WaitLine in lib is drawn through RetryWait or a '
      'listed exception fed by its gate', () {
    test('no WaitLine skips the ended-room rule', () {
      expect(
        waitLineViolations(Directory('lib')),
        isEmpty,
        reason:
            'A countdown line is drawn through RetryWait, which keeps the '
            'ended room only while the gate says the wait ended (PM decision '
            '134 (1), FAB-2 and FAM-4). Add a new exception only with its '
            'reason, fed from the gate\'s waitMessage and endedFrom.',
      );
    });

    test('the exceptions are the sites lib has: none is stale', () {
      final sites = waitLineSites(Directory('lib'));
      expect({
        for (final site in sites) site.path,
      }, waitLineExceptions.keys.toSet());
      expect(
        [
          for (final site in sites)
            '${site.path} ${site.kind} ${site.argument}',
        ],
        unorderedEquals([
          'lib/features/account/presentation/pages/saved_details_page.dart '
              'live wait',
          'lib/features/account/presentation/pages/saved_details_page.dart '
              'ended ended',
          'lib/features/checkout/presentation/pages/checkout_page.dart '
              'live message',
          'lib/features/checkout/presentation/pages/checkout_page.dart '
              'ended ended',
          'lib/shared/widgets/retry_wait.dart live message',
          'lib/shared/widgets/retry_wait.dart ended _started.last',
        ]),
      );
    });

    test('the scan finds a countdown drawn around RetryWait', () {
      final root = Directory.systemTemp.createTempSync('r11t_scan');
      addTearDown(() => root.deleteSync(recursive: true));
      final lib = Directory('${root.path}/lib')..createSync();
      void write(String path, String code) => File('${lib.path}/$path')
        ..createSync(recursive: true)
        ..writeAsStringSync(code);
      write('shared/widgets/retry_wait.dart', r'''
class RetryWait {
  Widget build() => gate.ended
      ? WaitLine.ended(_started.last)
      : WaitLine(message, announce: widget.announce);
}
''');
      // A new countdown drawn straight from the gate: it would collapse,
      // or keep its room for ever, at the end of the wait.
      write('features/new/new_page.dart', r'''
// WaitLine(in a comment) is not a site.
Widget notice() => InlineNotice(
  'Too many attempts.',
  footer: WaitLine(_retry.waitMessage!),
);
final draw = WaitLine.new;
''');
      // A listed exception whose ended room is not the gate's.
      write('features/checkout/presentation/pages/checkout_page.dart', r'''
Widget? _waitNote() {
  final message = _retry.waitMessage;
  final ended = _lastMessage;
  if (message == null) return ended == null ? null : WaitLine.ended(ended);
  return WaitLine(message);
}
''');
      expect(waitLineViolations(lib), [
        'lib/features/checkout/presentation/pages/checkout_page.dart:4 '
            'WaitLine ended: its ended room ("ended") is not read from a '
            'gate\'s endedFrom',
        'lib/features/new/new_page.dart:4 WaitLine live: not drawn through '
            'RetryWait',
        'lib/features/new/new_page.dart:6 WaitLine tear-off new: not drawn '
            'through RetryWait',
      ]);
    });

    // R11-REV-5: an exception's line is tied to the gate in the scope that
    // builds it, not to any line of the file.
    test('the scan ties an exception\'s line to one gate in its own scope', () {
      Directory lib(Map<String, String> files) {
        final root = Directory.systemTemp.createTempSync('r11t_scope');
        addTearDown(() => root.deleteSync(recursive: true));
        final lib = Directory('${root.path}/lib')..createSync();
        for (final MapEntry(key: path, value: code) in files.entries) {
          File('${lib.path}/$path')
            ..createSync(recursive: true)
            ..writeAsStringSync(code);
        }
        return lib;
      }

      const saved =
          'features/account/presentation/pages/saved_details_page.dart';
      const checkout =
          'features/checkout/presentation/pages/checkout_page.dart';
      // A second gate's endedFrom elsewhere in the file, after a line whose
      // ended room is not a gate's; and an ended room read in a block that
      // has closed (the line reads a field of the same name).
      expect(
        waitLineViolations(
          lib({
            saved: r'''
Widget? _footer() {
  final wait = _retry.waitMessage;
  final ended = _lastEnded;
  return wait != null
      ? WaitLine(wait)
      : ended != null
      ? WaitLine.ended(ended)
      : null;
}

Widget? _remove() {
  final ended = _removeGate.endedFrom;
  return null;
}
''',
            checkout: r'''
void _remember() {
  final ended = _retry.endedFrom;
  _keep(ended);
}

Widget? _waitNote() {
  final message = _retry.waitMessage;
  return message == null ? WaitLine.ended(ended) : WaitLine(message);
}
''',
          }),
        ),
        [
          'lib/$saved:7 WaitLine ended: its ended room ("ended") is not read '
              'from a gate\'s endedFrom',
          'lib/$checkout:8 WaitLine ended: its ended room ("ended") is '
              'declared in a block that has closed',
        ],
      );
      // The live line and the ended room of one stub read two gates.
      expect(
        waitLineViolations(
          lib({
            checkout: r'''
Widget? _waitNote() {
  final message = _retry.waitMessage;
  final ended = _purchase.endedFrom;
  if (message == null) return ended == null ? null : WaitLine.ended(ended);
  return WaitLine(message);
}
''',
          }),
        ),
        [
          'lib/$checkout:5 WaitLine live: its live line and its ended room '
              'read different gates (_purchase, _retry)',
        ],
      );
    });
  });
}
