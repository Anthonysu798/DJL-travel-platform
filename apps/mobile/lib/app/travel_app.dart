import 'welcome.dart';
import 'session_reentry.dart';
import '../core/i18n.dart';
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:djl_contracts/djl_contracts.dart' show TravelProfile;

import '../core/app_router.dart';
import '../core/app_services.dart';
import '../core/travel_theme.dart';
import '../core/travel_navigation.dart';
import '../core/travel_routes.dart';
import '../features/account/presentation/pages/account_page.dart';
import '../features/home/data/home_boards.dart' show PlaceEntry;
import '../features/home/presentation/pages/explore_page.dart';
import '../features/home/presentation/pages/travel_home.dart';
import '../features/home/presentation/widgets/explore_boards.dart';
import '../features/trips/presentation/pages/trips_page.dart';
import '../ui/motion.dart';
import '../ui/shell/shell.dart';
import '../ui/theme.dart';
import '../ui/tokens.dart';

/// The app's theme: the DJL theme with the platform page transitions and
/// Hugeicons on Material's own back and close buttons.
ThemeData travelAppTheme({TargetPlatform? platform, String? assetPackage}) =>
    TravelTheme.light(platform: platform, assetPackage: assetPackage).copyWith(
      pageTransitionsTheme: djlPageTransitions,
      actionIconTheme: djlActionIcons,
    );

/// The traveler app: theme, router and the signed-in account boundary.
class TravelApp extends StatefulWidget {
  const TravelApp({required this.services, super.key})
    : routes = null,
      language = null,
      initial = TravelDestination.home;

  const TravelApp.embedded({
    required this.services,
    required TravelRoutes this.routes,
    required ValueNotifier<Locale?> this.language,
    required this.initial,
    super.key,
  });
  final TravelRoutes? routes;
  final ValueNotifier<Locale?>? language;
  final TravelDestination initial;
  final AppServices services;

  @override
  State<TravelApp> createState() => _TravelAppState();
}

class _TravelAppState extends State<TravelApp> {
  final _navigator = GlobalKey<NavigatorState>();
  final _topRoute = TopRouteObserver();
  late final _hero = MaterialApp.createMaterialHeroController();
  String? _previousAlias;
  bool _hasWindow = false;
  int _closingAccounts = 0;

  @override
  void initState() {
    super.initState();
    _previousAlias = widget.services.session.alias;
    widget.services.session.addListener(_accountChanged);
  }

  // Screens opened for one account never stay visible for another. When the
  // server ends the session (401), the traveler is told so and taken to
  // sign-in, never returned home silently (PM decision 15): checkout keeps
  // its page and signs in there (it has already cleared what was entered for
  // the account); any other screen closes and the sign-in sheet rises with
  // the "Your session ended" message. Once that sheet closes the traveler is
  // on Explore (PM decision 81, mobile.md 6.3).
  void _accountChanged() {
    final session = widget.services.session;
    final alias = session.alias;
    if (_previousAlias != null && alias != _previousAlias) {
      final expired = alias == null && session.ended;
      unawaited(_closeAccountScreens(expired, session.generation));
    }
    _previousAlias = alias;
  }

  // A pop starts an animation. The departing receipt and any sheets on
  // top of it can still paint until their overlay entries are removed.
  Future<void> _closeAccountScreens(bool expired, int generation) async {
    setState(() => _closingAccounts++);
    try {
      await WidgetsBinding.instance.endOfFrame;
      final navigator = _navigator.currentState;
      if (!mounted || navigator == null) return;
      final top = _topRoute.current?.settings.name;
      if (expired &&
          (top == CheckoutRoute.pathName || top == const SignInRoute().path)) {
        return;
      }
      final exits = <Future<dynamic>>[];
      navigator.popUntil((route) {
        if (route.isFirst) return true;
        if (route is TransitionRoute) exits.add(route.completed);
        return false;
      });
      if (expired && widget.services.session.generation == generation) {
        unawaited(
          navigator
              .pushNamed<bool>(
                const SignInRoute().path,
                arguments: const SignInRoute(),
              )
              .whenComplete(() {
                if (mounted) AppNavigator.exploreOf(navigator)?.call();
              }),
        );
      }
      await Future.wait(exits);
    } finally {
      if (mounted) setState(() => _closingAccounts--);
    }
  }

