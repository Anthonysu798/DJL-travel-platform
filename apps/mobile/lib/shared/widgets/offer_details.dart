import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../../core/app_router.dart';
import '../../core/app_services.dart';
import '../../core/deadline_watch.dart';
import '../../ui/actions.dart' show DjlPill, PillTone;
import '../../ui/documents.dart' show KeptBinding, KeptText;
import '../../ui/layout.dart' show HoldRoom, ReserveRoom;
import '../../ui/money.dart' show LedgerRow, LedgerTotal;
import '../../ui/price_stub.dart';
import '../../ui/shell/shell.dart' show DjlNavBar;
import '../../ui/theme.dart' show djlSystemOverlayStyle;
import '../../ui/tokens.dart';
import '../../ui/type.dart';
import '../offer_kinds/offer_kind_view.dart';
import 'travel_widgets.dart';

/// Details and price terms for one offer of any supported kind.
///
/// Left open past the deadline of the offer's cancellation tier, the screen
/// rebuilds at that instant and the dated tier reads as ended.
///
/// The top bar is the shell's [DjlNavBar] (PM decision 89): the iOS glass
/// back circle or the Android back arrow, both drawing Hugeicons, and the
/// kind's `detailsTitle` as the route's one landmark ("Hotel details").
///
/// The kind lays the page out through [OfferKindView]'s hooks (mobile.md
/// 6.7 to 6.9), each off by default:
/// - `offerHero`: a full-bleed photograph under the status bar with the
///   glass back over it; the white sheet slides 28 pt over its foot, and the
///   navigation title fades in over a Paper bar once it has scrolled away.
/// - `offerLead`: what reads above the name (the category pill), so the
///   page reads photo, lead, name, place, then `offerSections`.
/// - `offerCancellationTimeline`: a "Cancellation" section before "Price
///   details": the terms sentence and the kind's timeline in one polite
///   live region.
/// - `priceDetailsTier`: the toned tier block in the price details sheet.
///
/// An offer that cannot be booked keeps "This offer is unavailable. Choose
/// another option." and offers "Back to results" (PM decision 85).
///
/// By default the page ends with its own "Review final quote" button. A
/// screen package opts into the Ink price stub with [priceStub] (PM decision
/// 66, mobile.md 6.7).
class OfferDetails extends StatelessWidget {
  const OfferDetails({
    required this.offer,
    this.priceStub = false,
    this.priceStubCaption,
    this.kindView,
    super.key,
  });
  final Offer offer;

  /// The view that lays the page out; the offer kind's own view by default
  /// ([offerKindView]). A kind's detail entry point may pass a view of its
  /// kind that adopts more of the layout hooks.
  final OfferKindView? kindView;

  /// Ends the page with the [PriceStub] instead of its own button.
  ///
  /// - The stub leads with the total the page's "Price details" shows (the
  ///   stay total, property fee included, when part is paid at the
  ///   property), over [priceStubCaption].
  /// - Its action is the same "Review final quote", opening checkout at most
  ///   once per offer, as the button does.
  /// - Its facts open the [PriceDetailsSheet] (the page's price rows, the
  ///   total under the double rule, the cancellation lines, and the stub as
  ///   its foot) by tap or by the custom semantics action "Show price
  ///   details" ([showPriceDetailsLabel]).
  /// - It floats over the page through [PriceStubLayout], and unpins into
  ///   the end of the page from 150% text, with the keyboard open, or in a
  ///   viewport shorter than 480 pt. Its semantics sort after the page,
  ///   facts then action.
  /// - The page body carries the key [pageBodyKey]. The stub repeats the
  ///   page's total, so a test that expects the total once scopes its finder
  ///   to the page body (`inPage()`), and also finds it once in the stub
  ///   (PM decision 61, item 12).
  /// - An offer that cannot be booked shows no stub and keeps the
  ///   unavailable notice; a kind this build cannot show keeps the
  ///   unsupported page.
  ///
  /// Off by default: the page, its keys and its semantics are unchanged.
  final bool priceStub;

  /// The stub's caption under the amount ("2 nights · Jan 8 – 10"); the
  /// total's label ("Stay total", "Trip total", "Rental total") by default.
  final String? priceStubCaption;

