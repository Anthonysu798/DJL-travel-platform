import 'package:djl_travel/core/i18n.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../../core/app_router.dart';
import '../../../../core/clock.dart';
import '../../../../core/retry_gate.dart';
import '../../../../core/travel_failure.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/traveler_session.dart';
import '../../../../core/validation/field_errors.dart';
import '../../../../core/validation/field_rules.dart';
import '../../../../shared/widgets/retry_wait.dart';
import '../../../../ui/ui.dart';
import '../widgets/account_controls.dart';
import '../widgets/form_sheet.dart';

enum AuthMode { signIn, create }

/// Raises the sign-in sheet over the current screen in [mode] (mobile.md
/// 6.2). Resolves true once a session opens, false when the traveler closes
/// it.
Future<bool> showSignIn(
  BuildContext context, {
  AuthMode mode = AuthMode.signIn,
}) async => await AppNavigator.push(context, SignInRoute(mode: mode)) ?? false;

/// The leads under the sheet title, word for word from the web.
const signInLead = 'Sign in to book, see your trips and manage cancellations.';
const createAccountLead =
    'Keep your bookings, receipts and cancellations together.';

/// A Retry-After wait a sign-in or create-account answer started, kept per
/// session so it outlives the sheet: closing the sheet and opening it again
/// never offers a request the server has asked to wait for (mobile.md 6.15
/// and 8.14). [until] is read against the wall clock when a sheet opens;
/// [total] is the whole wait, for the drain inside the held primary.
typedef _SignInWait = ({DateTime until, int total});

final _signInWaits = Expando<_SignInWait>('signInWaits');

/// Remembers the wait [failure] asks for, if any. It runs even when the
/// sheet that sent the request has closed.
void _rememberWait(TravelerSession session, TravelFailure? failure) {
  final wait = failure?.retryAfter;
  if (wait == null) return;
  final seconds = math.max(1, (wait.inMilliseconds / 1000).ceil());
  _signInWaits[session] = (
    until: systemClock().add(Duration(seconds: seconds)),
    total: seconds,
  );
}

/// The sign-in sheet's content (mobile.md 6.2): sign in or create an account
/// with the same rules and wording as the web app, closing with `true` once
/// a session opens.
///
/// One scrolling column, nothing pinned (R13, "join below"): Close, the
/// title, the lead, email, password (the create-mode helper as its hint, then
/// the length meter) and its visibility button, the form error in an Error
/// Surface card, the Ink primary right under the fields with its progress
/// inside and the Retry-After countdown under it, a hairline, then an
/// outline pill that switches to the other mode ("Create account" in sign-in
/// mode, "Sign in" in create mode). With the keyboard up the column scrolls
/// to the primary. Synthetic Traveler A/B shortcuts come last, only when
/// [showDemoProfiles] is true, which release builds never set, and only in
/// sign-in mode. Switching the mode moves no focus: a keyboard focus stays
/// on the switch pill, which then names the other mode.
class SignInPage extends StatefulWidget {
  const SignInPage({
    required this.session,
    this.showDemoProfiles = false,
    this.initialMode = AuthMode.signIn,
    super.key,
  });

  final TravelerSession session;
  final bool showDemoProfiles;
  final AuthMode initialMode;

  @override
  State<SignInPage> createState() => _SignInPageState();
}

class _SignInPageState extends State<SignInPage> {
  final _otp = TextEditingController();
  bool challenge = false;
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _errors = FieldErrors();
  final _retry = RetryGate();
  late AuthMode _mode = widget.initialMode;
  bool _showPassword = false;

  /// The whole Retry-After wait, for the drain inside the held primary.
  int _waitTotal = 0;

  /// Set once email and password opened a session: closing the sheet then
  /// commits the autofill context instead of cancelling it.
  bool _saveCredential = false;

  bool get _creating => _mode == AuthMode.create;

