part of 'explore_page.dart';

class _SavedCount extends StatelessWidget {
  const _SavedCount(this.count);
  final int count;
  @override
  Widget build(BuildContext c) => Badge(
    isLabelVisible: count > 0,
    backgroundColor: TravelPalette.favorite,
    label: AnimatedSwitcher(
      duration: DjlMotion.of(c, DjlMotion.fast),
      child: Text(
        '$count',
        key: ValueKey(count),
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: DjlColor.paper,
        ),
      ),
    ),
    child: const TravelIcon(
      TravelIcons.favourite,
      size: 26,
      strokeWidth: 1.9,
      color: DjlColor.ink,
    ),
  );
}

class _Save extends StatefulWidget {
  const _Save(this.owner, this.place, {this.onRemoved});
  final VoidCallback? onRemoved;
  final _ExplorePageState owner;
  final GuidePlace place;
  @override
  State<_Save> createState() => _SaveState();
}

class _SaveState extends State<_Save> with SingleTickerProviderStateMixin {
  late final beat = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 530),
    value: 1,
  );
  Timer? second;
  @override
  void dispose() {
    second?.cancel();
    beat.dispose();
    super.dispose();
  }

  Future<void> toggle(bool saved) async {
    final id = widget.place.id;
    second?.cancel();
    if (saved) {
      TravelFeedback.selectionClick();
    } else {
      TravelFeedback.lightImpact();
    }
    if (!DjlMotion.reduced(context)) {
      beat.duration = Duration(milliseconds: saved ? 180 : 530);
      beat.forward(from: 0);
      if (!saved) {
        second = Timer(const Duration(milliseconds: 205), () {
          if (mounted &&
              widget.place.id == id &&
              widget.owner.saves.ids.contains(id) &&
              !DjlMotion.reduced(context)) {
            TravelFeedback.selectionClick();
          }
        });
      }
    }
    final messenger = ScaffoldMessenger.of(context);
    final message = trCopy(context, 'Couldn’t update. Please retry.');
    final onRemoved = widget.onRemoved;
    final ok = await widget.owner.saves.toggle(id);
    if (saved && ok) onRemoved?.call();
    if (!ok && messenger.mounted) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(SnackBar(content: Text(message)));
    }
  }

  @override
  Widget build(BuildContext c) => ListenableBuilder(
    listenable: widget.owner.saves,
    builder: (c, _) {
      final saved = widget.owner.saves.ids.contains(widget.place.id);
      final label = trCopy(
        c,
        saved ? 'Unsave {place}' : 'Save {place}',
      ).replaceFirst('{place}', trCopy(c, widget.place.name));
      final quiet = DjlMotion.reduced(c);
      return Semantics(
        toggled: saved,
        child: Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Pressable(
            semanticLabel: label,
            onTap: () => toggle(saved),
            minSize: 48,
            child: AnimatedBuilder(
              animation: beat,
              builder: (c, _) {
                final t = quiet ? 1.0 : beat.value;
                final pulse = saved
                    ? .32 * math.sin(t * math.pi * 4) * math.pow(1 - t, 1.4)
                    : -.18 * math.sin(math.pi * t);
                return CustomPaint(
                  foregroundPainter: saved && !quiet ? _HeartEcho(t) : null,
                  child: AnimatedContainer(
                    duration: DjlMotion.of(c, DjlMotion.fast),
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: saved
                          ? TravelPalette.favoriteSurface
                          : DjlColor.paper,
                    ),
                    child: Center(
                      child: Transform.scale(
                        scale: 1 + pulse,
                        child: saved
                            ? const TravelIcon(
                                TravelIcons.saved,
                                color: TravelPalette.favorite,
                                size: 24,
                              )
                            : const TravelIcon(
                                TravelIcons.favourite,
                                color: DjlColor.ink,
                                size: 24,
                                strokeWidth: 1.8,
                              ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

class _HeartEcho extends CustomPainter {
  const _HeartEcho(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    if (t >= .85) return;
    final progress = Curves.easeOutQuad.transform(t / .85);
    final center = size.center(Offset.zero);
    final paint = Paint()..strokeCap = StrokeCap.round;
    for (var i = 0; i < 8; i++) {
      final angle = i * math.pi / 4 + .15;
      final unit = Offset(math.cos(angle), math.sin(angle));
      paint.color =
          (i.isEven ? TravelPalette.favorite : TravelPalette.favoriteSpark)
              .withValues(alpha: 1 - progress);
      paint.strokeWidth = 2.4;
      canvas.drawLine(
        center + unit * (13 + 13 * progress),
        center + unit * (16 + 14 * progress),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_HeartEcho old) => old.t != t;
}