  /// The key of the page body (everything above the stub) when [priceStub]
  /// is on.
  static const pageBodyKey = ValueKey('page-body');

  /// The stub's action, word for word as the page's own button.
  static const reviewFinalQuoteLabel = 'Review final quote';

  /// The sentence an offer that cannot be booked keeps.
  static const unavailableMessage =
      'This offer is unavailable. Choose another option.';

  /// The way back from an unavailable offer (PM decision 85).
  static const backToResultsLabel = 'Back to results';

  /// The hero photograph's height, and how far the sheet rides over it.
  static const heroHeight = 372.0;
  static const sheetOverlap = 28.0;

  @override
  Widget build(BuildContext context) {
    final view = kindView ?? offerKindView(offer.kind);
    if (view == null) {
      // Fail closed: an unknown kind is never rendered or booked as another.
      return Scaffold(
        backgroundColor: DjlColor.paper,
        body: _DetailFrame(
          title: 'Trip details',
          body: TravelScroll(
            children: [
              Heading(offer.title, large: true),
              const SizedBox(height: 16),
              const Notice(unsupportedKindMessage),
            ],
          ),
        ),
      );
    }
    final payAtProperty = view.hasPayAtProperty && offer.propertyFeeMinor > 0;
    final status = cancellationStatusOf(offer.details);
    // Offer detail sits on Paper (DESIGN.md native grounds).
    return Scaffold(
      backgroundColor: DjlColor.paper,
      body: DeadlineWatch(
        clock: clockIn(context),
        instants: [status?.deadlineAt],
        builder: (context) {
          final hero = view.offerHero(context, offer);
          Widget page({Widget? footer}) => hero == null
              ? _body(context, view, status, payAtProperty, footer: footer)
              : _heroBody(
                  context,
                  view,
                  status,
                  payAtProperty,
                  hero: hero,
                  footer: footer,
                );
          final Widget body;
          if (!priceStub || !offer.capabilities.contains('book')) {
            body = page();
          } else {
            body = PriceStubLayout(
              stub: _stub(context, view, payAtProperty),
              builder: (context, footer) => page(footer: footer),
            );
          }
          return _DetailFrame(
            title: view.detailsTitle,
            heroExtent: hero == null ? null : heroHeight - sheetOverlap,
            body: body,
          );
        },
      ),
    );
  }

  /// The total the page's "Price details" ends on.
  int _totalMinor(bool payAtProperty) => payAtProperty
      ? offer.totalMinor + offer.propertyFeeMinor
      : offer.totalMinor;

  String _caption(OfferKindView view, bool payAtProperty) =>
      priceStubCaption ?? (payAtProperty ? 'Stay total' : view.totalLabel);

  PriceStub _stub(
    BuildContext context,
    OfferKindView view,
    bool payAtProperty, {
    bool sheetOpen = false,
    VoidCallback? onOpen,
    VoidCallback? onAction,
  }) => PriceStub(
    lead: money(_totalMinor(payAtProperty), offer.currency),
    caption: _caption(view, payAtProperty),
    action: reviewFinalQuoteLabel,
    sheetOpen: sheetOpen,
    inFlow: sheetOpen ? true : null,
    // Single-flight (PM decision 20), as the page's own button.
    onAction: onAction ?? () => AppNavigator.openCheckout(context, offer),
    onOpen: onOpen ?? () => _showPriceDetails(context, view, payAtProperty),
  );

