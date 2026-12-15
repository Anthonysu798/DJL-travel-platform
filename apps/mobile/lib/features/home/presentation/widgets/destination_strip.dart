import 'package:djl_travel/core/travel_palette.g.dart';
import 'package:djl_travel/core/feedback.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../../../../core/i18n.dart';
import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';
import 'home_card.dart';

const _red = TravelPalette.favorite;

class DestinationStrip extends StatefulWidget {
  const DestinationStrip({
    required this.names,
    required this.saved,
    required this.savedOnly,
    required this.onFilter,
    required this.onLike,
    required this.onSelect,
    required this.photo,
    super.key,
  });
  final List<String> names;
  final Set<String> saved;
  final bool savedOnly;
  final VoidCallback onFilter;
  final ValueChanged<String> onLike, onSelect;
  final Widget Function(int) photo;
  @override
  State<DestinationStrip> createState() => _DestinationStripState();
}

class _DestinationStripState extends State<DestinationStrip> {
  final scroll = ScrollController();
  @override
  void didUpdateWidget(DestinationStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.savedOnly != widget.savedOnly && scroll.hasClients) {
      scroll.jumpTo(0);
    }
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final only = widget.savedOnly;
    final shown = only ? widget.saved.toList().reversed.toList() : widget.names;
    final label = trCopy(context, 'Saved destinations');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: FitText.title(
                    'Popular destinations',
                    style: t.geist(23, 760, trackingEm: -.025),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Tooltip(
                message: label,
                child: Pressable(
                  semanticLabel: '$label, ${widget.saved.length}',
                  selected: only,
                  selectionClick: true,
                  onTap: widget.onFilter,
                  child: AnimatedContainer(
                    duration: DjlMotion.of(context, DjlMotion.state),
                    curve: DjlMotion.ease,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: only
                          ? TravelPalette.favoriteSurface
                          : TravelPalette.surface,
                      border: Border.all(
                        color: only
                            ? TravelPalette.favoriteHalo
                            : TravelPalette.mintRule,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TravelIcon(
                          only || widget.saved.isNotEmpty
                              ? TravelIcons.saved
                              : TravelIcons.favourite,
                          size: 18,
                          color: only || widget.saved.isNotEmpty
                              ? _red
                              : TravelPalette.black,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${widget.saved.length}',
                          style: t.geist(
                            15,
                            700,
                            color: only ? _red : TravelPalette.black,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        if (shown.isEmpty)
          Container(
            decoration: BoxDecoration(
              color: TravelPalette.surface,
              borderRadius: BorderRadius.circular(HomeCard.radius),
            ),
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 10),
            child: Column(
              children: [
                const TravelIcon(TravelIcons.favourite, size: 25, color: _red),
                const SizedBox(height: 8),
                Text(
                  trCopy(context, 'No saved destinations'),
                  style: t.title2,
                  textAlign: TextAlign.center,
                ),
                TextButton(
                  onPressed: widget.onFilter,
                  child: Text(
                    trCopy(context, 'View all destinations'),
                    style: t.button,
                  ),
                ),
              ],
            ),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final width = (box.maxWidth * .432).clamp(138.0, 207.0);
              return SizedBox(
                height: width * 1.08,
                child: ListView.separated(
                  controller: scroll,
                  primary: false,
                  scrollDirection: Axis.horizontal,
                  itemCount: shown.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final name = shown[index];
                    final display = trCopy(context, name.split(',').first);
                    return SizedBox(
                      key: ValueKey(name),
                      width: width,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          HomeCard(
                            photo: true,
                            semanticLabel: name,
                            onTap: () {
                              TravelFeedback.selectionClick();
                              widget.onSelect(name);
                            },
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(
                                HomeCard.radius,
                              ),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  widget.photo(widget.names.indexOf(name)),
                                  const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Colors.transparent,
                                          TravelPalette.cardShadow,
                                          TravelPalette.photoScrim,
                                        ],
                                        stops: [0, .4, 1],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    bottom: 14,
                                    left: 14,
                                    right: 10,
                                    child: FittedBox(
                                      alignment: Alignment.centerLeft,
                                      fit: BoxFit.scaleDown,
                                      child: Text(
                                        display,
                                        style: t.geist(
                                          21,
                                          740,
                                          color: TravelPalette.surface,
                                          trackingEm: -.02,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            top: 4,
                            right: 4,
                            child: _LikeButton(
                              name: name,
                              liked: widget.saved.contains(name),
                              onTap: () => widget.onLike(name),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
      ],
    );
  }
}

class _LikeButton extends StatefulWidget {
  const _LikeButton({
    required this.name,
    required this.liked,
    required this.onTap,
  });
  final String name;
  final bool liked;
  final VoidCallback onTap;
  @override
  State<_LikeButton> createState() => _LikeButtonState();
}

class _LikeButtonState extends State<_LikeButton>
    with SingleTickerProviderStateMixin {
  late final burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
    value: 1,
  );
  @override
  void dispose() {
    burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final liked = widget.liked;
    final label =
        '${trCopy(context, liked ? 'Remove from saved' : 'Save')} ${trCopy(context, widget.name)}';
    return Semantics(
      toggled: liked,
      child: IconButton(
        tooltip: label,
        onPressed: () {
          if (liked) {
            TravelFeedback.selectionClick();
          } else {
            TravelFeedback.lightImpact();
          }
          if (!DjlMotion.reduced(context)) burst.forward(from: 0);
          widget.onTap();
        },
        padding: EdgeInsets.zero,
        style: IconButton.styleFrom(fixedSize: const Size.square(48)),
        icon: AnimatedBuilder(
          animation: burst,
          builder: (context, _) {
            final t = burst.value;
            final pop = math.sin(t * math.pi * 2.8) * math.pow(1 - t, 2);
            return CustomPaint(
              foregroundPainter: liked ? _HeartBurst(t) : null,
              child: Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: TravelPalette.surface,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: TravelPalette.overlaySoft,
                      blurRadius: 7,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Center(
                  child: Transform.scale(
                    scale: 1 + (liked ? .56 : -.25) * pop,
                    child: liked
                        ? const TravelIcon(
                            TravelIcons.saved,
                            color: _red,
                            size: 23,
                          )
                        : const TravelIcon(
                            TravelIcons.favourite,
                            size: 20,
                            color: TravelPalette.black,
                            strokeWidth: 1.9,
                          ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HeartBurst extends CustomPainter {
  const _HeartBurst(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (t >= 1) return;
    final origin = size.center(Offset.zero);
    final progress = Curves.easeOutCubic.transform(t);
    for (int i = 0; i < 8; i++) {
      final a = math.pi * i / 4 + .18;
      final direction = Offset(math.cos(a), math.sin(a));
      final paint = Paint()
        ..color = (i.isEven ? _red : TravelPalette.favoriteSpark).withValues(
          alpha: 1 - t,
        )
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 2.6 * (1 - t);
      canvas.drawLine(
        origin + direction * (12 + 13 * progress),
        origin + direction * (14 + 16 * progress),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HeartBurst old) => old.t != t;
}
