import "../core/travel_icons.dart";
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/app_router.dart';
import '../core/traveler_session.dart';
import '../core/feedback.dart';
import '../core/i18n.dart';
import '../core/install_check.dart';
import '../features/home/presentation/widgets/home_art.dart'
    show homeAtlasImage;
import '../ui/ui.dart';
import '../features/account/presentation/pages/sign_in_page.dart';

bool showWelcome({
  required bool fresh,
  required bool started,
  required bool done,
  required bool guest,
  required bool deep,
}) => guest && !deep && !done && (fresh || started);

class LaunchGate extends StatefulWidget {
  const LaunchGate({required this.session, required this.child, super.key});
  final TravelerSession session;
  final Widget child;
  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate> {
  bool? show;
  bool busy = false;
  int page = 0;
  static const key = 'djl.tour.v1';
  @override
  void initState() {
    super.initState();
    unawaited(restore());
  }

  bool _warmed = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_warmed) return;
    _warmed = true;
    // Decode public art while the install check runs. Neither image blocks
    // session restore, the tour, or a direct navigation request.
    unawaited(precacheImage(homeAtlasImage, context));
    unawaited(
      precacheImage(
        const ResizeImage(
          AssetImage('assets/images/home/pilot.png'),
          width: 320,
        ),
        context,
      ),
    );
  }

  Future<void> restore() async {
    final session = widget.session;
    final state = await session.installCheck!.done;
    int? saved;
    try {
      saved = await SharedPreferencesAsync().getInt(key);
    } catch (_) {}
    if (!mounted) return;
    final route = WidgetsBinding.instance.platformDispatcher.defaultRouteName;
    final should = showWelcome(
      fresh: state == InstallState.cleared,
      started: saved != null && saved >= 0,
      done: saved == -1,
      guest: session.alias == null,
      deep: route != '/' && route.isNotEmpty,
    );
    if (should) unawaited(store(saved ?? 0));
    setState(() {
      show = should;
      page = (saved ?? 0).clamp(0, 2);
    });
  }

  Future<void> writes = Future.value();
  Future<void> store(int i) => writes = writes.then((_) => writePage(i));
  Future<void> writePage(int i) async {
    try {
      await SharedPreferencesAsync().setInt(key, i);
    } catch (_) {}
  }

  Future<void> finish(String action) async {
    if (busy) return;
    busy = true;
    await store(-1);
    if (!mounted) return;
    setState(() => show = false);
    if (action != 'guest') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && widget.session.alias == null) {
          AppNavigator.push(
            context,
            SignInRoute(
              mode: action == 'create' ? AuthMode.create : AuthMode.signIn,
            ),
          );
        }
      });
    }
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
    listenable: widget.session,
    builder: (c, _) {
      if (show == false || widget.session.alias != null) return widget.child;
      if (show == null || widget.session.restoring) {
        return const ColoredBox(
          color: DjlColor.ink,
          child: Center(child: HorizonMark(size: 100)),
        );
      }
      return WelcomeTour(initial: page, onPage: store, onFinish: finish);
    },
  );
}

class WelcomeTour extends StatefulWidget {
  const WelcomeTour({
    required this.onFinish,
    this.onPage,
    this.initial = 0,
    this.member = false,
    super.key,
  });
  final ValueChanged<String> onFinish;
  final ValueChanged<int>? onPage;
  final int initial;
  final bool member;
  @override
  State<WelcomeTour> createState() => _WelcomeTourState();
}

class _WelcomeTourState extends State<WelcomeTour> {
  static const pages = [
    (
      'Find a place to go',
      'Browse by mood or let Surprise me pick a destination.',
      'destinations/banff.webp',
    ),
    (
      'Make a plan',
      'Choose dates, compare flights and find a stay or rental car.',
      'home/tour-plan.webp',
    ),
    (
      'Keep trips together',
      'Open your reservations, receipts and refund updates in My Trips.',
      'home/journey-case.webp',
    ),
  ];
  late final controller = PageController(initialPage: widget.initial);
  late int index = widget.initial;
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void jump(int i) {
    if (DjlMotion.reduced(context)) {
      controller.jumpToPage(i);
    } else {
      controller.animateToPage(
        i,
        duration: DjlMotion.enter,
        curve: DjlMotion.ease,
      );
    }
  }

