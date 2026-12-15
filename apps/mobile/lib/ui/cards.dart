/// Result cards: a fare stub per offer, whose money sits in the same place
/// on every card. Each card is one button with one full sentence label.
library;

import 'package:djl_travel/core/i18n.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/travel_icons.dart';
import 'documents.dart';
import 'money.dart';
import 'pressable.dart';
import 'route.dart';
import 'tokens.dart';
import 'type.dart';

/// The card's money stub: labels on the left, the total on the right; from
/// 130% text the total drops under its labels, left-aligned. Its lines keep
/// their units together ("Stay total · 2 nights", "USD 243.00 a night"),
/// breaking only at their " · " separators (PM decision 93); the card reads
/// its own sentence, so screen readers never hear the drawn spacing.
class _MoneyStub extends StatelessWidget {
  const _MoneyStub({
    required this.label,
    required this.total,
    this.lines = const [],
    this.totalCaption,
    this.figure,
  });

  final String label;
  final String total;
  final List<Widget> lines;
  final String? totalCaption;
  final TextStyle? figure;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final labels = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        KeptText(trCopy(context, label), style: t.geist(15, 650, height: 1.3)),
        ...lines,
      ],
    );
    final amount = Column(
      crossAxisAlignment: djlStacks(context)
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Amount(total, figure: figure ?? t.figM),
        if (totalCaption case final caption?)
          KeptText(trCopy(context, caption), style: t.caption),
      ],
    );
    return DjlStub(
      child: djlStacks(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [labels, const SizedBox(height: 8), amount],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: labels),
                const SizedBox(width: 12),
                amount,
              ],
            ),
    );
  }
}

/// A hotel result: the photo (1.7:1, 20 radius at an 8 inset of the 28
/// document), the face (name, place, room and dates, the exact tier line)
/// and the money stub ("Stay total · 2 nights", the nightly price, an amber
/// due-at-property line, the total). States: rest, pressed (0.98), ended
/// tier (its sentence in amber), missing photo (the labelled placeholder).
/// The name wraps between words only ([DocumentTitle]).
///
/// With a [heroTag] ([stayPhotoHeroTag]) the photograph flies to the stay's
/// detail, which shows it under the same tag ([PhotoHero]).
class StayStubCard extends StatelessWidget {
  static const photoAspectRatio = 1.7;
  const StayStubCard({
    required this.name,
    required this.place,
    required this.roomLine,
    required this.stubLabel,
    required this.total,
    required this.semanticLabel,
    this.photo,
    this.tierLine,
    this.tier,
    this.unitLine,
    this.dueAtProperty,
    this.onTap,
    this.heroTag,
    super.key,
  });

  final ImageProvider? photo;

  /// The tag the photograph shares with the stay's detail page.
  final Object? heroTag;
  final String name;
  final String place;

  /// "Lake View King · Fri, Jan 8 – Sun, Jan 10".
  final String roomLine;

  /// The exact server tier sentence, when the card shows one.
  final String? tierLine;
  final TierTone? tier;

  /// "Stay total · 2 nights".
  final String stubLabel;

  /// "USD 243.00 a night".
  final String? unitLine;

  /// "USD 15.00 due at property".
  final String? dueAtProperty;
  final String total;

