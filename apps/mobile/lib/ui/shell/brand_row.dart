/// The brand row at the top of Explore (docs/design/mobile.md 6.4).
library;

import 'package:djl_travel/core/i18n.dart';
import 'package:djl_travel/core/app_config.dart';
import 'package:flutter/material.dart';

import '../brand.dart';
import '../tokens.dart';
import '../type.dart';

/// The horizon mark and "DJL Travel", and nothing else, except the quiet
/// "Local demo" capsule at its end in development builds
/// ([showLocalDemo], `AppServices.showEnvironmentBadge`). Release builds never
/// show it.
///
/// The wordmark is chrome: it follows the reader's text size up to 1.5x
/// ([wordmarkScaleCap]) and never wraps. When the capsule no longer fits
/// beside it, the capsule drops onto its own line under the wordmark; the
/// row never collapses into a column of letters (PM decision 109).
class BrandRow extends StatelessWidget {
  const BrandRow({this.showLocalDemo = false, super.key});

  final bool showLocalDemo;

  /// The most the wordmark grows with the reader's text size.
  static const wordmarkScaleCap = 1.5;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final brand = MediaQuery.withClampedTextScaling(
      maxScaleFactor: wordmarkScaleCap,
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HorizonMark(size: 30),
          SizedBox(width: 10),
          Wordmark(size: 19),
        ],
      ),
    );
    // Each part keeps the row's 44 pt height, centred in it.
    Widget line(Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 44),
      child: Align(widthFactor: 1, child: child),
    );
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: DjlSpace.sm,
      children: [
        line(brand),
        if (showLocalDemo)
          line(
            DecoratedBox(
              decoration: const BoxDecoration(
                color: DjlColor.desk,
                borderRadius: BorderRadius.all(Radius.circular(DjlRadius.pill)),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: DjlSpace.xxs,
                ),
                child: Text(
                  trCopy(context, providerSandbox ? 'Test mode' : 'Local demo'),
                  style: t.caption,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