  /// The price details sheet: the page's price rows, the total under the
  /// double rule, the kind's toned tier block, and the stub as its foot.
  Future<void> _showPriceDetails(
    BuildContext context,
    OfferKindView view,
    bool payAtProperty,
  ) {
    final currency = offer.currency;
    final tier = view.priceDetailsTier(offer, nowIn(context));
    return showPriceDetailsSheet(
      context,
      Builder(
        builder: (sheet) => PriceDetailsSheet(
          rows: [
            for (final (label, amount) in view.priceRows(offer))
              LedgerRow(label, amount),
            if (payAtProperty) ...[
              LedgerRow('Pay now', money(offer.totalMinor, currency)),
              LedgerRow(
                'Pay at property',
                money(offer.propertyFeeMinor, currency),
              ),
            ],
          ],
          total: LedgerTotal(
            payAtProperty ? 'Stay total' : view.totalLabel,
            money(_totalMinor(payAtProperty), currency),
            caption: view.totalCaption(offer),
          ),
          tier: tier,
          stub: Padding(
            padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: _stub(
              context,
              view,
              payAtProperty,
              sheetOpen: true,
              // The facts close the sheet; the action closes it and opens
              // checkout from the page.
              onOpen: () => Navigator.of(sheet).pop(),
              onAction: () {
                Navigator.of(sheet).pop();
                AppNavigator.openCheckout(context, offer);
              },
            ),
          ),
        ),
      ),
    );
  }

