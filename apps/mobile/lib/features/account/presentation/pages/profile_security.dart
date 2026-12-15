import '../../../../core/travel_icons.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:djl_contracts/djl_contracts.dart';
import '../../../../core/traveler_session.dart';
import '../../../../core/feedback.dart';
import 'profile_style.dart';
import 'profile_editor.dart';

class ProfileSecurity extends StatefulWidget {
  const ProfileSecurity(this.profile, {super.key});
  final LocalProfile profile;
  @override
  State<ProfileSecurity> createState() => _ProfileSecurityState();
}

class _ProfileSecurityState extends State<ProfileSecurity> {
  final password = TextEditingController(), code = TextEditingController();
  bool get demo =>
      TravelerSession.demoAliases.containsKey(widget.profile.session.alias);
  bool busy = false;
  String? failure, notice;
  FactorState? status;
  @override
  void initState() {
    super.initState();
    if (!demo) request();
  }

  @override
  void dispose() {
    password.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> request([String? action]) async {
    if (busy) return;
    setState(() {
      busy = true;
      failure = null;
      notice = null;
    });
    final client = widget.profile.session.api.client;
    try {
      final next = action == null
          ? await client.authenticatorStatus()
          : await client.changeAuthenticator(
              FactorChange(
                action: action,
                password: action == 'confirm' ? null : password.text,
                code: action == 'begin' ? null : code.text,
              ),
            );
      if (!mounted) return;
      password.clear();
      code.clear();
      status = next;
      if (action == 'confirm' || action == 'disable') {
        TravelFeedback.mediumImpact();
        notice = next.enabled
            ? 'Enabled. Use a fresh code at your next sign-in.'
            : 'Two-factor authentication is off.';
      }
    } catch (_) {
      failure = action == null
          ? 'Could not load security settings.'
          : 'Check your password and use a new code. If setup expired, reopen this screen.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> toggle() async {
    if (busy || !await widget.profile.authorize(context) || !mounted) return;
    try {
      await widget.profile.save({
        ...widget.profile.data,
        'lock': widget.profile.locked ? 'no' : 'yes',
      });
    } catch (_) {
      failure = 'Could not save biometric settings.';
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final enabled = status?.enabled ?? false;
    final secret = status?.secret;
    final action = enabled
        ? 'disable'
        : secret == null
        ? 'begin'
        : 'confirm';
    return ProfileScreen('Security', [
      SettingsGroup([
        ProfileRow(
          TravelIcons.biometrics,
          'Biometric lock',
          toggle,
          value: widget.profile.locked ? 'On' : 'Off',
        ),
      ]),
      const SizedBox(height: 10),
      const Text(
        'Require Face ID or a fingerprint before editing your personal profile on this device.',
      ),
      const SizedBox(height: 32),
      Text(
        'Two-factor authentication',
        style: Theme.of(context).textTheme.titleLarge,
      ),
      const SizedBox(height: 10),
      if (demo)
        const Text(
          'Test travelers use passwordless demo access. Sign in with an email account to set up an authenticator.',
        )
      else if (status != null) ...[
        Text(
          enabled
              ? 'On. Enter your password and a fresh authenticator code to turn it off.'
              : secret == null
              ? 'Use an authenticator app to protect email sign-in. Keep a backup of the setup key. You’ll need it if you lose your phone.'
              : 'Scan this QR code or enter the key in your authenticator app within 10 minutes. Save the key privately. Other sessions will close.',
        ),
        const SizedBox(height: 20),
        if (secret != null) ...[
          Center(
            child: QrImageView(
              data:
                  'otpauth://totp/DJL%20Travel:${Uri.encodeComponent(widget.profile.session.alias!)}?secret=$secret&issuer=DJL%20Travel',
              size: 176,
              backgroundColor: TravelPalette.surface,
            ),
          ),
          const SizedBox(height: 12),
          SelectableText(secret, textAlign: TextAlign.center),
          const SizedBox(height: 16),
        ] else
          TextField(
            controller: password,
            obscureText: true,
            enableSuggestions: false,
            autocorrect: false,
            decoration: const InputDecoration(hintText: 'Current password'),
          ),
        if (action != 'begin') ...[
          const SizedBox(height: 14),
          TextField(
            controller: code,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            decoration: const InputDecoration(hintText: '6-digit code'),
          ),
        ],
      ],
      if (failure != null || notice != null)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Text(
            failure ?? notice!,
            style: TextStyle(
              color: failure == null
                  ? null
                  : Theme.of(context).colorScheme.error,
            ),
          ),
        ),
      if (!demo) ...[
        const SizedBox(height: 18),
        FilledButton(
          onPressed: busy
              ? null
              : () => request(status == null ? null : action),
          child: Text(
            busy
                ? 'Checking…'
                : status == null
                ? 'Retry'
                : enabled
                ? 'Turn off'
                : secret == null
                ? 'Set up authenticator'
                : 'Verify and turn on',
          ),
        ),
      ],
    ]);
  }
}