  /// The card's one accessible name ("View room: …, stay total USD 486.00").
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable.card(
      onTap: onTap,
      semanticLabel: trCopy(context, semanticLabel),
      child: DjlDocument(
        padding: const EdgeInsets.all(DjlSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (heroTag case final tag?)
              PhotoHero(
                tag: tag,
                child: PhotoFrame(image: photo, aspectRatio: photoAspectRatio),
              )
            else
              PhotoFrame(image: photo, aspectRatio: photoAspectRatio),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The web's .stay-title (18 / 680) and its secondary
                  // place and room lines.
                  DocumentTitle(
                    name,
                    style: t.geist(18, 680, height: 1.25, trackingEm: -.02),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    trCopy(context, place),
                    style: t.geist(14, 450, height: 1.35, color: t.secondary),
                  ),
                  const SizedBox(height: 2),
                  // "Lake View King · Fri, Jan 8 – Sun, Jan 10": a date never
                  // splits (PM decision 93); the card reads its own sentence.
                  KeptText(
                    trCopy(context, roomLine),
                    style: t.geist(14, 450, height: 1.35, color: t.secondary),
                  ),
                  if (tierLine != null && tier != null) ...[
                    const SizedBox(height: 8),
                    TierLine(tierLine!, tier: tier!),
                  ],
                  const SizedBox(height: 12),
                  const Hairline(),
                  const SizedBox(height: 12),
                  _StayFoot(
                    label: stubLabel,
                    total: total,
                    lines: [
                      if (unitLine case final unit?)
                        KeptText(trCopy(context, unit), style: t.caption),
                      if (dueAtProperty case final due?)
                        KeptText(
                          trCopy(context, due),
                          style: t.geist(13, 560, color: DjlColor.warning),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The stay card's price row (the web's .stay-foot): the total with its
/// small currency code, the basis and the nightly lines under it, and the
/// go button on the right.
class _StayFoot extends StatelessWidget {
  const _StayFoot({
    required this.label,
    required this.total,
    required this.lines,
  });

  final String label;
  final String total;
  final List<Widget> lines;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final go = Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        color: DjlColor.desk,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: const ExcludeSemantics(
        child: TravelIcon(
          TravelIcons.next,
          size: 18,
          color: DjlColor.ink,
          strokeWidth: TravelIcons.restStroke,
        ),
      ),
    );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Amount(total, figure: t.geist(20, 720, height: 1.15)),
              KeptText(
                trCopy(context, label),
                style: t.geist(13, 560, height: 1.3, color: t.secondary),
              ),
              ...lines,
            ],
          ),
        ),
        const SizedBox(width: 12),
        go,
      ],
    );
  }
}

/// One leg of a fare: times large and tabular with codes and dates under
/// them, the route line with the duration above and the stops below, and
/// one dot on the line per stop airport ([stopCodes]).
@immutable
class FareLeg {
  const FareLeg({
    required this.departTime,
    required this.departCode,
    required this.arriveTime,
    required this.arriveCode,
    required this.duration,
    required this.stops,
    this.departDate,
    this.arriveDate,
    this.nextDay = false,
    this.nextDayLabel = 'Next day',
    this.stopCodes = const [],
  });

  final String departTime;
  final String departCode;
  final String? departDate;
  final String arriveTime;
  final String arriveCode;
  final String? arriveDate;

  /// "4 h 55 min".
  final String duration;

  /// "Nonstop" or "1 stop · MIA": the sentence screen readers hear for the
  /// stop dots, which are decorative.
  final String stops;
  final bool nextDay;
  final String nextDayLabel;

  /// The stop airports in flight order ("MIA"), one dot each on the route
  /// line; empty for a nonstop leg.
  final List<String> stopCodes;
}

class _Leg extends StatelessWidget {
  const _Leg(this.leg, {this.drawKey});

  final FareLeg leg;