  /// The page in reading order: the lead, the name and place, the kind's
  /// sections, the Cancellation section when the kind has one, the price
  /// details, then (without a timeline) the terms and the tier lines.
  List<Widget> _content(
    BuildContext context,
    OfferKindView view,
    CancellationStatus? status,
    bool payAtProperty,
  ) {
    final now = nowIn(context);
    final t = DjlType.of(context);
    final lead = view.offerLead(context, offer);
    final timeline = view.offerCancellationTimeline(context, offer, now);
    // While free cancellation is over (tier late or none), and once the
    // tier's deadline has passed (on this open screen, or since it was
    // read), the tier alone explains the fee: the generic terms would read
    // as a promise. Without a tier the generic terms stand alone.
    Widget? termsAt(DateTime at) => hidesGenericTerms(status, now: at)
        ? null
        // Drawn as written; its units ("24 hours", "USD 15.00") bound
        // only where a line would split one (PM decisions 93 and 124).
        : KeptText(
            trCopy(context, offer.terms),
            style: t.geist(15, 450, height: 1.45),
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          );
    final terms = termsAt(now);
    // The section as it will read once its deadline passes, while that is
    // still ahead: its room is reserved, so the swap never pushes the page
    // down (PM decision 92).
    final deadline = DateTime.tryParse(status?.deadlineAt ?? '');
    final ended = hasEnded(status, now);
    final endedTimeline = timeline == null || ended || deadline == null
        ? null
        : view.offerCancellationTimeline(context, offer, deadline);
    Widget section(Widget? terms, Widget timeline) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (terms != null) ...[terms, const SizedBox(height: 14)],
        timeline,
      ],
    );
    return [
      if (lead.isNotEmpty) ...[...lead, const SizedBox(height: DjlSpace.sm)],
      Heading(offer.title, large: true),
      const SizedBox(height: 6),
      KeptText(
        trCopy(context, offer.subtitle),
        style: t.geist(16, 450, color: t.secondary),
        plainWhenSafe: true,
      ),
      const SizedBox(height: DjlSpace.lg),
      ...view.offerSections(context, offer),
      if (timeline != null) ...[
        const SizedBox(height: DjlSpace.xxl),
        const Heading('Cancellation'),
        const SizedBox(height: DjlSpace.sm),
        // The terms and the timeline are one polite live region: a deadline
        // passing while the page is open is announced once, in place. The
        // section takes the room of the taller of its two readings before
        // the deadline, and keeps it after (the terms hide, the step reads
        // the ended sentence), so nothing after it moves (PM decision 92).
        HoldRoom(
          hold: ended,
          child: ReserveRoom(
            reserve: endedTimeline == null
                ? null
                : section(termsAt(deadline!), endedTimeline),
            child: Semantics(
              container: true,
              liveRegion: true,
              child: section(terms, timeline),
            ),
          ),
        ),
      ],
      const SizedBox(height: DjlSpace.xxl),
      // The web's heading for the money section.
      const Heading('Price details'),
      const SizedBox(height: DjlSpace.xs),
      for (final (label, amount) in view.priceRows(offer))
        BookingLine(label, amount),
      if (payAtProperty) ...[
        BookingLine('Pay now', money(offer.totalMinor, offer.currency)),
        BookingLine(
          'Pay at property',
          money(offer.propertyFeeMinor, offer.currency),
        ),
      ],
      // The binding total under the double rule, set large with what it
      // covers under its label ("2 nights · 1 guest"), as the comps end the
      // money (PM decision 92).
      LedgerTotal(
        payAtProperty ? 'Stay total' : view.totalLabel,
        money(_totalMinor(payAtProperty), offer.currency),
        caption: view.totalCaption(offer),
      ),
      const SizedBox(height: DjlSpace.xs),
      if (timeline == null) ...[
        ?terms,
        // The tier the server computed (contract 1.2.2). Without it only
        // the terms above are shown; once its deadline has passed it reads
        // as ended, never as a promise.
        ...view.offerCancellation(offer, now),
      ],
      const SizedBox(height: DjlSpace.xl),
    ];
  }

  /// The page's own close when it ends without the stub: "Review final
  /// quote", or for an offer that cannot be booked the unavailable sentence
  /// and "Back to results".
  List<Widget> _ending(BuildContext context) => [
    if (offer.capabilities.contains('book'))
      FilledButton(
        // Single-flight (PM decision 20): a second tap while this offer's
        // checkout is opening or open does not stack another checkout.
        onPressed: () => AppNavigator.openCheckout(context, offer),
        child: Text(trCopy(context, reviewFinalQuoteLabel)),
      )
    else ...[
      const Notice(unavailableMessage),
      const SizedBox(height: DjlSpace.sm),
      DjlPill(
        backToResultsLabel,
        tone: PillTone.outline,
        expand: true,
        onPressed: () => AppNavigator.backToResults(context),
      ),
    ],
  ];

  Widget _body(
    BuildContext context,
    OfferKindView view,
    CancellationStatus? status,
    bool payAtProperty, {
    Widget? footer,
  }) {
    final content = _content(context, view, status, payAtProperty);
    if (footer != null) {
      // With the price stub, the page body is keyed on its own, and the
      // stub's spacer (floating) or the stub itself (in the page) ends the
      // page outside it, so a total counted in the page body is the page's.
      return TravelScroll(
        bodyKey: pageBodyKey,
        footer: footer,
        children: content,
      );
    }
    return TravelScroll(children: [...content, ..._ending(context)]);
  }

  /// The page under a hero photograph: the photo full bleed (with a scrim
  /// under the status bar), then the white sheet with 28 pt top corners
  /// riding 28 pt over its foot, holding the page in a column at most 640
  /// wide that starts 28 pt under the sheet's edge. The bottom inset is
  /// padding inside the list.
  Widget _heroBody(
    BuildContext context,
    OfferKindView view,
    CancellationStatus? status,
    bool payAtProperty, {
    required Widget hero,
    Widget? footer,
  }) {
    final content = _content(context, view, status, payAtProperty);
    final children = footer == null
        ? [...content, ..._ending(context)]
        : content;
    final bottom = MediaQuery.paddingOf(context).bottom + DjlSpace.xxl;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = math.max(
          DjlSpace.gutter,
          (constraints.maxWidth - 640) / 2 + DjlSpace.gutter,
        );
        return CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            // The photo, with the sheet's rounded top riding over its last
            // 28 pt (one box, so the sheet's edge paints over the photo).
            SliverToBoxAdapter(
              child: SizedBox(
                height: heroHeight,
                child: Stack(
                  fit: StackFit.expand,
                  clipBehavior: Clip.none,
                  children: [
                    _HeroPhoto(child: hero),
                    const _SheetEdge(),
                  ],
                ),
              ),
            ),
            DecoratedSliver(
              decoration: const BoxDecoration(color: DjlColor.paper),
              sliver: SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  side,
                  0,
                  side,
                  footer == null ? bottom : 0,
                ),
                sliver: SliverList(
                  key: footer == null ? null : pageBodyKey,
                  delegate: SliverChildListDelegate(children),
                ),
              ),
            ),
            if (footer != null)
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 0, side, bottom),
                sliver: SliverToBoxAdapter(child: footer),
              ),
          ],
        );
      },
    );
  }
}

