import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';
import '../../../../core/travel_icons.dart';
import '../../../../core/app_services.dart';
import '../../../home/presentation/widgets/discovery_photo.dart';
import '../../../../ui/ui.dart';

/// Licensed destination photographs already used by the traveler website.
/// They illustrate a route, never availability or a specific price.
typedef FlightIdea = ({String from, String to, String city, String image});

const flightIdeas = <FlightIdea>[
  (from: 'YVR', to: 'HND', city: 'Tokyo', image: 'tokyo'),
  (from: 'YUL', to: 'CDG', city: 'Paris', image: 'paris'),
  (from: 'YYZ', to: 'YVR', city: 'Vancouver', image: 'vancouver'),
  (from: 'YYZ', to: 'LHR', city: 'London', image: 'london'),
  (from: 'YYZ', to: 'JFK', city: 'New York', image: 'new-york'),
];

String? destinationName(String code) => switch (code) {
  'YYZ' => 'Toronto',
  'LGA' => 'New York',
  'YUL' => 'Montréal',
  'YYC' => 'Calgary',
  'BZE' => 'Belize City',
  'MIA' => 'Miami',
  _ => flightIdeas.where((r) => r.to == code).firstOrNull?.city,
};

String destinationPhoto(String code) {
  final image = switch (code) {
    'YYZ' => 'toronto',
    'LGA' => 'new-york',
    _ => flightIdeas.where((r) => r.to == code).firstOrNull?.image,
  };
  return image == null
      ? 'assets/images/home/wing-clouds.webp'
      : 'assets/images/destinations/$image.webp';
}

class DestinationPhoto extends StatelessWidget {
  const DestinationPhoto({required this.code, required this.child, super.key});
  final String code;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return ClipRRect(
      borderRadius: radius,
      child: Stack(
        children: [
          Positioned.fill(
            child: AppScope.maybeOf(context)?.discovery != null
                ? DiscoveryPhoto(name: code)
                : Image.asset(
                    destinationPhoto(code),
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                    cacheWidth: 960,
                  ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    DjlColor.ink.withValues(alpha: .02),
                    DjlColor.ink.withValues(alpha: .48),
                    DjlColor.ink.withValues(alpha: .87),
                  ],
                  stops: const [0, .43, 1],
                ),
                border: Border.all(
                  color: DjlColor.photoOutline,
                  width: 1 / MediaQuery.devicePixelRatioOf(context),
                ),
                borderRadius: radius,
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class FlightIdeas extends StatelessWidget {
  const FlightIdeas({required this.onPick, super.key});
  final ValueChanged<FlightIdea> onPick;
  @override
  Widget build(BuildContext context) {
    final api = AppScope.maybeOf(context)?.discovery;
    if (api == null) return _ideas(context, flightIdeas);
    return ListenableBuilder(
      listenable: api,
      builder: (context, _) {
        final routes = api.home?.routes;
        if (routes == null || routes.isEmpty) {
          return api.catalogFailed
              ? TextButton(
                  onPressed: () => api.refresh(),
                  child: Text(trCopy(context, 'Retry')),
                )
              : const SizedBox.shrink();
}
        return _ideas(context, [
          for (final r in routes)
            (
              from: r.origin,
              to: r.destination,
              city: r.city,
              image: r.image.url,
            ),
        ]);
      },
    );
  }

  Widget _ideas(BuildContext context, List<FlightIdea> ideas) {
    final t = DjlType.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(
            trCopy(context, 'Where to next?'),
            style: t.geist(23, 720, trackingEm: -.03),
          ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          height: 182 * scale.clamp(1.0, 2.4),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: ideas.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final route = ideas[index];
              return SizedBox(
                width: 168 * scale.clamp(1.0, 2.4),
                child: Pressable(
                  borderRadius: BorderRadius.circular(16),
                  semanticLabel: trCopy(
                    context,
                    'Search flights to ${route.city}, ${route.from} to ${route.to}',
                  ),
                  onTap: () => onPick(route),
                  child: DestinationPhoto(
                    code: route.to,
                    child: Padding(
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Align(
                            alignment: AlignmentDirectional.topEnd,
                            child: CircleAvatar(
                              radius: 16,
                              backgroundColor: DjlColor.paper,
                              child: TravelIcon(
                                TravelIcons.takeoff,
                                color: DjlColor.ink,
                                size: 17,
                              ),
                            ),
                          ),
                          const Spacer(),
                          Text(
                            trCopy(context, route.city),
                            style: t.geist(
                              23,
                              730,
                              trackingEm: -.026,
                              color: DjlColor.onInk,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            trCopy(context, '${route.from} → ${route.to}'),
                            style: t.geist(14, 600, color: DjlColor.onInk),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