  /// The route line's [RouteLine.drawKey]: when given, it draws in the
  /// first time it paints after a search.
  final Object? drawKey;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final time = t.geist(24, 700, height: 1.1, trackingEm: -.02);
    Widget end(String time_, String code, String? date, bool trailing) =>
        Column(
          crossAxisAlignment: trailing
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(trCopy(context, time_), style: time),
            Text(code, style: t.geist(14, 650, height: 1.3)),
            // "Sat, Feb 6" never splits (PM decision 132 (7)).
            if (date != null)
              KeptText(
                trCopy(context, date),
                style: t.caption,
                plainWhenSafe: true,
              ),
          ],
        );
    final middle = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // "8 h 45 min" keeps its units together (PM decision 132 (7)).
        KeptText(
          trCopy(context, leg.duration),
          style: t.geist(12.5, 560, color: t.secondary),
          plainWhenSafe: true,
        ),
        RouteLine(
          height: 14,
          endRings: false,
          stops: leg.stopCodes.length,
          drawIn: drawKey != null,
          drawKey: drawKey,
        ),
        KeptText(
          trCopy(context, leg.stops),
          style: t.geist(12.5, 560, color: t.secondary),
          plainWhenSafe: true,
        ),
      ],
    );
    final nextDay = leg.nextDay
        ? Padding(
            padding: const EdgeInsets.only(top: 6),
            child: StatusPill(leg.nextDayLabel, tone: DjlTone.warning),
          )
        : null;
    if (djlStacks(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          end(leg.departTime, leg.departCode, leg.departDate, false),
          // The route line turns into a short vertical rule between the
          // two times, one dot per stop, beside the duration and the stops
          // (mobile.md 7.2, as the ticket's stacked route head does).
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FareLegRule(stops: leg.stopCodes.length),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: KeptText(
                        trCopy(context, '${leg.duration} · ${leg.stops}'),
                        style: t.geist(13, 560, color: t.secondary),
                        plainWhenSafe: true,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          end(leg.arriveTime, leg.arriveCode, leg.arriveDate, false),
          ?nextDay,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            end(leg.departTime, leg.departCode, leg.departDate, false),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: middle,
              ),
            ),
            end(leg.arriveTime, leg.arriveCode, leg.arriveDate, true),
          ],
        ),
        if (nextDay != null)
          Align(alignment: Alignment.centerRight, child: nextDay),
      ],
    );
  }
}

/// A stacked fare leg's route (mobile.md 7.2): a short vertical rule
/// between the departure and the arrival, with one amber stop dot per stop
/// spaced evenly along it, each on a halo of the [ground] it sits on, as on
/// the horizontal [RouteLine]. It is at least [minHeight] tall and grows
/// with the line beside it and with its dots, which scale with the reader's
/// text up to 1.5x (PM decision 97). Decorative: the leg's stops sentence
/// says the same.
class FareLegRule extends StatelessWidget {
  const FareLegRule({this.stops = 0, this.ground = DjlColor.paper, super.key});

  /// How many stop dots the rule carries.
  final int stops;

  /// The surface under the rule, drawn as a halo around each stop dot.
  final Color ground;

  /// The shortest the rule is drawn.
  static const minHeight = 24.0;

  @override
  Widget build(BuildContext context) {
    final scale = TravelIcons.glyphSize(context, 1);
    final dot = (RouteDashPainter.stopRadius + RouteDashPainter.stopHalo) * 2;
    final width = dot * scale;
    // Room for every dot with a dash of rule between each and at the ends.
    final height = math.max(minHeight, stops * width + (stops + 1) * 6);
    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: SizedBox(
          width: width,
          child: CustomPaint(
            painter: FareLegRulePainter(
              DjlColor.control,
              stops: stops,
              ground: ground,
              scale: scale,
            ),
          ),
        ),
      ),
    );
  }
}

/// Paints [FareLegRule]: the vertical rule down the middle of its box and
/// the stop dots evenly spaced on it.
class FareLegRulePainter extends CustomPainter {
  FareLegRulePainter(
    this.color, {
    this.stops = 0,
    this.ground = DjlColor.paper,
    this.scale = 1,
  });

  final Color color;
  final int stops;
  final Color ground;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final x = size.width / 2;
    canvas.drawLine(
      Offset(x, 1),
      Offset(x, size.height - 1),
      Paint()
        ..color = color
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round,
    );
    final halo = Paint()..color = ground;
    final dot = Paint()..color = DjlColor.warning;
    for (var i = 1; i <= stops; i++) {
      final y = size.height * i / (stops + 1);
      canvas
        ..drawCircle(
          Offset(x, y),
          (RouteDashPainter.stopRadius + RouteDashPainter.stopHalo) * scale,
          halo,
        )
        ..drawCircle(Offset(x, y), RouteDashPainter.stopRadius * scale, dot);
    }
  }

  @override
  bool shouldRepaint(FareLegRulePainter old) =>
      old.color != color ||
      old.stops != stops ||
      old.ground != ground ||
      old.scale != scale;
}

