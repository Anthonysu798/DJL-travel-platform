import 'package:djl_travel/core/retry_gate.dart';
import 'package:djl_travel/core/travel_api.dart';
import 'package:djl_travel/shared/widgets/retry_wait.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// testWidgets runs in fake time, so tester.pump advances the countdown and a
// timer left running at the end fails the test.
void main() {
  testWidgets('holds for the Retry-After seconds, then allows a retry', (
    tester,
  ) async {
    final gate = RetryGate();
    var notified = 0;
    gate.addListener(() => notified++);
    expect(gate.waiting, isFalse);
    expect(gate.waitMessage, isNull);

    final held = gate.holdFor(
      const TravelFailure(
        'rate_limited',
        status: 429,
        retryAfter: Duration(seconds: 2),
      ),
    );
    expect(held, isTrue);
    expect(gate.waiting, isTrue);
    expect(gate.waitMessage, 'Try again in 2 seconds.');
    await tester.pump(const Duration(seconds: 1));
    expect(gate.waitMessage, 'Try again in 1 second.');
    await tester.pump(const Duration(seconds: 1));
    expect(gate.waiting, isFalse);
    expect(gate.secondsLeft, 0);
    expect(notified, 3);
    // The timer stops once the wait is over.
    await tester.pump(const Duration(seconds: 5));
    expect(notified, 3);
    gate.dispose();
  });

  test('failures without a hint, and other errors, do not hold', () {
    final gate = RetryGate();
    expect(gate.holdFor(const TravelFailure('rate_limited')), isFalse);
    expect(gate.holdFor(StateError('x')), isFalse);
    expect(gate.waiting, isFalse);
    gate.dispose();
  });

  testWidgets(
    'a new hold replaces the running one; sub-second waits round up',
    (tester) async {
      final gate = RetryGate()..hold(const Duration(seconds: 30));
      gate.hold(const Duration(milliseconds: 200));
      expect(gate.secondsLeft, 1);
      await tester.pump(const Duration(seconds: 1));
      expect(gate.waiting, isFalse);
      gate.dispose();
    },
  );

  testWidgets('dispose stops the countdown', (tester) async {
    final gate = RetryGate()..hold(const Duration(seconds: 10));
    gate.dispose();
    // No timer may still be pending when the test ends.
  });

  test('long waits are described in whole minutes, rounded up', () {
    expect(retryWaitText(1), 'Try again in 1 second.');
    expect(retryWaitText(59), 'Try again in 59 seconds.');
    expect(retryWaitText(60), 'Try again in 1 minute.');
    expect(retryWaitText(61), 'Try again in 2 minutes.');
    expect(retryWaitText(900), 'Try again in 15 minutes.');
  });

  // Regression: timers stop while the app is suspended or the phone sleeps,
  // so a 15-minute sign-in lock counted by ticks alone stayed locked long
  // after the server allowed a retry.
  testWidgets('the wall clock ends a wait that ticks missed while suspended', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 12, 7, 12);
    final gate = RetryGate(clock: () => now)
      ..hold(const Duration(seconds: 900));
    expect(gate.waitMessage, 'Try again in 15 minutes.');
    // The app comes back 20 minutes later; the next tick sees it.
    now = now.add(const Duration(minutes: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(gate.secondsLeft, lessThanOrEqualTo(1));
    await tester.pump(const Duration(seconds: 1));
    expect(gate.waiting, isFalse);
    gate.dispose();
  });

  testWidgets('a wall clock that stands still or runs back never shortens '
      'or lengthens the tick countdown', (tester) async {
    var now = DateTime.utc(2026, 12, 7, 12);
    final gate = RetryGate(clock: () => now)..hold(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(gate.secondsLeft, 2);
    now = now.subtract(const Duration(hours: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(gate.secondsLeft, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(gate.waiting, isFalse);
    gate.dispose();
  });

  // Regression: the countdown sat in a live region whose label changed every
  // second, so TalkBack and VoiceOver announced (and VoiceOver refocused) it
  // once a second for the whole wait.
  testWidgets('the countdown is announced once: fixed label, ticking value', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    // A clock that stands still: the ticks alone count down, so real time
    // passing on a loaded machine between pumps cannot cap the countdown.
    final now = DateTime.utc(2026, 12, 7, 12);
    final gate = RetryGate(clock: () => now)..hold(const Duration(seconds: 3));
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: RetryWait(gate))));
    final wait = find.byKey(const ValueKey('retry-wait'));
    final announced = find.bySemanticsLabel(retryWaitLabel);
    expect(announced, findsOneWidget);
    var node = tester.getSemantics(announced);
    expect(node.label, retryWaitLabel);
    expect(node.value, 'Try again in 3 seconds.');
    expect(node.getSemanticsData().flagsCollection.isLiveRegion, isTrue);
    // No other live region carries the changing text.
    expect(find.bySemanticsLabel('Try again in 3 seconds.'), findsNothing);
    expect(find.text('Try again in 3 seconds.'), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
    node = tester.getSemantics(announced);
    expect(node.label, retryWaitLabel);
    expect(node.value, 'Try again in 2 seconds.');
    expect(find.bySemanticsLabel('Try again in 2 seconds.'), findsNothing);

    await tester.pump(const Duration(seconds: 2));
    expect(wait, findsNothing);
    gate.dispose();
    semantics.dispose();
  });
}