/// The hero photograph at [OfferDetails.heroHeight], with an Ink scrim under
/// the status bar so its light glyphs and the glass back read on any photo.
class _HeroPhoto extends StatelessWidget {
  const _HeroPhoto({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: OfferDetails.heroHeight,
    width: double.infinity,
    child: Stack(fit: StackFit.expand, children: [child, const _HeroScrim()]),
  );
}

/// The Ink scrim under the status bar at the top of the hero photograph.
class _HeroScrim extends StatelessWidget {
  const _HeroScrim();

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ExcludeSemantics(
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          height: MediaQuery.paddingOf(context).top + 96,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                DjlColor.ink.withValues(alpha: .42),
                DjlColor.ink.withValues(alpha: 0),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// The white sheet's rounded top edge riding over the photograph's foot,
/// 1 pt past the photo's box, so no seam shows where the sheet continues at
/// a fractional pixel.
class _SheetEdge extends StatelessWidget {
  const _SheetEdge();

  /// The edge itself, without its place.
  static const box = ExcludeSemantics(
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DjlRadius.document),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => const Positioned(
    left: 0,
    right: 0,
    bottom: -1,
    height: OfferDetails.sheetOverlap + 1,
    child: box,
  );
}

/// What the detail draws over its hero photograph, carried by the
/// photograph while it flies (PM decision 125 (8)).
///
/// A Hero flight draws the photograph above every page, so the page's own
/// glass Back, the Ink scrim under the status bar and the white sheet's
/// rounded top edge sat under it for the whole flight and appeared in one
/// frame when it ended. Wrapped around the photograph a kind gives as its
/// hero ([OfferKindView.offerHero]), this carries them on the photograph as
/// it flies in (the push; under reduced motion the photograph is held and
/// crossfades, and they fade in on it): they ride with it, fade in with the
/// route's animation over its later part, and land exactly where the page
/// draws its own. The page's own Back hands over to the carried one as it
/// fades in (their opacities add up to one, so Back is never doubled and
/// never missing) and takes over again in the frame the flight ends. On the
/// page itself it is just the photograph; a pop is unchanged.
///
/// On iOS the push slides the page in from the side while the photograph
/// flies over it, so a Back riding on either would travel. There the Back
/// does not ride (PM decision 129 (15)): the page's own is hidden for the
/// whole flight and the flight draws one Back above everything, pinned
/// where the page draws its own at rest, fading in over the early part of
/// the push. Every frame shows one Back circle in one place, and the page's
/// own takes over there in the frame the flight ends.
class DetailHeroChrome extends StatefulWidget {
  const DetailHeroChrome({required this.route, required this.child, super.key});

  /// The detail's route, read where the page builds its photograph.
  final ModalRoute<dynamic>? route;

  /// The photograph.
  final Widget child;

  static final _shown = Expando<ProxyAnimation>('detail chrome shown');

  /// How far the page's own Back on [route] shows: handing over to the one
  /// a flight carries. An animation, so a flight can switch it while the
  /// overlay builds, repainting only.
  static ProxyAnimation shownOn(ModalRoute<dynamic> route) =>
      _shown[route] ??= ProxyAnimation(kAlwaysCompleteAnimation);

  @override
  State<DetailHeroChrome> createState() => _DetailHeroChromeState();
}

class _DetailHeroChromeState extends State<DetailHeroChrome> {
  Animation<double>? _flight;
  CurvedAnimation? _opacity;

  /// iOS: the Back's own fade, pinned in place ([_pinsBack]).
  CurvedAnimation? _backOpacity;

  /// Whether the Back holds its place instead of riding on the photograph:
  /// the iOS push, where the page slides in under the flight.
  bool get _pinsBack => switch (Theme.of(context).platform) {
    TargetPlatform.iOS || TargetPlatform.macOS => true,
    _ => false,
  };

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // On a page the photograph sits in its route; in flight it is drawn in
    // the navigator's overlay, outside every route.
    if (ModalRoute.of(context) == null) _carry();
  }

  void _carry() {
    final route = widget.route;
    final flight = route?.animation;
    // Only the push carries them: a pop flies the result card's own
    // photograph back, and the page's chrome leaves with the page.
    if (_flight != null ||
        route == null ||
        flight == null ||
        flight.status != AnimationStatus.forward) {
      return;
    }
    _flight = flight..addStatusListener(_landed);
    final opacity = _opacity = CurvedAnimation(
      parent: flight,
      curve: const Interval(.4, 1, curve: DjlMotion.ease),
    );
    if (_pinsBack) {
      // One Back, the flight's, in the page's place from the first frame;
      // the page's own, sliding in under the photograph, stays hidden.
      _backOpacity = CurvedAnimation(
        parent: flight,
        curve: const Interval(0, .4, curve: DjlMotion.ease),
      );
      DetailHeroChrome.shownOn(route).parent = kAlwaysDismissedAnimation;
      return;
    }
    DetailHeroChrome.shownOn(route).parent = ReverseAnimation(opacity);
  }

  void _landed(AnimationStatus status) {
    if (!status.isAnimating) _handBack();
  }

  /// The page's own chrome shows again: in the frame the flight ends, or
  /// when the flight is torn down early.
  void _handBack() {
    final flight = _flight;
    if (flight == null) return;
    _flight = null;
    flight.removeStatusListener(_landed);
    final route = widget.route;
    if (route != null) {
      DetailHeroChrome.shownOn(route).parent = kAlwaysCompleteAnimation;
    }
  }

  @override
  void dispose() {
    _handBack();
    _opacity?.dispose();
    _backOpacity?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final opacity = _opacity;
    if (opacity == null) return widget.child;
    Widget carried(Widget child, [Animation<double>? fade]) => FadeTransition(
      opacity: fade ?? opacity,
      child: IgnorePointer(child: ExcludeSemantics(child: child)),
    );
    // The page's own bar over the photograph, drawn the same way, so the
    // carried Back lands on it to the pixel.
    final bar = Material(
      type: MaterialType.transparency,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _overPhotoStatusBar,
        child: DjlNavBar(
          background: DjlColor.paper.withValues(alpha: 0),
          overPhoto: true,
          onBack: () {},
        ),
      ),
    );
    final backOpacity = _backOpacity;
    final flight = _flight;
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        widget.child,
        carried(const _HeroScrim()),
        Positioned(
          left: 0,
          right: 0,
          bottom: -1,
          height: OfferDetails.sheetOverlap + 1,
          child: carried(_SheetEdge.box),
        ),
        if (backOpacity != null && flight != null)
          // iOS: held where the page draws its own at rest, whatever the
          // photograph's place in its flight.
          Positioned(
            top: 0,
            left: 0,
            width: 0,
            height: 0,
            child: _PinnedToOverlay(
              overlay: Overlay.of(context),
              width: MediaQuery.sizeOf(context).width,
              flight: flight,
              child: carried(bar, backOpacity),
            ),
          )
        else
          Positioned(top: 0, left: 0, right: 0, child: carried(bar)),
      ],
    );
  }
}