  late final _emailField = ValidatedField(
    'email',
    _emailFocus,
    () => _creating
        ? FieldRules.newAccountEmail(_email.text)
        : FieldRules.signInEmail(_email.text),
  );
  late final _passwordField = ValidatedField(
    'password',
    _passwordFocus,
    () => _creating
        ? FieldRules.newPassword(_password.text)
        : FieldRules.signInPassword(_password.text),
  );

  @override
  void initState() {
    super.initState();
    _retry.addListener(_trackWait);
    _resumeWait();
    if (widget.session.ended) _announceEnded();
  }

  /// Holds the primary for what is left of a wait an earlier sheet started.
  void _resumeWait() {
    final wait = _signInWaits[widget.session];
    if (wait == null) return;
    final left = wait.until.difference(systemClock());
    if (left <= Duration.zero) return;
    _waitTotal = wait.total;
    _retry.hold(left);
  }

  @override
  void dispose() {
    _retry.removeListener(_trackWait);
    _otp.dispose();
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    _errors.dispose();
    _retry.dispose();
    super.dispose();
  }

  void _trackWait() {
    if (!_retry.waiting) {
      _waitTotal = 0;
    } else if (_waitTotal == 0) {
      _waitTotal = _retry.secondsLeft;
    }
  }

  // VoiceOver does not read Flutter live regions (PM decision 46), so the
  // reason the sheet rose is announced there once; TalkBack reads the
  // notice's live region.
  void _announceEnded() {
    if (defaultTargetPlatform != TargetPlatform.iOS) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !MediaQuery.supportsAnnounceOf(context)) return;
      unawaited(
        SemanticsService.sendAnnouncement(
          View.of(context),
          TravelerSession.endedMessage,
          Directionality.of(context),
        ),
      );
    });
  }

  void _togglePassword() => setState(() => _showPassword = !_showPassword);

  void _switchMode(AuthMode mode) {
    challenge = false;
    _otp.clear();
    if (mode == _mode) return;
    setState(() => _mode = mode);
    _errors.clear();
    widget.session.clearError();
  }

  Future<void> _submit() async {
    final session = widget.session;
    if (session.changing || _retry.waiting) return;
    if (!_errors.validate([_emailField, _passwordField])) return;
    final opened = _creating
        ? await session.createAccount(_email.text, _password.text)
        : await session.signInWithPassword(
            _email.text,
            _password.text,
            code: challenge ? _otp.text.trim() : null,
          );
    // Before the mounted check: a wait the server asked for still holds the
    // next sheet when this one was closed while the request ran.
    if (!opened) _rememberWait(session, session.failure);
    if (!mounted) return;
    if (opened) {
      // The sheet closes, and its autofill group tells the platform the
      // credential worked while the fields still hold it, so iCloud Keychain
      // or the Android autofill service can offer to save (sign-up) or update
      // (sign-in) it. Only after a success: closing the sheet otherwise
      // cancels the context, so a rejected password is never offered for
      // saving. The fields, and the password in them, go with the sheet.
      setState(() => _saveCredential = true);
      Navigator.pop(context, true);
    } else {
      if (!_creating && !challenge && session.failure?.field == 'code') {
        session.clearError();
        setState(() => challenge = true);
        return;
      }
      _otp.clear();
      // The password is never kept after a failed attempt.
      _password.clear();
      final failure = session.failure;
      if (failure != null) _retry.holdFor(failure);
      // A refused email or password shows under its input instead.
      if (failure != null &&
          _errors.showServer(failure, {
            'email': _emailField,
            'password': _passwordField,
          })) {
        session.clearError();
      } else {
        _passwordFocus.requestFocus();
      }
    }
  }

  Future<void> _demo(String alias) async {
    final opened = await widget.session.signIn(alias);
    if (opened && mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.session, _errors, _retry]),
    builder: (context, _) => _sheet(context),
  );

  Widget _sheet(BuildContext context) {
    final t = DjlType.of(context);
    final session = widget.session;
    final busy = session.changing;
    final error = session.error;
    // The reason a session ended is the neutral notice under the title; any
    // other sentence is this form's error.
    final formError = error == TravelerSession.endedMessage ? null : error;
    return AutofillGroup(
      onDisposeAction: _saveCredential
          ? AutofillContextAction.commit
          : AutofillContextAction.cancel,
      child: FormSheet(
        title: _creating ? 'Create your account' : 'Sign in',
        children: [
          if (MediaQuery.viewInsetsOf(context).bottom == 0)
            AnimatedSwitcher(
              duration: DjlMotion.of(context, DjlMotion.enter),
              transitionBuilder: (child, animation) => ScaleTransition(
                scale: Tween(begin: .91, end: 1.0).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: Image.asset(
                _creating
                    ? 'assets/images/home/passport.webp'
                    : 'assets/images/home/boarding.png',
                key: ValueKey(_creating),
                height: MediaQuery.sizeOf(context).height < 700 ? 86 : 134,
                cacheWidth: 430,
                excludeFromSemantics: true,
              ),
            ),
          const SizedBox(height: DjlSpace.sm),
          AnimatedSwitcher(
            duration: DjlMotion.of(context, DjlMotion.fast),
            switchInCurve: DjlMotion.ease,
            layoutBuilder: (current, previous) => Stack(
              alignment: AlignmentDirectional.topStart,
              children: [...previous, ?current],
            ),
            child: Text(
              trCopy(context, _creating ? createAccountLead : signInLead),
              key: ValueKey(_creating),
              style: t.body.copyWith(color: t.secondary),
            ),
          ),
          if (session.ended) ...[
            const SizedBox(height: DjlSpace.md),
            // On the white sheet the neutral notice sits on the desk tone.
            const StatusCard(message: TravelerSession.endedMessage),
          ],
          const SizedBox(height: DjlSpace.lg),
          BrandField(
            controller: _email,
            focusNode: _emailFocus,
            enabled: !busy,
            label: 'Email',
            error: _errors['email'],
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: [
              _creating ? AutofillHints.email : AutofillHints.username,
            ],
            onChanged: (_) => _errors.recheck(_emailField),
            onSubmitted: (_) => _passwordFocus.requestFocus(),
          ),
          const SizedBox(height: DjlSpace.md),
          // The visibility button is the field's suffix and its own button,
          // read after the field; the create-mode helper is the field's hint.
          BrandField(
            controller: _password,
            focusNode: _passwordFocus,
            enabled: !busy,
            label: 'Password',
            obscureText: !_showPassword,
            helper: _creating
                ? 'At least ${FieldRules.passwordMin} characters. A short phrase of unrelated words works well.'
                : null,
            error: _errors['password'],
            keyboardType: TextInputType.visiblePassword,
            textInputAction: TextInputAction.done,
            autofillHints: [
              _creating ? AutofillHints.newPassword : AutofillHints.password,
            ],
            // Material pads the button to 48 on both platforms, above the
            // 44 pt iOS minimum.
            suffix: IconButton(
              tooltip: trCopy(
                context,
                _showPassword ? 'Hide password' : 'Show password',
              ),
              constraints: const BoxConstraints.tightFor(
                width: DjlSpace.targetIos,
                height: DjlSpace.targetIos,
              ),
              padding: EdgeInsets.zero,
              onPressed: _togglePassword,
              icon: TravelIcon(
                _showPassword
                    ? TravelIcons.hidePassword
                    : TravelIcons.showPassword,
                size: 20,
                color: DjlColor.ink,
                strokeWidth: 1.8,
              ),
            ),
            onChanged: (_) => _errors.recheck(_passwordField),
            onSubmitted: (_) => _submit(),
          ),
          AnimatedSize(
            duration: DjlMotion.of(context, DjlMotion.state),
            curve: DjlMotion.ease,
            alignment: Alignment.topCenter,
            child: _creating
                ? Padding(
                    padding: const EdgeInsets.only(top: DjlSpace.sm),
                    child: ValueListenableBuilder(
                      valueListenable: _password,
                      builder: (context, value, _) => PasswordLengthMeter(
                        length: FieldRules.passwordLength(value.text),
                        segments: FieldRules.passwordMin,
                      ),
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: DjlSpace.lg),
          if (challenge && !_creating) ...[
            TextField(
              controller: _otp,
              autofocus: true,
              enabled: !busy,
              keyboardType: TextInputType.number,
              autofillHints: const [AutofillHints.oneTimeCode],
              decoration: const InputDecoration(
                hintText: '6-digit authenticator code',
              ),
              onSubmitted: (_) => _submit(),
            ),
            TextButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                      challenge = false;
                      _otp.clear();
                    }),
              child: const Text('Use another account'),
            ),
          ],
          if (formError != null) ...[
            InlineNotice(formError),
            const SizedBox(height: DjlSpace.sm),
          ],
          // Keyed, with the switch pill: both keep their place in the tree
          // (and a keyboard focus) when the mode adds or drops the meter.
          _HeldPrimary(
            key: const ValueKey('sign-in-primary'),
            waitTotal: _waitTotal,
            secondsLeft: _retry.secondsLeft,
            child: DjlPill(
              busy
                  ? (_creating ? 'Creating account' : 'Signing in')
                  : (_creating ? 'Create account' : 'Sign in with email'),
              expand: true,
              busy: busy,
              onPressed: busy || _retry.waiting ? null : _submit,
            ),
          ),
          RetryWait(_retry),
          const SizedBox(height: DjlSpace.sm),
          // The other mode: the outline pill.
          DjlPill(
            _creating ? 'Sign in' : 'Create account',
            key: const ValueKey('sign-in-switch'),
            tone: PillTone.outline,
            expand: true,
            onPressed: busy
                ? null
                : () => _switchMode(
                    _creating ? AuthMode.signIn : AuthMode.create,
                  ),
          ),
          if (widget.showDemoProfiles && !_creating) ...[
            const SizedBox(height: DjlSpace.xl),
            _TestTravelers(busy: busy, onChoose: _demo),
          ],
        ],
      ),
    );
  }
}

