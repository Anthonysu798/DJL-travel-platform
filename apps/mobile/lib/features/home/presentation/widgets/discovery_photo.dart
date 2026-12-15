import '../../../../ui/loading.dart';
import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_contracts/djl_contracts.dart';
import 'package:flutter/material.dart';

import '../../../../core/app_services.dart';
import '../../../../core/travel_icons.dart';

/// Public media from the discovery response, with a neutral fallback. No
/// credentials or guest identifiers are attached to image requests.
class DiscoveryPhoto extends StatelessWidget {
  const DiscoveryPhoto({this.name, this.image, this.small = false, super.key});
  final String? name;
  final DiscoveryImage? image;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.maybeOf(context)?.discovery;
    const unavailable = ColoredBox(
      color: TravelPalette.mediaPlaceholder,
      child: Center(
        child: TravelIcon(
          TravelIcons.photoMissing,
          color: TravelPalette.surface,
          size: 22,
        ),
      ),
    );
    if (controller == null) return unavailable;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final media =
            image ?? (name == null ? null : controller.imageFor(name!));
        if (media == null) return unavailable;
        final uri = controller.mediaUri(media, small: small);
        if (uri == null) return unavailable;
        return Image.network(
          uri.toString(),
          fit: BoxFit.cover,
          excludeFromSemantics: true,
          cacheWidth: small ? 320 : 960,
          errorBuilder: (_, _, _) => unavailable,
          frameBuilder:photoFrame,
        );
      },
    );
  }
}
