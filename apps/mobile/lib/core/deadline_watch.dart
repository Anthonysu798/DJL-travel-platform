import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// The longest single wait, the same bound the web client uses for
/// setTimeout (2^31-1 ms, about 24.8 days). A longer wait is made of several
/// chunks, so a page left open for weeks still wakes at the deadline.
const maxTimerChunk = Duration(milliseconds: 2147483647);

/// How long until [instant] (an ISO 8601 instant) from [now], or null when it
/// is not an instant or is not ahead of [now].
Duration? untilInstant(String? instant, DateTime now) {
  if (instant == null) return null;
  final at = DateTime.tryParse(instant);
  if (at == null || !at.isAfter(now)) return null;
  return at.difference(now);
}

/// A one-shot timer that waits in chunks of at most [maxTimerChunk]. Owners
/// cancel it in dispose.
class DeadlineTimer {
  Timer? _timer;

  /// Whether a wait is in progress.
  bool get isActive => _timer?.isActive ?? false;

  /// Calls [onReached] once [remaining] has elapsed. Any earlier wait is
  /// cancelled first. A wait that is not positive is not scheduled.
  void schedule(Duration remaining, VoidCallback onReached) {
    cancel();
    if (remaining <= Duration.zero) return;
    void wait(Duration left) {
      final chunk = left > maxTimerChunk ? maxTimerChunk : left;
      _timer = Timer(chunk, () {
        final rest = left - chunk;
        if (rest > Duration.zero) {
          wait(rest);
        } else {
          _timer = null;
          onReached();
        }
      });
    }

    wait(remaining);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }
}

/// Rebuilds [builder] when each of [instants] (ISO 8601 instants, such as a
/// cancellation deadline or a quote expiry) is reached, so a screen left open
/// never keeps showing a deadline that has passed as a promise.
///
/// The wait is measured from the app clock when the watch starts, and once it
/// has elapsed the instant is also the earliest "now" that descendants read
/// with [effectiveNow] (and so `nowIn`): a timer that has waited until the
/// deadline means the deadline has passed even if the clock read since lags.
/// Only instants still ahead are watched; one already passed is left to the
/// screen's own reading of the clock. [onReached] runs after each rebuild
/// request, for screens that must also change state (an open quote expires).
///
/// Timers pause while the app is suspended or the device sleeps, so when the
/// app resumes the watch reads the app clock again: a watched instant that
/// passed meanwhile is reached at once (the latest one, so every instant up
/// to it counts as passed), and a wait still running is measured again.
class DeadlineWatch extends StatefulWidget {
  const DeadlineWatch({
    required this.instants,
    required this.clock,
    required this.builder,
    this.onReached,
    super.key,
  });

  final Iterable<String?> instants;

  /// The app clock ([AppServices.clock]).
  final DateTime Function() clock;
  final WidgetBuilder builder;
  final ValueChanged<DateTime>? onReached;

  @override
  State<DeadlineWatch> createState() => _DeadlineWatchState();
}

class _DeadlineWatchState extends State<DeadlineWatch>
    with WidgetsBindingObserver {
  final _timer = DeadlineTimer();

  /// The instants the current wait was computed for. A rebuild with the same
  /// instants keeps the wait already running.
  List<String?> _watched = const [];

  /// The latest watched instant that has been reached.
  DateTime? _reached;

  /// The watched instants that were still ahead when the wait was computed.
  List<DateTime> _ahead = const [];

  DateTime _now() {
    final now = widget.clock();
    final reached = _reached;
    return reached != null && reached.isAfter(now) ? reached : now;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _schedule();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || _ahead.isEmpty) return;
    final now = widget.clock();
    DateTime? passed;
    for (final at in _ahead) {
      if (!at.isAfter(now) && (passed == null || at.isAfter(passed))) {
        passed = at;
      }
    }
    if (passed != null) {
      _timer.cancel();
      _reach(passed);
    } else {
      _schedule();
    }
  }

  @override
  void didUpdateWidget(DeadlineWatch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!listEquals(widget.instants.toList(), _watched)) _schedule();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    super.dispose();
  }

  void _schedule() {
    _watched = widget.instants.toList();
    final now = _now();
    _ahead = [
      for (final instant in widget.instants)
        if (untilInstant(instant, now) != null) DateTime.parse(instant!),
    ];
    DateTime? next;
    for (final at in _ahead) {
      if (next == null || at.isBefore(next)) next = at;
    }
    if (next == null) {
      _timer.cancel();
      return;
    }
    final at = next;
    _timer.schedule(at.difference(now), () => _reach(at));
  }

  void _reach(DateTime at) {
    if (!mounted) return;
    setState(() => _reached = at);
    widget.onReached?.call(at);
    _schedule();
  }

  @override
  Widget build(BuildContext context) => _ReachedInstant(
    reached: _reached,
    child: Builder(builder: widget.builder),
  );
}

class _ReachedInstant extends InheritedWidget {
  const _ReachedInstant({required this.reached, required super.child});

  final DateTime? reached;

  @override
  bool updateShouldNotify(_ReachedInstant oldWidget) =>
      reached != oldWidget.reached;
}

/// [clockNow], or the deadline a [DeadlineWatch] above [context] has waited
/// for when that is later. Rebuilds [context] when a watched instant passes.
DateTime effectiveNow(BuildContext context, DateTime clockNow) {
  final reached = context
      .dependOnInheritedWidgetOfExactType<_ReachedInstant>()
      ?.reached;
  if (reached == null || !reached.isAfter(clockNow)) return clockNow;
  return reached.toLocal();
}
