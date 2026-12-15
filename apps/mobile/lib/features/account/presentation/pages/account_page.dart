import '../../../../app/welcome.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import '../widgets/account_controls.dart' show confirmDestructive;
import '../../launch.dart';
import 'package:djl_travel/core/i18n.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/app_router.dart';
import '../../../../core/app_config.dart';
import '../../../../core/recent_searches.dart';
import '../../../../core/travel_format.dart';
import '../../../../core/app_services.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/traveler_session.dart';
import '../../../../ui/ui.dart';
import '../../data/account_repository.dart';
import '../view_models/saved_details_source.dart';
import 'profile_style.dart';
import 'profile_editor.dart';
import 'profile_security.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/feedback.dart';
import 'sign_in_page.dart';

class AccountPage extends StatefulWidget {
  const AccountPage({
    required this.session,
    required this.repository,
    this.onInbox,
    this.showDemoProfiles = false,
    this.version = appVersion,
    this.displayed = true,
    super.key,
  });

  final VoidCallback? onInbox;
  final TravelerSession session;
  final AccountRepository repository;
  final bool showDemoProfiles;

  /// Whether the Account tab is the one on screen; turning true reads the
  /// saved details again.
  final bool displayed;

  /// The build's version; empty hides the row.
  final String version;

  @override
  State<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends State<AccountPage> with WidgetsBindingObserver {
  /// Sessions whose Account tab signed out, so the signed-out tab built next
  /// (a new page for the new session) puts focus on its title.
  static final _signedOutHere = Expando<bool>('signedOutHere');

  final _titleFocus = FocusNode(debugLabel: 'Account title');

  late final _source = SavedDetailsSource.of(widget.repository);

  /// Whether traveler details are saved; null until the account loads (or
  /// when it could not: the details page shows that problem itself).
  bool? get _saved => _source.accountFor(widget.session)?.saved;

  @override
  void initState() {
    super.initState();
    unawaited(_restore());
    _source.addListener(_sourceChanged);
    WidgetsBinding.instance.addObserver(this);
    final session = widget.session;
    if (session.alias != null) unawaited(_load());
    if (session.alias == null && _signedOutHere[session] == true) {
      _signedOutHere[session] = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _titleFocus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(AccountPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.displayed && !oldWidget.displayed) unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    widget.session.afterVerifiedReturn(() {
      if (mounted) unawaited(_load());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _source.removeListener(_sourceChanged);
    _titleFocus.dispose();
    super.dispose();
  }

  void _sourceChanged() {
    if (mounted) setState(() {});
  }

  /// Reads the saved details again. A failure leaves the row without a
  /// value, or with the last one read; the details page explains and offers
  /// Retry.
  Future<void> _load() async {
    if (widget.session.alias != null) await _source.load(widget.session);
  }

  Future<void> _openDetails() async {
    await AppNavigator.push(context, const SavedDetailsRoute());
    if (mounted && widget.session.alias != null) unawaited(_load());
  }

  void _openSupport() =>
      unawaited(AppNavigator.push(context, const TravelSupportRoute()));

  Future<void> _showRecents(
    BuildContext sheetContext,
    RecentSearches recent,
  ) async {
    await recent.load();
    if (!sheetContext.mounted) return;
    await showProfileSheet<void>(
      sheetContext,
      ListenableBuilder(
        listenable: recent,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trCopy(context, 'Recent searches'),
                      style: const TextStyle(
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -.5,
                      ),
                    ),
                  ),
                  Image.asset(
                    'assets/images/home/boarding.png',
                    height: 82,
                    cacheWidth: 250,
                    excludeFromSemantics: true,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (AppScope.maybeOf(context)?.discovery case final api?)
                if (api.signedIn)
                  ListenableBuilder(
                    listenable: api,
                    builder: (context, _) => Column(
                      children: [
                        SwitchListTile.adaptive(
                          contentPadding: EdgeInsets.zero,
                          title: Text(trCopy(context, 'Sync search history')),
                          subtitle: Text(
                            trCopy(
                              context,
                              'Keep new searches across devices for up to 90 days.',
                            ),
                          ),
                          value: api.syncHistory,
                          onChanged: (enabled) => api.setHistorySync(enabled),
                        ),
                        if (api.privateFailed)
                          Text(
                            trCopy(context, 'Couldn’t update. Please retry.'),
                            style: DjlType.of(context).caption,
                          ),
                        if (recent.entries.isNotEmpty)
                          TextButton(
                            onPressed: () async {
                              final confirmed = await confirmDestructive(
                                context,
                                title: 'Clear search history',
                                action: 'Clear search history',
                              );
                              if (confirmed && context.mounted) {
                                await api.clearHistory();
                              }
                            },
                            child: Text(
                              trCopy(context, 'Clear search history'),
                            ),
                          ),
                      ],
                    ),
                  ),
              if (recent.entries.isEmpty)
                Text(
                  trCopy(context, 'Your recent searches will appear here.'),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              for (final entry in recent.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(entry.place),
                  subtitle: Text(humanDay(entry.start)),
                  trailing: IconButton(
                    tooltip: 'Remove ${entry.place}',
                    onPressed: () => recent.remove(entry),
                    icon: const TravelIcon(TravelIcons.close),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(trCopy(context, 'Done')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _signOut() async {
    final session = widget.session;
    if (session.changing) return;
    final confirmed = await confirmDestructive(
      context,
      title: 'Sign out?',
      action: 'Sign out',
    );
    if (!confirmed || !mounted) return;
    _signedOutHere[session] = true;
    await session.signOut();
  }

  LocalProfile get profile => LocalProfile.of(widget.session);
  bool ready = false;
  Future<void> _restore() async {
    try {
      profileMode.value =
          await SharedPreferencesAsync().getString('djl.profileTheme') ??
          'Light';
    } catch (_) {}
    try {
      if (widget.session.alias != null) await profile.read();
      if (mounted) setState(() => ready = true);
    } catch (_) {
      if (mounted) setState(() => ready = false);
    }
  }

  Future<void> _edit() async {
    if (!ready) await _restore();
    if (!mounted) return;
    if (!ready) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Secure storage is unavailable.')),
      );
      return;
    }
    if (profile.locked && !await profile.authorize(context)) return;
    if (!mounted) return;
    await profilePush<bool>(context, ProfileEditor(profile));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) => ProfileTheme(
    ListenableBuilder(
      listenable: Listenable.merge([
        widget.session,
        profile,
        TravelFeedback.preference,
        profileMode,
      ]),
      builder: (context, _) => _page(context),
    ),
  );
  Widget _page(BuildContext c) {
    final session = widget.session;
    final signed = session.alias != null;
    final services = AppScope.maybeOf(c);
    final theme = Theme.of(c);
    final ground = theme.scaffoldBackgroundColor;
    final ink = theme.colorScheme.onSurface;
    final dark = theme.brightness == Brightness.dark;
    final name =
        profile.data['name'] ??
        TravelerSession.demoAliases[session.alias] ??
        session.accountLabel;
    void open(Widget page) => profilePush<void>(c, page);
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(1, 23, 0, 12),
      child: Text(
        trCopy(c, text),
        style: const TextStyle(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          letterSpacing: -.5,
        ),
      ),
    );
    Widget legal(String title, Map<String, String> sections) => ProfileScreen(
      title,
      [
        for (final entry in sections.entries) ...[
          heading(entry.key),
          Text(entry.value, style: const TextStyle(fontSize: 16, height: 1.55)),
        ],
      ],
    );
    return ColoredBox(
      color: ground,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: ListView(
            padding: EdgeInsets.only(
              bottom: MediaQuery.paddingOf(c).bottom + 64,
            ),
            children: [
              Stack(
                children: [
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [theme.colorScheme.surface, ground],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: 198,
                    child: ShaderMask(
                      blendMode: BlendMode.dstIn,
                      shaderCallback: (rect) => const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.transparent,
                          TravelPalette.shadowDark,
                          Colors.transparent,
                        ],
                        stops: [0, .55, 1],
                      ).createShader(rect),
                      child: Image.asset(
                        'assets/images/home/wing-clouds.webp',
                        fit: BoxFit.cover,
                        excludeFromSemantics: true,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            Focus(
                              focusNode: _titleFocus,
                              child: Semantics(
                                header: true,
                                child: FitText.title(
                                  trCopy(c, 'Profile'),
                                  style: const TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -.7,
                                  ),
                                ),
                              ),
                            ),
                            if (signed || session.signingOut)
                              MergeSemantics(
                                child: Pressable(
                                  onTap: session.changing ? null : _signOut,
                                  semanticLabel: 'Sign out',
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (session.changing) ...[
                                        SizedBox.square(
                                          dimension: TravelIcons.glyphSize(
                                            c,
                                            18,
                                          ),
                                          child: const BusyRing(
                                            color: DjlColor.error,
                                            strokeWidth: 1.8,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Flexible(
                                        child: Text(
                                          trCopy(c, 'Sign out'),
                                          style: TextStyle(
                                            color: dark
                                                ? DjlColor.errorBorder
                                                : DjlColor.error,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Center(
                          child: Semantics(
                            button: true,
                            label: signed ? 'Edit profile' : 'Sign in',
                            child: GestureDetector(
                              onTap: signed ? _edit : () => showSignIn(c),
                              child: Stack(
                                alignment: Alignment.bottomCenter,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 9),
                                    child: Portrait(profile.avatar),
                                  ),
                                  if (signed)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: theme.colorScheme.surface,
                                        borderRadius: BorderRadius.circular(24),
                                        boxShadow: const [
                                          BoxShadow(
                                            blurRadius: 8,
                                            color: TravelPalette.shadowLight,
                                            offset: Offset(0, 2),
                                          ),
                                        ],
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          TravelIcon(
                                            TravelIcons.edit,
                                            size: 14,
                                            color: ink,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            trCopy(c, 'Edit'),
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          signed ? name : trCopy(c, 'Travel profile'),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -.6,
                          ),
                        ),
                        if (signed) ...[
                          const SizedBox(height: 4),
                          Text(
                            TravelerSession.demoAliases.containsKey(
                                  session.alias,
                                )
                                ? 'Test traveler'
                                : 'ID · ${session.alias!.replaceFirst("traveler_", "")}',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 9),
                          Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(30),
                                gradient: const LinearGradient(
                                  colors: [
                                    TravelPalette.goldLight,
                                    DjlColor.lemon,
                                    TravelPalette.lemonLight,
                                  ],
                                ),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 6,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    TravelIcon(
                                      TravelIcons.verified,
                                      color: DjlColor.ink,
                                      size: 16,
                                    ),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'DJL Travel member',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: DjlColor.ink,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ] else ...[
                          const SizedBox(height: 6),
                          Text(
                            trCopy(
                              c,
                              'Sign in to save your details and book faster next time.',
                            ),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: theme.colorScheme.onSurfaceVariant,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 18),
                          FilledButton(
                            key: const ValueKey('sign-in-open'),
                            onPressed: session.changing || session.restoring
                                ? null
                                : () => showSignIn(c),
                            child: Text(trCopy(c, 'Sign in')),
                          ),
                          TextButton(
                            onPressed: session.changing || session.restoring
                                ? null
                                : () => showSignIn(c, mode: AuthMode.create),
                            child: Text(trCopy(c, 'Create account')),
                          ),
                          if (session.error != null && session.failure == null)
                            Text(session.error!, textAlign: TextAlign.center),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    heading('Settings'),
                    SettingsGroup([
                      if (signed)
                        ProfileRow(
                          TravelIcons.identity,
                          'Traveler details',
                          _openDetails,
                          value: _saved == null
                              ? null
                              : _saved!
                              ? 'Saved'
                              : 'Not saved',
                        ),
                      if (signed)
                        ProfileRow(
                          TravelIcons.protection,
                          'Security',
                          () async {
                            if (!ready) await _restore();
                            if (!c.mounted) return;
                            if (ready) {
                              open(ProfileSecurity(profile));
                            } else {
                              ScaffoldMessenger.of(c).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Secure storage is unavailable.',
                                  ),
                                ),
                              );
                            }
                          },
                        ),
                      ProfileRow(
                        TravelIcons.translate,
                        'Language',
                        () => open(
                          ProfileOptions('Language', {
                            for (final name in languageNames.values)
                              name: TravelIcons.language,
                          }, 'Choose the language for DJL Travel.'),
                        ),
                        value:
                            languageNames[Localizations.localeOf(c)] ??
                            'English',
                      ),
                      if (widget.onInbox != null)
                        ProfileRow(
                          TravelIcons.alerts,
                          'Notifications',
                          widget.onInbox,
                        ),
                      ProfileRow(
                        TravelIcons.appearance,
                        'Theme',
                        () => open(
                          const ProfileOptions(
                            'Theme',
                            {
                              'Light': TravelIcons.day,
                              'Dark': TravelIcons.night,
                              'System': TravelIcons.device,
                            },
                            'Applies to your profile and personal settings.',
                          ),
                        ),
                        value: profileMode.value,
                      ),
                      ProfileRow(
                        TravelIcons.haptics,
                        'Haptic feedback',
                        () => open(
                          const ProfileOptions(
                            'Haptic feedback',
                            {
                              'Standard': TravelIcons.haptics,
                              'Light': TravelIcons.lightTouch,
                              'Off': TravelIcons.noHaptics,
                            },
                            'Choose a setting to feel a preview on supported devices.',
                          ),
                        ),
                        value: TravelFeedback.preference.value,
                      ),
                      if (services?.recentSearches case final recent?)
                        ProfileRow(
                          TravelIcons.history,
                          'Recent searches',
                          () => _showRecents(c, recent),
                        ),
                    ]),
                    heading('Help and privacy'),
                    SettingsGroup([
                      ProfileRow(TravelIcons.compass, 'App tour', () async {
                        final result = await Navigator.of(c).push<String>(
                          MaterialPageRoute(
                            builder: (ctx) => WelcomeTour(
                              member: signed,
                              onFinish: (v) => Navigator.pop(ctx, v),
                            ),
                          ),
                        );
                        if (!c.mounted ||
                            signed ||
                            result == null ||
                            result == 'guest') {
                          return;
                        }
                        await showSignIn(
                          c,
                          mode: result == 'create'
                              ? AuthMode.create
                              : AuthMode.signIn,
                        );
                      }),
                      ProfileRow(
                        TravelIcons.support,
                        'Help with a booking',
                        _openSupport,
                      ),
                      ProfileRow(
                        TravelIcons.document,
                        'Terms and conditions',
                        () => open(
                          legal('Terms and conditions', const {
                            'Test bookings':
                                'Use fictitious traveler details and test payment methods. This version does not issue tickets, reserve rooms or cars, or collect real payments.',
                            'Before you confirm':
                                'Check names, dates, currency, fees and cancellation rules on the final quote. If a quote expires, review the new total before continuing.',
                            'Changes and cancellations':
                                'Open My Trips for available actions and refund status. If a booking is pending, check its status before trying again.',
                            'Your account':
                                'Keep your password and authenticator key private. Sign out on shared devices.',
                          }),
                        ),
                      ),
                      ProfileRow(
                        TravelIcons.privacy,
                        'Privacy policy',
                        () => open(
                          legal('Privacy policy', const {
                            'Your profile':
                                'Your avatar, name, phone number and birthday are stored on this device in secure storage. Signing out keeps them for your next visit.',
                            'Booking details':
                                'Traveler details saved for checkout are stored separately with your account. You can remove them under Traveler details. Booking records are separate.',
                            'Searches and notifications':
                                'Recent searches and read status may be saved on your device. When search sync is on, new searches can be kept across devices for up to 90 days. Manage these under Recent searches.',
                            'Account security':
                                'Biometric checks run through your device. DJL Travel receives the result. Never share your authenticator setup key.',
                            'Questions':
                                'Open Help with a booking for support options.',
                          }),
                        ),
                      ),
                    ]),
                    if (widget.version.isNotEmpty ||
                        (services?.showEnvironmentBadge ?? false))
                      heading('About'),
                    SettingsGroup([
                      if (widget.version.isNotEmpty)
                        ProfileRow(
                          TravelIcons.info,
                          'Version',
                          null,
                          value: widget.version,
                        ),
                      if (services?.showEnvironmentBadge ?? false)
                        ProfileRow(
                          TravelIcons.sandbox,
                          providerSandbox ? 'Test mode' : 'Local demo',
                          null,
                        ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