  // Reserve the translated text at the reader's actual size before giving
  // space to the photograph. The page can still scroll on very short views.
  double _height(
    BuildContext context,
    String text,
    TextStyle style,
    double width,
  ) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      locale: Localizations.localeOf(context),
    )..layout(maxWidth: width);
    final height = painter.height.ceilToDouble();
    painter.dispose();
    return height;
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final last = index == pages.length - 1;
    final small =
        MediaQuery.sizeOf(c).height < 640 ||
        MediaQuery.textScalerOf(c).scale(16) > 20;
    return PopScope(
      canPop: index == 0,
      onPopInvokedWithResult: (pop, _) {
        if (!pop && index > 0) jump(index - 1);
      },
      child: Scaffold(
        backgroundColor: DjlColor.paper,
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 610),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        if (index > 0)
                          TextButton(
                            onPressed: () => jump(index - 1),
                            child: Text(trCopy(c, 'Back')),
                          )
                        else
                          const HorizonMark(size: 32),
                        const Spacer(),
                        TextButton(
                          onPressed: () => widget.onFinish('guest'),
                          child: Text(trCopy(c, 'Skip')),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: PageView.builder(
                      controller: controller,
                      itemCount: pages.length,
                      onPageChanged: (i) {
                        TravelFeedback.selectionClick();
                        setState(() => index = i);
                        widget.onPage?.call(i);
                      },
                      itemBuilder: (c, i) {
                        final (title, body, asset) = pages[i];
                        final heading = trCopy(c, title);
                        final description = trCopy(c, body);
                        final titleStyle = t.geist(
                          small ? 27 : 33,
                          770,
                          trackingEm: -.034,
                          height: 1.08,
                        );
                        final bodyStyle = t.geist(
                          16,
                          460,
                          color: t.secondary,
                          height: 1.42,
                        );
                        const padding = EdgeInsets.fromLTRB(18, 8, 18, 12);
                        final photoGap = small ? 12.0 : 22.0;
                        const textGap = 10.0;
                        return LayoutBuilder(
                          builder: (c, box) {
                            final width = math.max(
                              0.0,
                              box.maxWidth - padding.horizontal,
                            );
                            final copyHeight =
                                _height(c, heading, titleStyle, width) +
                                _height(c, description, bodyStyle, width);
                            final remaining =
                                box.maxHeight -
                                padding.vertical -
                                photoGap -
                                textGap -
                                copyHeight;
                            final photoHeight = math.min(
                              box.maxHeight * (small ? .48 : .69),
                              math.max(48.0, remaining),
                            );
                            return SingleChildScrollView(
                              padding: padding,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(
                                    height: photoHeight,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(24),
                                      child: AnimatedBuilder(
                                        animation: controller,
                                        child: Image.asset(
                                          'assets/images/$asset',
                                          fit: i != 2
                                              ? BoxFit.cover
                                              : BoxFit.contain,
                                          excludeFromSemantics: true,
                                        ),
                                        builder: (c, child) {
                                          final dx =
                                              controller.hasClients &&
                                                  controller
                                                      .position
                                                      .hasContentDimensions &&
                                                  !DjlMotion.reduced(c)
                                              ? (controller.page! - i).clamp(
                                                  -1.0,
                                                  1.0,
                                                )
                                              : 0.0;
                                          return Transform.translate(
                                            offset: Offset(18 * dx, 0),
                                            child: Transform.scale(
                                              scale: i != 2
                                                  ? 1.12
                                                  : 1 - .06 * dx.abs(),
                                              child: child,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                  ),
                                  SizedBox(height: photoGap),
                                  Text(heading, style: titleStyle),
                                  const SizedBox(height: textGap),
                                  Text(description, style: bodyStyle),
                                ],
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < 3; i++)
                        Pressable(
                          onTap: () => jump(i),
                          selected: i == index,
                          semanticLabel: trCopy(c, pages[i].$1),
                          child: AnimatedContainer(
                            duration: DjlMotion.of(c, DjlMotion.state),
                            width: 38,
                            height: 5,
                            decoration: BoxDecoration(
                              color: i == index
                                  ? DjlColor.ink
                                  : DjlColor.hairline,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                    child: DjlPill(
                      trCopy(
                        c,
                        last
                            ? (widget.member ? 'Done' : 'Continue as guest')
                            : 'Next',
                      ),
                      expand: true,
                      trailingIcon: TravelIcons.routeArrow,
                      onPressed: () =>
                          last ? widget.onFinish('guest') : jump(index + 1),
                    ),
                  ),
                  if (last && !widget.member)
                    Row(
                      children: [
                        for (final (label, action) in [
                          ('Sign in', 'signin'),
                          ('Create account', 'create'),
                        ])
                          Expanded(
                            child: TextButton(
                              onPressed: () => widget.onFinish(action),
                              child: Text(
                                trCopy(c, label),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
