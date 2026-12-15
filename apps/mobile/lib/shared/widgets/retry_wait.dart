import 'package:flutter/material.dart';

import '../../core/retry_gate.dart';
import '../../ui/notices.dart';

/// Spoken name of the Retry-After countdown. A live region is announced again
/// whenever its label changes, so the label stays fixed for the whole wait
/// and the ticking countdown is the node's value: screen readers announce the
/// pause once and read the current countdown when it is focused.
const retryWaitLabel = retryPausedLabel;

/// The visible Retry-After countdown under a form's retry action. Shows
/// nothing when retrying is allowed and no wait has shown here.
///
/// With [announce] (the default) it is a polite live region, announced once
/// when the wait starts. A second copy of the same wait elsewhere on the
/// screen (for example beside a Search button while the Show more control
/// carries the announcing copy) passes `announce: false`: it is still read
/// when focused, but never announced on its own.
///
/// When the countdown ends the line keeps its room, empty and not announced,
/// for as long as it stays: until the notice or held action it sits under
/// leaves (PM decision 134 (1), FAB-2 and FAM-4). No new sentence takes its
/// place, so the notice and the list under it do not move as Retry comes
/// back. The room is the gate's [RetryGate.ended]: once the held action has
/// run again ([RetryGate.release]) or failed again without a wait (a new
/// notice), the line takes no room, as checkout's stub does.
class RetryWait extends StatefulWidget {
  const RetryWait(this.gate, {this.announce = true, this.color, super.key});

  final RetryGate gate;
  final bool announce;

  /// The text colour: Secondary by default, the notice's tone inside a
  /// notice ([WaitLine.color]).
  final Color? color;

  @override
  State<RetryWait> createState() => _RetryWaitState();
}

class _RetryWaitState extends State<RetryWait> {
  /// The counts each wait shown here started at, longest last: their room
  /// is kept once the countdown ends, and while a shorter wait runs in
  /// place.
  final _started = <String>[];
  int _longest = 0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.gate,
    builder: (context, _) {
      final gate = widget.gate;
      final message = gate.waitMessage;
      if (message != null && gate.secondsLeft > _longest) {
        _longest = gate.secondsLeft;
        _started.add(message);
      }
      if (message == null) {
        if (_started.isEmpty || !gate.ended) {
          // No wait has shown here, or the held action ran again: no room.
          _started.clear();
          _longest = 0;
          return const SizedBox.shrink();
        }
        // The countdown has ended: its room stays, empty and silent.
        return Padding(
          key: const ValueKey('retry-wait-ended'),
          padding: const EdgeInsets.only(top: 8),
          child: WaitLine.ended(
            _started.last,
            color: widget.color,
            keep: _started,
          ),
        );
      }
      // One node: the fixed label "Retry paused" with the ticking text as
      // its value, so the per-second change never reaches assistive
      // technology as a new announcement.
      return Padding(
        key: ValueKey(widget.announce ? 'retry-wait' : 'retry-wait-quiet'),
        padding: const EdgeInsets.only(top: 8),
        child: WaitLine(
          message,
          announce: widget.announce,
          color: widget.color,
          keep: _started,
        ),
      );
    },
  );
}
