import 'dart:math' as math;
import '../core/travel_palette.g.dart';
import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../core/travel_icons.dart';
import 'actions.dart';
import 'tokens.dart';
import 'type.dart';

enum WelcomeSurface { trips, account }

/// Distinct signed-out destinations, with one consistent pair of account actions.
class TravelWelcome extends StatelessWidget {
  const TravelWelcome({
    required this.surface,
    required this.displayed,
    required this.lead,
    required this.actions,
    super.key,
  });
  final WelcomeSurface surface;
  final bool displayed;

  Widget _art(BuildContext context, Widget child) {
    final duration = DjlMotion.of(
      context,
      displayed ? DjlMotion.enter : DjlMotion.exit,
    );
    return AnimatedSlide(
      offset: displayed ? Offset.zero : const Offset(0, .06),
      curve: DjlMotion.ease,
      duration: duration,
      child: AnimatedScale(
        scale: displayed ? 1 : .96,
        curve: DjlMotion.ease,
        duration: duration,
        child: child,
      ),
    );
  }

  final String lead;
  final Widget actions;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final big = MediaQuery.textScalerOf(context).scale(16) > 20;
    final heading = t.geist(25, 740, height: 1.12, trackingEm: -.033);
    if (surface == WelcomeSurface.trips) {
      return TravelPass(
        heading: 'All your plans in one place',
        lead: lead,
        actions: actions,
        asset: 'journey-case',
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final stack = big || c.maxWidth < 325;
        final photo = _art(
          context,
          Image.asset(
            'assets/images/home/passport.webp',
            excludeFromSemantics: true,
            fit: BoxFit.contain,
            height: stack ? 86 : 136,
            width: stack ? 102 : c.maxWidth * .33,
          ),
        );
        final copy = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(trCopy(context, 'Travel profile'), style: heading),
            const SizedBox(height: 10),
            Text(trCopy(context, lead), style: t.geist(15, 480, height: 1.38)),
          ],
        );
        return DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(DjlColor.paper, DjlColor.lemon, .48)!,
                DjlColor.lemon,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (stack) ...[
                  photo,
                  const SizedBox(height: 14),
                  copy,
                ] else
                  Row(
                    children: [
                      Expanded(child: copy),
                      const SizedBox(width: 5),
                      photo,
                    ],
                  ),
                const SizedBox(height: 18),
                actions,
              ],
            ),
          ),
        );
      },
    );
  }
}

class WelcomeActions extends StatelessWidget {
  const WelcomeActions({
    required this.signInKey,
    required this.signInLabel,
    required this.createLabel,
    required this.onSignIn,
    required this.onCreate,
    this.ticket = false,
    super.key,
  });
  final bool ticket;
  final Key signInKey;
  final String signInLabel, createLabel;
  final VoidCallback? onSignIn, onCreate;
  @override
  Widget build(BuildContext context) {
    final signIn = DjlPill(
      signInLabel,
      large: !ticket,
      expand: true,
      buttonKey: signInKey,
      onPressed: onSignIn,
    );
    final create = DjlPill(
      createLabel,
      large: !ticket,
      expand: true,
      tone: PillTone.outline,
      onPressed: onCreate,
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth <
            (ticket ? 255 : 295) *
                MediaQuery.textScalerOf(context).scale(16) /
                16) {
          return Column(children: [signIn, const SizedBox(height: 10), create]);
        }
        return Row(
          children: [
            Expanded(flex: 46, child: signIn),
            const SizedBox(width: 10),
            Expanded(flex: 54, child: create),
          ],
        );
      },
    );
  }
}

/// A section row uses a single full-width target, including the icon and trailing arrow.
class TravelActionRow extends StatelessWidget {
  const TravelActionRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
    super.key,
  });
  final TravelIconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
      title: Text(
        trCopy(context, label),
        style: t.geist(16, 620, trackingEm: -.012),
      ),
      subtitle: subtitle == null
          ? null
          : Text(
              trCopy(context, subtitle!),
              style: t.geist(14, 440, color: t.secondary),
            ),
      leading: CircleAvatar(
        backgroundColor: DjlColor.desk,
        child: TravelIcon(icon, size: 21, color: DjlColor.ink),
      ),
      trailing: const TravelIcon(
        TravelIcons.next,
        size: 18,
        color: DjlColor.secondary,
      ),
      onTap: onTap,
    );
  }
}

/// Booking invitation and empty itinerary use the same paper ticket.
class TravelPass extends StatelessWidget {
  const TravelPass({
    required this.lead,
    required this.asset,
    this.heading,
    this.actions,
    super.key,
  });
  final String lead, asset;
  final String? heading;
  final Widget? actions;
  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final compact = MediaQuery.sizeOf(c).height <= 700;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: TravelPalette.planningShadow,
            blurRadius: 19,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (c, box) {
                final stacked =
                    box.maxWidth < 250 ||
                    MediaQuery.textScalerOf(c).scale(16) > 20;
                final image = Image.asset(
                  'assets/images/home/$asset.webp',
                  width: stacked ? 90 : box.maxWidth * (compact ? .30 : .34),
                  height: stacked
                      ? 80
                      : compact
                      ? 96
                      : 126,
                  excludeFromSemantics: true,
                  fit: BoxFit.contain,
                );
                final copy = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (heading != null) ...[
                      Text(
                        trCopy(c, heading!),
                        style: t.geist(
                          compact ? 25 : 27,
                          780,
                          trackingEm: -.024,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 7),
                    ],
                    Text(
                      trCopy(c, lead),
                      style: t.geist(16, 480, color: t.secondary, height: 1.32),
                    ),
                  ],
                );
                return stacked
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [image, const SizedBox(height: 10), copy],
                      )
                    : Row(
                        children: [
                          Expanded(child: copy),
                          const SizedBox(width: 6),
                          image,
                        ],
                      );
              },
            ),
            if (actions != null) ...[
              SizedBox(height: compact ? 9 : 14),
              const TripSeam(),
              SizedBox(height: compact ? 10 : 14),
              actions!,
            ],
          ],
        ),
      ),
    );
  }
}

class TripSeam extends StatelessWidget {
  const TripSeam({super.key});
  @override
  Widget build(BuildContext context) => const SizedBox(
    width: double.infinity,
    height: 9,
    child: CustomPaint(painter: _SeamPainter()),
  );
}

class _SeamPainter extends CustomPainter {
  const _SeamPainter();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = DjlColor.control.withValues(alpha: .52)
      ..strokeWidth = 1;
    for (double x = 0; x < size.width; x += 7) {
      canvas.drawLine(
        Offset(x, 4.5),
        Offset(math.min(size.width, x + 3.5), 4.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SeamPainter old) => false;
}
