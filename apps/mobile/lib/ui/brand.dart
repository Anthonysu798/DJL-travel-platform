/// DJL's marks on native: the horizon mark and the wordmark.
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import 'tokens.dart';
import 'type.dart';

/// The horizon mark: a Lemon half sun on a white horizon, on an Ink tile
/// (the web's icon and the native splash). Decorative.
class HorizonMark extends StatelessWidget {
  const HorizonMark({this.size = 30, super.key});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: DjlColor.ink,
        borderRadius: BorderRadius.circular(size * .26),
      ),
      child: CustomPaint(painter: HorizonPainter()),
    ),
  );
}

/// Paints the horizon mark inside its tile.
class HorizonPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final horizon = size.height * .6;
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width, horizon));
    canvas.drawCircle(
      Offset(size.width / 2, horizon),
      size.width * .24,
      Paint()..color = DjlColor.lemon,
    );
    canvas.restore();
    canvas.drawLine(
      Offset(size.width * .19, horizon),
      Offset(size.width * .81, horizon),
      Paint()
        ..color = DjlColor.onInk
        ..strokeWidth = size.width * .07
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(HorizonPainter oldDelegate) => false;
}

/// "DJL Travel": 800 on DJL, 450 on Travel, read as one name.
class Wordmark extends StatelessWidget {
  const Wordmark({this.size = 19, this.color = DjlColor.ink, super.key});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Semantics(
      label: trCopy(context, 'DJL Travel'),
      excludeSemantics: true,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: trCopy(context, 'DJL '),
              style: t.geist(size, 800, trackingEm: -.035, color: color),
            ),
            TextSpan(
              text: trCopy(context, 'Travel'),
              style: t.geist(size, 450, trackingEm: -.035, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