  @override
  void dispose() {
    widget.services.session.removeListener(_accountChanged);
    _topRoute.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // On a cold Android launch the engine may attach before the first window
    // metrics arrive. Do not lay out navigation in that zero-width frame.
    // Once mounted, retain the navigator through later metric changes.
    if (!_hasWindow && MediaQuery.sizeOf(context).isEmpty) {
      return const SizedBox.shrink();
    }
    _hasWindow = true;
    if (widget.routes != null) return _embedded(context);
    return AppScope(
      services: widget.services,
      child: ValueListenableBuilder<Locale?>(
        valueListenable: languagePreference,
        builder: (context, locale, _) => MaterialApp(
          locale: locale,
          supportedLocales: languageNames.keys,
          localeListResolutionCallback: resolveLanguage,
          localizationsDelegates: delegates,
          title: 'DJL Travel',
          debugShowCheckedModeBanner: false,
          theme: travelAppTheme(),
          // Bold Text and Increase Contrast reach the themed stock widgets as
          // they reach the DJL components; Reduce Motion reaches every screen
          // live (PM decision 104).
          builder: (context, child) => AnnotatedRegion(
            value: TravelTheme.systemOverlayStyle,
            child: DjlMotionScope(
              child: DjlReaderSettings(
                child: DjlFlightTextStyle(
                  child: _TestEnvironment(
                    services: widget.services,
                    closingAccount: _closingAccounts > 0,
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
          navigatorKey: _navigator,
          navigatorObservers: [_topRoute],
          onGenerateRoute: AppRouter.onGenerateRoute,
          onUnknownRoute: AppRouter.onUnknownRoute,
          home: widget.services.session.installCheck == null
              ? HomeShell(services: widget.services)
              : LaunchGate(
                  session: widget.services.session,
                  child: HomeShell(services: widget.services),
                ),
        ),
      ),
    );
  }

  Widget _embedded(BuildContext context) {
    final services = widget.services;
    final language = widget.language!;
    final hostLocale = Localizations.maybeLocaleOf(context);
    final navigator = NavigatorPopHandler<Object?>(
      onPopWithResult: (_) => _navigator.currentState?.maybePop(),
      child: HeroControllerScope(
        controller: _hero,
        child: Navigator(
          key: _navigator,
          observers: [_topRoute],
          initialRoute: Navigator.defaultRouteName,
          onGenerateRoute: (settings) {
            if (settings.name != Navigator.defaultRouteName) {
              return AppRouter.onGenerateRoute(settings);
            }
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => HomeShell(
                services: services,
                routes: widget.routes,
                initial: widget.initial,
              ),
            );
          },
          onUnknownRoute: AppRouter.onUnknownRoute,
        ),
      ),
    );
    // No nested MaterialApp, system chrome changes,
    // host messenger, global error hooks or host navigator registrations.
    return DefaultAssetBundle(
      bundle: services.assets,
      child: AppScope(
        services: services,
        child: TravelNavigation(
          navigator: _navigator,
          child: TravelLanguage(
            preference: language,
            child: ValueListenableBuilder<Locale?>(
              valueListenable: language,
              builder: (context, locale, _) => Localizations(
                locale: resolveLanguage([
                  locale ?? hostLocale ?? const Locale('en'),
                ], languageNames.keys),
                delegates: delegates,
                child: Theme(
                  data: travelAppTheme(assetPackage: services.assetPackage),
                  child: ScaffoldMessenger(
                    child: DjlMotionScope(
                      child: DjlReaderSettings(
                        child: DjlFlightTextStyle(
                          child: _TestEnvironment(
                            services: services,
                            closingAccount: _closingAccounts > 0,
                            child: navigator,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep the environment visible above every Travel route, including the
/// purchase dialog. Hosts retain ownership of their own bars and safe areas.
class _TestEnvironment extends StatelessWidget {
  const _TestEnvironment({
    required this.services,
    required this.child,
    required this.closingAccount,
  });
  final AppServices services;
  final bool closingAccount;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final profile = services.session.api.requiredProfile;
    final guarded = SessionReentry(
      session: services.session,
      closingAccount: closingAccount,
      child: child,
    );
    if (profile == null) return guarded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColoredBox(
          color: DjlColor.lemon,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 3, horizontal: 8),
              child: Text(
                trCopy(
                  context,
                  profile == TravelProfile.mock
                      ? 'Internal test · Mock bookings · No charges'
                      : 'Supplier sandbox · Test payments only',
                ),
                key: const ValueKey('travel-test-environment'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: DjlColor.onLemon,
                  fontWeight: FontWeight.w700,
                  decoration: TextDecoration.none,
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: MediaQuery.removePadding(
            context: context,
            removeTop: true,
            child: LayoutBuilder(
              builder: (context, constraints) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(size: constraints.biggest),
                child: guarded,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Home, Explore, My Trips and Profile (docs/design/mobile.md
/// 3.1), under one section bar: the iOS floating capsule, the Android
/// navigation bar, or the Android rail from 600 dp. New product kinds join
/// Explore instead of adding sections.
///
/// Explore keeps its own stack: its results open inside the section, so the
/// bar stays under them, and keep their state while the traveler visits
/// another section. Every other screen (detail, checkout, the receipt, a
/// sheet) opens above the shell on the app's navigator, so the bar hides
/// from detail onward, and the app's history holds the shell with its
/// results under it: Back from detail (the Android predictive gesture, its
/// preview and commit, the system Back, the iOS edge swipe) returns to the
/// results with the opened card where it was (PM decision 105).
///
/// Tapping the iOS status bar scrolls the visible scroll view of the page
/// shown to its top on the first tap: the section's root page (Explore, My
/// Trips, Account), or a results page pushed over Explore, whose own list
/// scrolls while Explore under it keeps its place (PM decisions 111 and
/// 123).
class HomeShell extends StatefulWidget {
  const HomeShell({
    required this.services,
    this.tabBarStyle,
    this.routes,
    this.initial = TravelDestination.home,
    super.key,
  });
  final TravelRoutes? routes;
  final TravelDestination initial;
  final AppServices services;

  /// The iOS tab bar drawing; defaults to the device's.
  final DjlTabBarStyle? tabBarStyle;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  // Signing in over a result must not destroy the controller that the
  // covered result is still using. Private controllers rotate separately.
  String? _homeOwner;
  GlobalKey<TravelHomeState> _currentHome = GlobalKey<TravelHomeState>();
  GlobalKey<TravelHomeState> get _homeKey {
    final session = widget.services.session;
    if (_homeOwner != null && _homeOwner != session.alias) {
      // A pushed result can still reference the editor while its route is
      // closing. Remember the previous owner until the shell is current.
      // Expiry must clear this draft just as an explicit sign-out does.
      if (ModalRoute.isCurrentOf(context) == false) return _currentHome;
      _currentHome = GlobalKey<TravelHomeState>();
    }
    _homeOwner = session.alias;
    return _currentHome;
  }

  late DjlSection _section = _sectionFor(widget.initial);

  // Keep Home's shared inbox reachable from Profile. Mount other tabs on
  // demand, retaining their navigators and scroll positions from then on.
  late final _visited = <DjlSection>{DjlSection.home, _section};
  Widget _tab(DjlSection section, Widget child) => _visited.contains(section)
      ? TickerMode(enabled: _section == section, child: child)
      : const SizedBox.shrink();

  DjlSection _sectionFor(TravelDestination target) => switch (target) {
    TravelDestination.home => DjlSection.home,
    TravelDestination.explore => DjlSection.explore,
    TravelDestination.trips => DjlSection.trips,
    TravelDestination.profile => DjlSection.account,
  };

  void _reportSelection() {
    widget.routes?.changed(switch (_section) {
      DjlSection.home => TravelDestination.home,
      DjlSection.explore => TravelDestination.explore,
      DjlSection.trips => TravelDestination.trips,
      DjlSection.account => TravelDestination.profile,
    });
  }

  bool _openDestination(TravelDestination target) {
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return false;
    _select(_sectionFor(target));
    return true;
  }

  NavigatorState? _navigator;
  final _explore = GlobalKey<NavigatorState>();

  /// The route on top of Explore's stack, so the bar's scroll-edge fade
  /// matches the page under it.
  final _exploreTop = TopRouteObserver();

  /// Whether Explore's own page has scrolled, so its content is under the
  /// status bar and the status bar's scroll edge shows.
  final _exploreScrolled = ValueNotifier(false);

  /// Holds Back on Explore's own stack while it is not the screen on top.
  final _exploreHold = _StackBackHold();

  /// Each section's root page scrolls on its own controller.
  final _rootScroll = {
    for (final section in DjlSection.values) section: ScrollController(),
  };

  /// What the iOS status bar tap scrolls (PM decision 123): the shell's
  /// [Scaffold] takes the tap (the engine sends it as a touch at the top
  /// left of the screen) and scrolls its [PrimaryScrollController], which
  /// finds, when the tap lands, the visible scroll view of the page shown:
  /// the section's root page, or the results page pushed over Explore (its
  /// own list; Explore under it keeps its place).
  late final _statusBarScroll = _StatusBarScroll(_statusBarTargets);

  Iterable<ScrollPosition> _statusBarTargets() {
    if (_section == DjlSection.explore && !_exploreAtRoot) {
      final top = _exploreTop.current;
      return top is ModalRoute ? _pageScroll(top.subtreeContext) : const [];
    }
    return _rootScroll[_section]!.positions;
  }

  bool get _exploreAtRoot {
    final top = _exploreTop.current?.settings.name;
    return top == null || top == Navigator.defaultRouteName;
  }

  /// Follows Explore's own page (vertical, outermost) as it scrolls; pages
  /// pushed over it draw their own top bar.
  bool _exploreScroll(ScrollNotification notification) {
    if (notification.depth == 0 &&
        notification.metrics.axis == Axis.vertical &&
        _exploreAtRoot) {
      _exploreScrolled.value = notification.metrics.pixels > 0;
    }
    return false;
  }

  /// Shared destination suggestions and sample fares for booking controls.
  late final _boards = HomeBoardsSource(
    browse: widget.services.homeBrowse,
    clock: widget.services.clock,
  );

  /// A place chosen on My Trips' board, for Explore to open.
  final _placeRequests = PlaceRequests();

  @override
  void initState() {
    super.initState();
    widget.routes?.select = _openDestination;
    if (widget.routes != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _reportSelection();
      });
    }
    unawaited(_boards.load());
  }

  /// A place on signed-out My Trips' board: Explore shows, back on its
  /// first screen, and opens the place as its own row does.
  void _openPlace(PlaceEntry entry) {
    _explore.currentState?.popUntil((route) => route.isFirst);
    _showExplore();
    _placeRequests.open(entry);
  }

  /// Checkout's "Check My Trips" (PM decision 24) selects this section.
  void _showTrips() => _select(DjlSection.trips);

  /// My Trips' "Start a search", and the close of a session-ended sign-in
  /// sheet (PM decision 81), select this section. Explore's own stack is
  /// kept: results hold no account data.
  void _showExplore() {
    if (_section != DjlSection.explore) _select(DjlSection.explore);
  }

  void _select(DjlSection section) {
    if (!mounted) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (section == _section) {
      // Choosing the current section again returns to its first screen, as
      // the platform tab bars do.
      if (section == DjlSection.home) {
        final scroll = _rootScroll[section]!;
        if (scroll.hasClients) {
          if (MediaQuery.disableAnimationsOf(context)) {
            scroll.jumpTo(0);
          } else {
            unawaited(
              scroll.animateTo(
                0,
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
              ),
            );
          }
        }
      }
      if (section == DjlSection.explore) {
        _explore.currentState?.popUntil((route) => route.isFirst);
      }
      return;
    }
    setState(() {
      _visited.add(section);
      _section = section;
    });
    _reportSelection();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final navigator = Navigator.maybeOf(context);
    if (identical(navigator, _navigator)) return;
    _unregister();
    _navigator = navigator;
    if (navigator != null) {
      AppNavigator.registerMyTrips(navigator, _showTrips);
      AppNavigator.registerExplore(navigator, _showExplore);
    }
  }

  void _unregister() {
    final previous = _navigator;
    if (previous == null) return;
    if (AppNavigator.myTripsOf(previous) == _showTrips) {
      AppNavigator.registerMyTrips(previous, null);
    }
    if (AppNavigator.exploreOf(previous) == _showExplore) {
      AppNavigator.registerExplore(previous, null);
    }
  }

  @override
  void dispose() {
    widget.routes?.select = null;
    _unregister();
    _exploreTop.dispose();
    _exploreScrolled.dispose();
    _exploreHold.dispose();
    for (final controller in _rootScroll.values) {
      controller.dispose();
    }
    _statusBarScroll.dispose();
    _boards.dispose();
    _placeRequests.dispose();
    super.dispose();
  }

  /// Match the active page through the safe area above the section bar.
  Color get _ground {
    if (_section == DjlSection.home || _section == DjlSection.account) {
      return DjlColor.paper;
    }
    if (_section == DjlSection.trips && widget.services.session.alias == null) {
      return DjlColor.paper;
    }
    if (_section != DjlSection.explore) return DjlColor.desk;
    final top = _exploreTop.current?.settings.name;
    return top == null || top == Navigator.defaultRouteName
        ? DjlColor.paper
        : DjlColor.desk;
  }

  Widget _exploreStack() {
    final stack = NavigatorPopHandler(
      // Android's Back and the predictive gesture close Explore's results
      // first, while the shell is the screen on top.
      enabled: _section == DjlSection.explore,
      onPopWithResult: (_) => _explore.currentState?.maybePop(),
      child: Navigator(
        key: _explore,
        observers: [_exploreTop, _exploreHold],
        onGenerateRoute: (settings) {
          if (settings.name == Navigator.defaultRouteName) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => PrimaryScrollController(
                controller: _rootScroll[DjlSection.explore]!,
                child: ColoredBox(
                  color: DjlColor.paper,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      ExplorePage(
                        services: widget.services,
                        boards: _boards,
                        placeRequests: _placeRequests,
                      ),
                      // Layout corrections can move content without emitting
                      // scroll notifications. Protect the clock independently
                      // of the animated scroll-edge fade.
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        height: MediaQuery.paddingOf(context).top,
                        child: const IgnorePointer(
                          child: ColoredBox(color: DjlColor.paper),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          return AppRouter.onGenerateRoute(settings);
        },
        onUnknownRoute: AppRouter.onUnknownRoute,
      ),
    );
    // Explore's content runs under the status bar: once it has scrolled,
    // the status bar's scroll edge keeps the clock clear of it.
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _exploreScroll,
          child: stack,
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: ValueListenableBuilder<bool>(
            valueListenable: _exploreScrolled,
            builder: (context, scrolled, _) =>
                StatusBarEdge(visible: scrolled && _exploreAtRoot),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final services = widget.services;
    // Explore's stack takes Back only while it is the screen on top: the
    // shell's own route is current (no detail, checkout or sheet over it)
    // and Explore is the section shown.
    _exploreHold.active =
        (ModalRoute.isCurrentOf(context) ?? true) &&
        _section == DjlSection.explore;
    return ListenableBuilder(
      listenable: Listenable.merge([services.session, _exploreTop]),
      builder: (context, _) {
        final session = services.session;
        final sections = IndexedStack(
          index: _section.index,
          children: [
            _tab(
              DjlSection.home,
              TravelHome(
                key: _homeKey,
                services: services,
                boards: _boards,
                scroll: _rootScroll[DjlSection.home]!,
                onProfile: () => _select(DjlSection.account),
                onTrips: _showTrips,
              ),
            ),
            _tab(DjlSection.explore, _exploreStack()),
            _tab(
              DjlSection.trips,
              SafeArea(
                top: false,
                bottom: false,
                child: PrimaryScrollController(
                  controller: _rootScroll[DjlSection.trips]!,
                  child: TripsPage(
                    key: ValueKey(session.generation),
                    session: session,
                    repository: services.trips,
                    displayed: _section == DjlSection.trips,
                    showDemoProfiles: services.showDemoProfiles,
                    onExplore: _showExplore,
                    onProduct: (index) {
                      _select(DjlSection.home);
                      _homeKey.currentState?.chooseProduct(index);
                    },
                    boards: _boards,
                    onPlace: _openPlace,
                    onFlight: (route) {
                      _explore.currentState?.popUntil((route) => route.isFirst);
                      _showExplore();
                      _placeRequests.openFlight(route);
                    },
                  ),
                ),
              ),
            ),
            _tab(
              DjlSection.account,
              SafeArea(
                bottom: false,
                child: PrimaryScrollController(
                  controller: _rootScroll[DjlSection.account]!,
                  child: AccountPage(
                    onInbox: () => _homeKey.currentState?.openUpdates(
                      showHome: () => _select(DjlSection.home),
                    ),
                    key: ValueKey(session.generation),
                    session: session,
                    repository: services.account,
                    displayed: _section == DjlSection.account,
                    showDemoProfiles: services.showDemoProfiles,
                  ),
                ),
              ),
            ),
          ],
        );
        if (djlUsesRail(context)) {
          return Scaffold(
            backgroundColor: _ground,
            body: Row(
              children: [
                DjlNavigationRail(selected: _section, onSelected: _select),
                Expanded(child: sections),
              ],
            ),
          );
        }
        // The scaffold scrolls its primary controller when the iOS status
        // bar is tapped: the visible scroll view of the page shown.
        return PrimaryScrollController(
          controller: _statusBarScroll,
          child: Scaffold(
            backgroundColor: _ground,
            // Propagate the bar inset to each scroll view.
            extendBody: true,
            body: sections,
            bottomNavigationBar: DjlTabBar(
              selected: _section,
              onSelected: _select,
              ground: _ground,
              style: widget.tabBarStyle,
            ),
          ),
        );
      },
    );
  }
}

/// The page's own vertical scroll view under [context] (a route's page):
/// what the route's [PrimaryScrollController] scrolls, or else the outermost
/// vertical scrollable the page builds.
Iterable<ScrollPosition> _pageScroll(BuildContext? context) {
  if (context == null || !context.mounted) return const [];
  final primary = PrimaryScrollController.maybeOf(context);
  if (primary != null && primary.hasClients) return primary.positions;
  // Breadth first, so the outermost vertical scrollable is found first.
  final queue = <Element>[context as Element];
  for (var next = 0; next < queue.length; next++) {
    final element = queue[next];
    if (element is StatefulElement && element.state is ScrollableState) {
      final position = (element.state as ScrollableState).position;
      if (position.axis == Axis.vertical) return [position];
    }
    element.visitChildren(queue.add);
  }
  return const [];
}

/// The shell's primary scroll controller for the iOS status bar tap: it
/// scrolls the positions [_targets] finds when the tap lands, so the first
/// tap reaches the page on screen whichever page that is.
class _StatusBarScroll extends ScrollController {
  _StatusBarScroll(this._targets);

  final Iterable<ScrollPosition> Function() _targets;

  @override
  bool get hasClients => _targets().isNotEmpty;

  @override
  Future<void> animateTo(
    double offset, {
    required Duration duration,
    required Curve curve,
  }) => Future.wait([
    for (final position in _targets().toList())
      position.animateTo(offset, duration: duration, curve: curve),
  ]);
}

/// Holds Back on every route of a section's own stack while that stack is
/// not the screen on top (PM decision 105): a screen opened above the shell
/// (detail, checkout, the receipt, a sheet) covers it, or another section
/// is shown. A route is current in its own navigator even when the shell is
/// covered, so without the hold Android's predictive Back would start on
/// the hidden results as well as on the screen on top, and committing it
/// from hotel detail would close the results too, landing on Explore.
///
/// It registers itself with each route pushed on the stack it observes
/// (the stack's first page takes no Back gesture anyway, and holding it
/// would claim the system Back from a section's root); while it is
/// [active] it allows every pop, so Back inside the shown stack works as
/// before.
class _StackBackHold extends NavigatorObserver {
  final _hold = _HoldEntry();

  set active(bool value) => _hold.canPop.value = value;

  void dispose() => _hold.canPop.dispose();

  void _add(Route<dynamic>? route) {
    if (route is ModalRoute && !route.isFirst) route.registerPopEntry(_hold);
  }

  void _drop(Route<dynamic>? route) {
    if (route is ModalRoute) route.unregisterPopEntry(_hold);
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _drop(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _drop(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    _drop(oldRoute);
    _add(newRoute);
  }
}

class _HoldEntry extends PopEntry<Object?> {
  final canPop = ValueNotifier(true);

  @override
  ValueListenable<bool> get canPopNotifier => canPop;
}

/// Tracks the route on top of a navigator: the app's, so a session that
/// ends can leave a screen that signs in by itself (checkout) where it is,
/// and Explore's, so the section bar knows the page under it. It notifies
/// its listeners when the top route changes.
class TopRouteObserver extends NavigatorObserver with ChangeNotifier {
  Route<dynamic>? current;
  bool _disposed = false;

  void _set(Route<dynamic>? route) {
    if (identical(route, current)) return;
    current = route;
    // Navigator callbacks run while the navigator builds; listeners rebuild
    // after the frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _set(previousRoute);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route == current) _set(previousRoute);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == current) _set(newRoute);
  }
}

/// The theme's text style over the app's navigator (PM decisions 111 and
/// 125 (8)): a Hero flight draws its shuttle in the navigator's overlay,
/// outside every page's [Material], so text inside a flying photograph
/// (the "Property photo unavailable" panel, flying or held and crossfading
/// under reduced motion) would otherwise take Flutter's fallback style, red
/// with a yellow double underline. Every page sets its own style through
/// its [Material]; only text drawn outside a page (the flights) reads this
/// one.
class DjlFlightTextStyle extends StatelessWidget {
  const DjlFlightTextStyle({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DefaultTextStyle(
      style: theme.textTheme.bodyMedium ?? const TextStyle(),
      child: child,
    );
  }
}