/// The primary held by a Retry-After wait: a quiet drain inside the pill
/// shows the wait running down (decoration only; the countdown under the
/// pill is what assistive technology reads). It steps once a second without
/// easing under reduced motion.
class _HeldPrimary extends StatelessWidget {
  const _HeldPrimary({
    required this.waitTotal,
    required this.secondsLeft,
    required this.child,
    super.key,
  });

  final int waitTotal;
  final int secondsLeft;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (waitTotal <= 0 || secondsLeft <= 0) return child;
    final left = (secondsLeft / waitTotal).clamp(0.0, 1.0);
    return Stack(
      children: [
        child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(DjlRadius.pill),
                child: AnimatedFractionallySizedBox(
                  key: const ValueKey('retry-drain'),
                  duration: DjlMotion.of(context, const Duration(seconds: 1)),
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: left,
                  heightFactor: 1,
                  child: ColoredBox(color: DjlColor.ink.withValues(alpha: .06)),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The synthetic travelers of development builds, in a quiet Desk block
/// below the form, with today's wording.
class _TestTravelers extends StatelessWidget {
  const _TestTravelers({required this.busy, required this.onChoose});

  final bool busy;
  final ValueChanged<String> onChoose;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Container(
      padding: const EdgeInsets.all(DjlSpace.md),
      decoration: BoxDecoration(
        color: DjlColor.desk,
        borderRadius: BorderRadius.circular(DjlRadius.inner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            trCopy(context, 'or use a test traveler'),
            style: t.label.copyWith(color: t.secondary),
          ),
          const SizedBox(height: DjlSpace.sm),
          for (final MapEntry(key: alias, value: label)
              in TravelerSession.demoAliases.entries) ...[
            DjlPill(
              trCopy(context, 'Sign in as {0}').replaceFirst('{0}', label),
              tone: PillTone.outline,
              expand: true,
              onPressed: busy ? null : () => onChoose(alias),
            ),
            const SizedBox(height: DjlSpace.xs),
          ],
          const SizedBox(height: DjlSpace.xxs),
          Text(
            trCopy(
              context,
              'Test profiles with sample trips. No password needed.',
            ),
            style: t.caption,
          ),
        ],
      ),
    );
  }
}

/// The signed-out block on My Trips, Account and checkout (mobile.md 6.2):
/// the lead, an Ink "Sign in" pill (key `sign-in-open`) and a "Create
/// account" text action, each raising the sign-in sheet in its mode.
/// [onSignedIn] runs once a session opens from the sheet.
///
/// Above it: the neutral "Your session ended. Sign in again." notice after
/// the server ended the session (PM decision 15), and the system card for a
/// secure-storage problem ("Secure account storage is unavailable."). While
/// the stored session is read at launch it is a skeleton with the hidden
/// "Restoring session" status.
///
/// [showDemoProfiles] is the build's setting; the sheet reads the same value
/// from the app's services, so screens keep passing it unchanged.
class TravelerSignIn extends StatelessWidget {
  final bool profile;
  final bool displayed;
  const TravelerSignIn({
    this.profile = false,
    this.displayed = true,
    required this.session,
    this.onSignedIn,
    this.showDemoProfiles = false,
    super.key,
  });

  final TravelerSession session;
  final VoidCallback? onSignedIn;
  final bool showDemoProfiles;

  Future<void> _open(BuildContext context, AuthMode mode) async {
    final opened = await showSignIn(context, mode: mode);
    if (opened && context.mounted) onSignedIn?.call();
  }

  /// A storage problem that no form owns: the reason a stored session could
  /// not be read or cleared. A failed sign-in's error belongs to the sheet.
  static String? standingError(TravelerSession session) {
    final error = session.error;
    if (error == null || session.failure != null) return null;
    if (error == TravelerSession.endedMessage) return null;
    return error;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      if (session.restoring) {
        return const _InvitationSkeleton();
      }
      final standing = standingError(session);
      final busy = session.changing;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (session.ended) ...[
            const InlineNotice(
              TravelerSession.endedMessage,
              tone: DjlTone.neutral,
            ),
            const SizedBox(height: DjlSpace.sm),
          ],
          if (standing != null) ...[
            SystemErrorCard(standing),
            const SizedBox(height: DjlSpace.sm),
          ],
          InvitationBlock(
            surface: profile ? WelcomeSurface.account : null,
            displayed: displayed,
            lead: profile
                ? 'Sign in to save your details and book faster next time.'
                : signInLead,
            onSignIn: busy ? null : () => _open(context, AuthMode.signIn),
            onCreateAccount: busy
                ? null
                : () => _open(context, AuthMode.create),
          ),
        ],
      );
    },
  );
}

/// The invitation block's shape while the stored session is read, with the
/// hidden "Restoring session" status.
class _InvitationSkeleton extends StatelessWidget {
  const _InvitationSkeleton();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(DjlSpace.lg),
    decoration: BoxDecoration(
      color: DjlColor.paper,
      borderRadius: BorderRadius.circular(DjlRadius.card),
      boxShadow: DjlShadow.rest,
    ),
    child: const Skeleton(
      label: 'Restoring session',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SkeletonBlock(height: 16),
          SizedBox(height: DjlSpace.xs),
          SkeletonBlock(width: 180, height: 16),
          SizedBox(height: DjlSpace.md),
          SkeletonBlock(width: 112, height: 48, radius: DjlRadius.pill),
        ],
      ),
    ),
  );
}