/// A flight result: one or two legs (a return stacks under a hairline) and
/// the stub with the carrier and fare, the baggage and the trip total. No
/// tier line on flight cards (decision 26).
class FareStubCard extends StatelessWidget {
  const FareStubCard({
    required this.legs,
    required this.fareLine,
    required this.total,
    required this.semanticLabel,
    this.baggage,
    this.totalCaption = 'trip total',
    this.onTap,
    this.routeDrawKey,
    super.key,
  });

  final List<FareLeg> legs;

  /// When given (the fare's id on a results page), each leg's route line
  /// draws in from the left the first time it paints after a search, once
  /// per [RouteDrawScope] (mobile.md 4.6, PM decision 132 (14)).
  final Object? routeDrawKey;

  /// "Maple Air · Economy".
  final String fareLine;
  final String? baggage;
  final String total;
  final String totalCaption;
  final String semanticLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable.card(
      onTap: onTap,
      semanticLabel: trCopy(context, semanticLabel),
      child: DjlDocument(
        padding: const EdgeInsets.all(DjlSpace.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < legs.length; i++) ...[
              if (i > 0) const Hairline(indent: 12, endIndent: 12),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                child: _Leg(
                  legs[i],
                  drawKey: routeDrawKey == null ? null : (routeDrawKey, i),
                ),
              ),
            ],
            _MoneyStub(
              label: fareLine,
              total: total,
              totalCaption: totalCaption,
              figure: t.geist(20, 720, height: 1.15, trackingEm: -.02),
              lines: [
                if (baggage case final baggage?)
                  KeptText(trCopy(context, baggage), style: t.caption),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The tag a stay's photograph shares between its result card and its
/// detail page.
Object stayPhotoHeroTag(String offerId) => 'stay-photo:$offerId';

/// A photograph shared by two screens (a stay's card and its detail,
/// mobile.md 4.6): it flies between them with the push (iOS Hero, the
/// Android transform), carrying what lands with it on the detail
/// ([PhotoHeroLanding]); under reduced motion ([DjlMotion.reduced], iOS
/// Reduce Motion included, PM decision 104) it never flies: it stays at its
/// destination and crossfades in 150 ms instead of moving.
class PhotoHero extends StatelessWidget {
  const PhotoHero({required this.tag, required this.child, super.key});

  final Object tag;
  final Widget child;

  /// The crossfade under reduced motion.
  static const reducedFade = Duration(milliseconds: 150);

  @override
  Widget build(BuildContext context) {
    if (!DjlMotion.reduced(context)) {
      return Hero(tag: tag, flightShuttleBuilder: _flying, child: child);
    }
    return Hero(
      tag: tag,
      // No movement: the shuttle holds the destination's rect.
      createRectTween: (begin, end) => _HeldRect(end ?? begin),
      flightShuttleBuilder: (flight, animation, direction, from, to) {
        final push = direction == HeroFlightDirection.push;
        // The route that moves: the detail, pushed or popped.
        final route = ModalRoute.of(push ? to : from);
        final total =
            (push
                ? route?.transitionDuration
                : route?.reverseTransitionDuration) ??
            reducedFade;
        final share = total.inMicroseconds == 0
            ? 1.0
            : (reducedFade.inMicroseconds / total.inMicroseconds).clamp(
                0.0,
                1.0,
              );
        // The flight's animation runs from 0 to 1 on a push and from 1 to 0
        // on a pop: either way the crossfade takes the first 150 ms of the
        // transition, with the same easing.
        final fade = CurvedAnimation(
          parent: animation,
          curve: push
              ? Interval(0, share, curve: DjlMotion.ease)
              : Interval(1 - share, 1, curve: DjlMotion.ease.flipped),
        );
        final incoming = push ? to : from;
        final outgoing = push ? from : to;
        return Stack(
          fit: StackFit.expand,
          children: [
            FadeTransition(
              opacity: ReverseAnimation(fade),
              child: (outgoing.widget as Hero).child,
            ),
            FadeTransition(
              opacity: fade,
              child: (incoming.widget as Hero).child,
            ),
          ],
        );
      },
      child: child,
    );
  }

  /// The photograph in flight (the destination's, as Flutter flies it),
  /// with the detail's [PhotoHeroLanding] riding under its foot in place of
  /// the page's own: it fades in late in the push (out early in the pop)
  /// and lands exactly where the page draws it, which takes over in the
  /// frame the flight ends, so nothing pops in (motion review MF7).
  Widget _flying(
    BuildContext flight,
    Animation<double> animation,
    HeroFlightDirection direction,
    BuildContext from,
    BuildContext to,
  ) {
    final photo = (to.widget as Hero).child;
    // The detail is the route that moves: pushed, or popped.
    final detail = direction == HeroFlightDirection.push ? to : from;
    final landing = _PhotoHeroLandingState._on(tag, ModalRoute.of(detail));
    final heroBox = detail.findRenderObject();
    final landingBox = landing?.context.findRenderObject();
    if (landing == null ||
        heroBox is! RenderBox ||
        landingBox is! RenderBox ||
        !heroBox.hasSize ||
        !landingBox.hasSize) {
      return photo;
    }
    // Where the landing sits from the photograph's bottom start corner.
    final below =
        landingBox.localToGlobal(Offset.zero) -
        heroBox.localToGlobal(heroBox.size.bottomLeft(Offset.zero));
    return Stack(
      fit: StackFit.expand,
      clipBehavior: Clip.none,
      children: [
        photo,
        Positioned(
          left: below.dx,
          bottom: -(below.dy + landingBox.size.height),
          width: landingBox.size.width,
          height: landingBox.size.height,
          child: ExcludeSemantics(
            child: _LandingCopy(
              landing: landing,
              flight: animation,
              // Never drawn below the foot of the page's own slot: while
              // the photograph is still lower than where it lands, the pill
              // under it would pass over the incoming title; it shows from
              // its top down as it rises into its slot instead (PM decision
              // 132 (20), IM4).
              child: LandingCopyClip(
                slot: landingBox,
                flight: animation,
                // Text in the flight overlay keeps the theme's type.
                child: Material(
                  type: MaterialType.transparency,
                  child: landing.widget.child,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// What lands with a [PhotoHero]'s photograph on the stay's detail: the
/// category pill on the sheet just under the photo's foot (mobile.md 6.7).
/// The flying photograph sweeps over that place, so while it flies the
/// flight carries [child] under its foot and the page's own stays hidden;
/// the page's own shows again in the frame the flight ends, where the
/// carried one has landed.
class PhotoHeroLanding extends StatefulWidget {
  const PhotoHeroLanding({required this.tag, required this.child, super.key});

  /// The photograph's tag ([stayPhotoHeroTag]).
  final Object tag;
  final Widget child;

  @override
  State<PhotoHeroLanding> createState() => _PhotoHeroLandingState();
}

class _PhotoHeroLandingState extends State<PhotoHeroLanding> {
  static final _landings = <_PhotoHeroLandingState>{};

  /// The landing for [tag] on [route], if that page shows one.
  static _PhotoHeroLandingState? _on(Object tag, ModalRoute<dynamic>? route) {
    for (final landing in _landings) {
      if (landing.widget.tag == tag &&
          landing.mounted &&
          ModalRoute.of(landing.context) == route) {
        return landing;
      }
    }
    return null;
  }

  /// Whether the page's own [PhotoHeroLanding.child] shows: hidden while
  /// a flight carries it. An animation, so the flight can switch it while
  /// the overlay builds, repainting only.
  final _shown = ProxyAnimation(kAlwaysCompleteAnimation);

  @override
  void initState() {
    super.initState();
    _landings.add(this);
  }

  @override
  void dispose() {
    _landings.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _shown, child: widget.child);
}

/// The landing carried by a photograph in flight: it hides the page's own
/// while the flight runs, fades in over the later part of a push (out over
/// the early part of a pop) on the state curve, and hands back to the page
/// when the flight ends.
class _LandingCopy extends StatefulWidget {
  const _LandingCopy({
    required this.landing,
    required this.flight,
    required this.child,
  });

  final _PhotoHeroLandingState landing;

  /// The flight's animation: 0 to 1 on a push, 1 to 0 on a pop.
  final Animation<double> flight;
  final Widget child;

  @override
  State<_LandingCopy> createState() => _LandingCopyState();
}

class _LandingCopyState extends State<_LandingCopy> {
  late final _opacity = CurvedAnimation(
    parent: widget.flight,
    curve: const Interval(.4, 1, curve: DjlMotion.ease),
  );
  bool _carrying = false;

  @override
  void initState() {
    super.initState();
    if (!widget.flight.status.isAnimating) return;
    _carrying = true;
    widget.landing._shown.parent = kAlwaysDismissedAnimation;
    widget.flight.addStatusListener(_landed);
  }

  void _landed(AnimationStatus status) {
    if (!status.isAnimating) _handBack();
  }

  /// The page's own shows again: in the frame the flight ends, or when the
  /// flight is torn down early.
  void _handBack() {
    if (!_carrying) return;
    _carrying = false;
    widget.flight.removeStatusListener(_landed);
    widget.landing._shown.parent = kAlwaysCompleteAnimation;
  }

  @override
  void dispose() {
    _handBack();
    _opacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      FadeTransition(opacity: _opacity, child: widget.child);
}

/// Draws the [PhotoHeroLanding] a flight carries only above the foot of
/// the page's own landing [slot], wherever the page is in its transition:
/// the carried copy never passes over what the page lays out below its
/// landing (the stay's name), and is revealed from its top as the
/// photograph brings it up into its slot. Repainted with [flight].
class LandingCopyClip extends SingleChildRenderObjectWidget {
  const LandingCopyClip({
    required this.slot,
    required this.flight,
    required super.child,
    super.key,
  });

  /// The page's own landing, hidden while the flight carries its copy.
  final RenderBox slot;
  final Animation<double> flight;

  @override
  RenderLandingCopyClip createRenderObject(BuildContext context) =>
      RenderLandingCopyClip(slot: slot, flight: flight);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLandingCopyClip renderObject,
  ) => renderObject
    ..slot = slot
    ..flight = flight;
}

/// The render object of [LandingCopyClip].
class RenderLandingCopyClip extends RenderProxyBox {
  RenderLandingCopyClip({
    required RenderBox slot,
    required Animation<double> flight,
  }) : _slot = slot,
       _flight = flight;

  RenderBox _slot;
  set slot(RenderBox value) {
    if (identical(value, _slot)) return;
    _slot = value;
    markNeedsPaint();
  }

  Animation<double> _flight;
  set flight(Animation<double> value) {
    if (identical(value, _flight)) return;
    if (attached) _flight.removeListener(markNeedsPaint);
    _flight = value;
    if (attached) _flight.addListener(markNeedsPaint);
    markNeedsPaint();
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

  /// The global y below which the copy is not drawn: the foot of the
  /// page's own slot, where it is now. Null while the slot is gone.
  double? get visibleBottom {
    final slot = _slot;
    if (!slot.attached || !slot.hasSize) return null;
    return slot.localToGlobal(Offset(0, slot.size.height)).dy;
  }

  final _clip = LayerHandle<ClipRectLayer>();

  @override
  void dispose() {
    _clip.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    final bottom = visibleBottom;
    // The slot's foot in this box's own coordinates.
    final foot = bottom == null ? null : globalToLocal(Offset(0, bottom)).dy;
    if (child == null || foot == null || foot >= size.height) {
      _clip.layer = null;
      super.paint(context, offset);
      return;
    }
    if (foot <= 0) {
      _clip.layer = null;
      return;
    }
    final reach = size.width + size.height;
    _clip.layer = context.pushClipRect(
      needsCompositing,
      offset,
      Rect.fromLTRB(-reach, -reach, size.width + reach, foot),
      super.paint,
      oldLayer: _clip.layer,
    );
  }
}

/// A rect tween that stays put.
class _HeldRect extends RectTween {
  _HeldRect(Rect? rect) : super(begin: rect, end: rect);

  @override
  Rect? lerp(double t) => end;
}
