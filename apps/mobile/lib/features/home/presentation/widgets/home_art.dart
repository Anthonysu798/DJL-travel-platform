import 'package:djl_travel/core/travel_palette.g.dart';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The source coordinates below refer to the 1x artwork, independent of DPR.
const homeAtlasImage = ExactAssetImage('assets/images/home/travel-art.png');

/// Regions of the supplied artwork. Text, tabs, buttons and the system
/// chrome are drawn separately by Flutter and the operating system.
enum HomeArt {
  waterfront(0, 240, 852, 172),
  water(0, 390, 852, 21),
  aircraft(555, 195, 112, 44),
  logo(39, 99, 69, 62),
  portrait(715, 93, 98, 98),
  hotel(79, 436, 94, 72),
  flight(338, 440, 105, 66),
  car(608, 439, 105, 65),
  vancouver(37, 1046, 178, 82),
  quebec(37, 1167, 178, 81),
  banffPhoto(35, 1425, 253, 119),
  torontoPhoto(308, 1425, 237, 119),
  montrealPhoto(565, 1425, 253, 119),
  banff(35, 1379, 253, 165),
  toronto(308, 1379, 237, 165),
  montreal(565, 1379, 253, 165);

  const HomeArt(this.x, this.y, this.width, this.height);
  final double x, y, width, height;
  Rect get source => Rect.fromLTWH(x, y, width, height);

  Widget draw(ui.Image? atlas, {double? w, double? h}) => CustomPaint(
    size: Size(w ?? double.infinity, h ?? double.infinity),
    painter: _Artwork(atlas, this),
  );
}

class _Artwork extends CustomPainter {
  const _Artwork(this.image, this.region);
  final ui.Image? image;
  final HomeArt region;
  @override
  void paint(Canvas canvas, Size size) {
    final atlas = image;
    if (atlas == null) return;
    final rect = Offset.zero & size;
    if ([HomeArt.banff, HomeArt.toronto, HomeArt.montreal].contains(region)) {
      // The artwork includes the empty heart. The interactive overlay
      // adds the saved state and the caption is always native text.
      final paint = Paint()..filterQuality = FilterQuality.medium;
      final source = size.width <= 60
          ? Rect.fromLTWH(
              region.x,
              region.y + 46,
              region.width,
              region.height - 46,
            )
          : region.source;
      canvas.drawImageRect(atlas, source, rect, paint);
      return;
    }
    final feather = region == HomeArt.aircraft || region == HomeArt.waterfront;
    if (region == HomeArt.logo) {
      canvas.save();
      canvas.scale(size.width / 69, size.height / 62);
      canvas.clipPath(
        Path()
          ..moveTo(14, 2)
          ..lineTo(38, 2)
          ..quadraticBezierTo(50, 2, 57, 12)
          ..lineTo(65, 9)
          ..lineTo(61, 17)
          ..cubicTo(78, 48, 53, 61, 40, 60)
          ..lineTo(8, 60)
          ..lineTo(17, 40)
          ..lineTo(12, 43)
          ..lineTo(14, 32)
          ..lineTo(0, 25)
          ..lineTo(19, 21)
          ..close(),
      );
      canvas.scale(69 / size.width, 62 / size.height);
    }
    if (feather) canvas.saveLayer(rect, Paint());
    canvas.drawImageRect(
      atlas,
      region.source,
      rect,
      Paint()..filterQuality = FilterQuality.medium,
    );
    if (region == HomeArt.logo) canvas.restore();
    if (feather) {
      final sky = region == HomeArt.waterfront;
      final mask = Paint()..blendMode = BlendMode.dstIn;
      mask.shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: sky
            ? const [Colors.transparent, TravelPalette.surface]
            : const [
                Colors.transparent,
                TravelPalette.surface,
                TravelPalette.surface,
                Colors.transparent,
              ],
        stops: sky ? const [0, .26] : const [0, .23, .78, 1],
      ).createShader(rect);
      canvas.drawRect(rect, mask);
      if (!sky) {
        mask.shader = const LinearGradient(
          colors: [
            Colors.transparent,
            TravelPalette.surface,
            TravelPalette.surface,
            Colors.transparent,
          ],
          stops: [0, .14, .88, 1],
        ).createShader(rect);
        canvas.drawRect(rect, mask);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Artwork old) =>
      old.image != image || old.region != region;
}

class HomeContours extends CustomPainter {
  const HomeContours();
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = TravelPalette.contourLine
      ..style = PaintingStyle.stroke
      ..strokeWidth = .55;
    canvas.clipRect(Offset.zero & size);
    canvas.translate(size.width, 0);
    for (int i = 0; i < 14; i++) {
      canvas.drawPath(
        Path()
          ..moveTo(-210, 90)
          ..cubicTo(-174, 35, -140, 87, -115, 50)
          ..cubicTo(-98, 23, -78, 54, -68, 22)
          ..cubicTo(-60, 3, -25, 25, -19, -21)
          ..quadraticBezierTo(-17, -31, 8, -27),
        paint,
      );
      canvas.translate(7, 4);
    }
  }

  @override
  bool shouldRepaint(HomeContours old) => false;
}