/// Draws [child] at the top start corner of [overlay] (the navigator's
/// overlay, where a Hero flies), [width] wide, wherever the box holding it
/// has been carried: so a flying photograph can hold its page's Back still
/// (iOS, [DetailHeroChrome]). It takes no room and no touches.
class _PinnedToOverlay extends SingleChildRenderObjectWidget {
  const _PinnedToOverlay({
    required this.overlay,
    required this.width,
    required this.flight,
    required Widget super.child,
  });

  final OverlayState overlay;
  final double width;

  /// The flight's animation: each frame of it repaints the pin.
  final Animation<double> flight;

  @override
  _RenderPinnedToOverlay createRenderObject(BuildContext context) =>
      _RenderPinnedToOverlay(overlay, width, flight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPinnedToOverlay renderObject,
  ) => renderObject
    ..overlay = overlay
    ..width = width
    ..flight = flight;
}

class _RenderPinnedToOverlay extends RenderProxyBox {
  _RenderPinnedToOverlay(this.overlay, this._width, this._flight);

  OverlayState overlay;

  double get width => _width;
  double _width;
  set width(double value) {
    if (value == _width) return;
    _width = value;
    markNeedsLayout();
  }

  Animation<double> get flight => _flight;
  Animation<double> _flight;
  set flight(Animation<double> value) {
    if (identical(value, _flight)) return;
    if (attached) _flight.removeListener(markNeedsPaint);
    _flight = value;
    if (attached) _flight.addListener(markNeedsPaint);
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _flight.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _flight.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  void performLayout() {
    child?.layout(BoxConstraints.tightFor(width: _width));
    size = constraints.smallest;
  }

  /// From this box's origin to the overlay's: where the child is drawn.
  Offset get _shift {
    final theater = overlay.mounted ? overlay.context.findRenderObject() : null;
    if (theater == null || !theater.attached) return Offset.zero;
    final at = MatrixUtils.transformPoint(getTransformTo(theater), Offset.zero);
    return -at;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child != null) context.paintChild(child, offset + _shift);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    final shift = _shift;
    transform.translateByDouble(shift.dx, shift.dy, 0, 1);
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => false;
}

/// The status bar over the hero photograph: light glyphs.
final _overPhotoStatusBar = djlSystemOverlayStyle.copyWith(
  statusBarBrightness: Brightness.dark,
  statusBarIconBrightness: Brightness.light,
);

/// The detail's frame: the [DjlNavBar] over [body]. On a plain page the bar
/// sits above the scroll and draws its hairline once content has scrolled
/// under it. Under a hero ([heroExtent], the photo's height above the
/// sheet) the bar floats over the photograph, transparent with the glass
/// back and light status glyphs, and turns into the Paper bar with its
/// title once the photo has scrolled away. Only the bar rebuilds as the page
/// scrolls.
class _DetailFrame extends StatefulWidget {
  const _DetailFrame({
    required this.title,
    required this.body,
    this.heroExtent,
  });

