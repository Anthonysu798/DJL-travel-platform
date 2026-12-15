import 'dart:async';

import 'package:flutter/material.dart';

import '../core/i18n.dart';
import '../core/traveler_session.dart';
import '../ui/actions.dart';
import '../ui/tokens.dart';

/// The navigator stays mounted so a valid traveler can resume the same form.
/// Covered content cannot be painted, focused, tapped or read by a screen reader.
class SessionReentry extends StatefulWidget {
  const SessionReentry({
    required this.session,
    required this.closingAccount,
    required this.child,
    super.key,
  });

  final TravelerSession session;
  final bool closingAccount;
  final Widget child;

  @override
  State<SessionReentry> createState() => _SessionReentryState();
}

class _SessionReentryState extends State<SessionReentry>
    with WidgetsBindingObserver {
  // Local visibility only. Neither a touch nor a timer makes an authenticated
  // request. The service still decides whether a return is authorized.
  static const _idleLimit = Duration(minutes: 15);
  Timer? _inactivity;
  int _attempt = 0;
  bool _idle = false;
  bool _covered = false;
  bool _offline = false;
  bool _background = false;
  bool get _hidden => _covered || widget.closingAccount;

  bool _away(AppLifecycleState? state) =>
      state == AppLifecycleState.hidden || state == AppLifecycleState.paused;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.session.addListener(_sessionChanged);
    _background = _away(WidgetsBinding.instance.lifecycleState);
    if (_background) widget.session.suspendView();
    _covered = widget.session.resumeRequired;
    if (_covered && !_background) unawaited(_check());
    _watchActivity();
  }

  void _watchActivity() {
    _inactivity?.cancel();
    _inactivity = null;
    if (_covered || _background || widget.session.alias == null) return;
    _inactivity = Timer(_idleLimit, () => _suspend(idle: true));
  }

  void _sessionChanged() {
    // A restore or sign-in may finish after the app has left the screen.
    if (_background && !_covered && widget.session.alias != null) {
      _suspend();
    } else if (_covered && !widget.session.resumeRequired) {
      _attempt++;
      setState(() => _covered = false);
    }
    // A data refresh or a notification is not user activity.
    if (_inactivity == null || widget.session.alias == null) _watchActivity();
  }

  void _suspend({bool idle = false}) {
    _inactivity?.cancel();
    _inactivity = null;
    _attempt++;
    widget.session.suspendView();
    if (!widget.session.resumeRequired) return;
    setState(() {
      _covered = true;
      _idle = idle;
      _offline = false;
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Inactive alone includes short system prompts. Hidden and paused
    // indicate that the app actually left the screen.
    if (_away(state) && !_background) {
      _background = true;
      _suspend();
    } else if (state == AppLifecycleState.resumed && _background) {
      _background = false;
      if (_covered) unawaited(_check());
    }
  }

  Future<void> _check() async {
    final attempt = ++_attempt;
    if (_offline || _idle) {
      setState(() {
        _offline = false;
        _idle = false;
      });
    }
    await widget.session.checkOnReturn();
    if (!mounted || attempt != _attempt) return;
    setState(() {
      _covered = widget.session.resumeRequired;
      _offline = _covered;
    });
    _watchActivity();
  }

  @override
  void dispose() {
    _inactivity?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    widget.session.removeListener(_sessionChanged);
    widget.session.suspendView();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Visibility(
        visible: !_hidden,
        maintainState: true,
        maintainAnimation: true,
        child: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _watchActivity(),
          onPointerSignal: (_) => _watchActivity(),
          child: Focus(
            canRequestFocus: false,
            onKeyEvent: (_, _) {
              _watchActivity();
              return KeyEventResult.ignored;
            },
            child: widget.child,
          ),
        ),
      ),
      if (_hidden)
        Material(
          key: const ValueKey('session-reentry'),
          color: DjlColor.paper,
          child: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: (_idle || _offline) && !widget.closingAccount
                      ? Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Semantics(
                              header: true,
                              liveRegion: true,
                              child: Text(
                                trCopy(
                                  context,
                                  _idle
                                      ? 'Resume this session?'
                                      : 'Check your connection and try again.',
                                ),
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                            ),
                            const SizedBox(height: 20),
                            DjlPill(
                              _idle ? 'Continue' : 'Try again',
                              expand: true,
                              onPressed: _check,
                            ),
                            const SizedBox(height: 12),
                            DjlPill(
                              'Continue as guest',
                              expand: true,
                              tone: PillTone.outline,
                              onPressed: widget.session.continueAsGuest,
                            ),
                          ],
                        )
                      : Semantics(
                          liveRegion: true,
                          child: Text(trCopy(context, 'Checking…')),
                        ),
                ),
              ),
            ),
          ),
        ),
    ],
  );
}
