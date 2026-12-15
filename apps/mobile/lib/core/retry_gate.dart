import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'clock.dart';
import 'travel_failure.dart';

/// Holds a form's retry action while the API's Retry-After wait runs.
///
/// A 429 or 503 that carries Retry-After starts a countdown; screens disable
/// the retry control and show [waitMessage] until it reaches zero.
class RetryGate extends ChangeNotifier {
  RetryGate({Clock clock = systemClock}) : _clock = clock;

  final Clock _clock;
  Timer? _timer;
  int _secondsLeft = 0;
  DateTime? _until;

  /// Whole seconds left before the traveler may retry.
  int get secondsLeft => _secondsLeft;

  /// True while a retry would be refused by the server.
  bool get waiting => _secondsLeft > 0;

  int _started = 0;
  bool _ended = false;

  /// True once a wait has run to its end, until [release] or the next
  /// failure: the held action's line keeps its room meanwhile, empty and
  /// silent (PM decision 134 (1)).
  bool get ended => _ended;

  /// The countdown the ended wait started at, whose room its line keeps;
  /// null unless [ended].
  String? get endedFrom => _ended ? retryWaitText(_started) : null;

  /// Lets the room of an ended wait go: the notice or held action it sat
  /// under has left (the action ran again).
  void release() {
    if (!_ended) return;
    _ended = false;
    notifyListeners();
  }

  /// Starts the wait when [problem] carries a Retry-After hint. Returns true
  /// when it did. A failure without one ends the room an earlier wait kept
  /// ([ended]): it is a new notice.
  bool holdFor(Object problem) {
    final wait = problem is TravelFailure ? problem.retryAfter : null;
    if (wait == null) {
      release();
      return false;
    }
    hold(wait);
    return true;
  }

  /// Blocks retries for [wait], rounded up to whole seconds.
  void hold(Duration wait) {
    _timer?.cancel();
    final seconds = (wait.inMilliseconds / 1000).ceil();
    _secondsLeft = seconds < 1 ? 1 : seconds;
    _started = _secondsLeft;
    _ended = false;
    _until = _clock().add(Duration(seconds: _secondsLeft));
    notifyListeners();
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      // Timers pause while the app is suspended or the device sleeps, so a
      // tick count alone would keep the traveler waiting after the server's
      // wait is over. The wall clock caps the countdown (with one second of
      // grace, so it never ends early because of tick jitter).
      final remaining = _until!.difference(_clock()).inMilliseconds;
      final byClock = remaining <= 0 ? 0 : (remaining / 1000).ceil();
      _secondsLeft = min(_secondsLeft - 1, byClock + 1);
      if (_secondsLeft <= 0) {
        _secondsLeft = 0;
        _ended = true;
        timer.cancel();
      }
      notifyListeners();
    });
  }

  /// Visible text for the current wait, or null when retrying is allowed.
  String? get waitMessage => waiting ? retryWaitText(_secondsLeft) : null;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// "Try again in 45 seconds." or "Try again in 15 minutes." for a wait of
/// [seconds]. Minutes round up so the text never promises too early.
String retryWaitText(int seconds) {
  if (seconds < 60) {
    return 'Try again in $seconds ${seconds == 1 ? 'second' : 'seconds'}.';
  }
  final minutes = (seconds / 60).ceil();
  return 'Try again in $minutes ${minutes == 1 ? 'minute' : 'minutes'}.';
}