  final String title;
  final Widget body;
  final double? heroExtent;

  @override
  State<_DetailFrame> createState() => _DetailFrameState();
}

class _DetailFrameState extends State<_DetailFrame> {
  final _offset = ValueNotifier<double>(0);

  /// The distance over which the bar turns from clear to Paper.
  static const _fade = 24.0;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  bool _scrolled(ScrollNotification notification) {
    if (notification.depth == 0 && notification.metrics.axis == Axis.vertical) {
      _offset.value = notification.metrics.pixels;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final body = NotificationListener<ScrollNotification>(
      onNotification: _scrolled,
      child: widget.body,
    );
    final extent = widget.heroExtent;
    if (extent == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ValueListenableBuilder<double>(
            valueListenable: _offset,
            builder: (context, offset, _) => DjlNavBar(
              title: trCopy(context, widget.title),
              background: DjlColor.paper,
              hairline: offset > 0,
            ),
          ),
          Expanded(child: body),
        ],
      );
    }
    final bar = MediaQuery.paddingOf(context).top + DjlNavBar.heightOf(context);
    final start = extent - bar - _fade;
    return Stack(
      children: [
        Positioned.fill(
          child: Semantics(
            container: true,
            sortKey: const OrdinalSortKey(1),
            child: body,
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          // Read first: Back and the landmark, then the page. While the
          // photograph flies in carrying the bar's Back, the page's own
          // hands over to it (still read), so one shows ([DetailHeroChrome]).
          child: Semantics(
            container: true,
            sortKey: const OrdinalSortKey(0),
            child: _carriedBar(
              context,
              ValueListenableBuilder<double>(
                valueListenable: _offset,
                builder: (context, offset, _) {
                  final progress = ((offset - start) / _fade).clamp(0.0, 1.0);
                  final overPhoto = progress < 1;
                  return AnnotatedRegion<SystemUiOverlayStyle>(
                    value: progress < .5
                        ? _overPhotoStatusBar
                        : djlSystemOverlayStyle,
                    child: DjlNavBar(
                      title: trCopy(context, widget.title),
                      background: DjlColor.paper.withValues(alpha: progress),
                      overPhoto: overPhoto,
                      titleOpacity: progress,
                      hairline: !overPhoto,
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// The bar, handing over to the Back a flying photograph carries.
  Widget _carriedBar(BuildContext context, Widget bar) {
    final route = ModalRoute.of(context);
    if (route == null) return bar;
    return FadeTransition(
      opacity: DetailHeroChrome.shownOn(route),
      alwaysIncludeSemantics: true,
      child: bar,
    );
  }
}
