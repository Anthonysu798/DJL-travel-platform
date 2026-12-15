part of 'home_inbox.dart';

class _InboxArt extends StatelessWidget {
  const _InboxArt(this.kind, {this.size = 56});
  final String kind;
  final double size;
  @override
  Widget build(BuildContext c) {
    final (asset, index) = switch (kind) {
      'flight' || 'fare' => ('trip-actions', 0),
      'hotel' => ('trip-actions', 1),
      'car' || 'rental' => ('trip-actions', 2),
      'saved' => ('inbox', 1),
      'refund' => ('inbox', 2),
      _ => ('inbox', 0),
    };
    return SizedBox.square(
      dimension: size,
      child: ClipRect(
        child: OverflowBox(
          minWidth: size * 3,
          maxWidth: size * 3,
          minHeight: size,
          maxHeight: size,
          alignment: Alignment(index - 1.0, 0),
          child: Image.asset(
            'assets/images/home/$asset.webp',
            fit: BoxFit.fill,
            excludeFromSemantics: true,
          ),
        ),
      ),
    );
  }
}

class _InboxRow extends StatefulWidget {
  const _InboxRow({
    required this.item,
    required this.kind,
    required this.read,
    required this.open,
    required this.onTap,
    required this.onRemove,
    required this.slide,
  });
  final _Update item;
  final String kind;
  final bool read, open;
  final VoidCallback onTap, onRemove;
  final ValueChanged<bool> slide;
  @override
  State<_InboxRow> createState() => _InboxRowState();
}

class _InboxRowState extends State<_InboxRow> {
  double? drag;
  bool armed = false;
  bool leaving = false;
  void dismiss() {
    if (leaving) return;
    if (DjlMotion.of(context, DjlMotion.state) == Duration.zero) {
      widget.onRemove();
      return;
    }
    setState(() => leaving = true);
  }

  @override
  Widget build(BuildContext c) {
    final t = DjlType.of(c);
    final d = DjlMotion.of(c, DjlMotion.state);
    final remove = trCopy(c, 'Remove notification');
    final item = widget.item;
    return LayoutBuilder(
      builder: (c, box) {
        final width = box.maxWidth;
        final threshold = width * .57;
        final offset = leaving ? width : drag ?? (widget.open ? 88.0 : 0);
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 1, end: leaving ? 0 : 1),
          duration: d,
          curve: DjlMotion.ease,
          onEnd: () {
            if (leaving) widget.onRemove();
          },
          builder: (_, value, child) => ClipRect(
            child: Align(
              alignment: Alignment.topCenter,
              heightFactor: value,
              child: child,
            ),
          ),
          child: IgnorePointer(
            ignoring: leaving,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ColoredBox(
                      color: DjlColor.error,
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: ExcludeSemantics(
                          child: IconButton(
                            key: ValueKey('remove-${item.key}'),
                            onPressed: dismiss,
                            style: IconButton.styleFrom(
                              fixedSize: const Size(88, 64),
                            ),
                            icon: AnimatedScale(
                              duration: d,
                              scale: armed ? 1.25 : 1,
                              child: const TravelIcon(
                                TravelIcons.delete,
                                color: DjlColor.paper,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  GestureDetector(
                    onHorizontalDragStart: (_) {
                      widget.slide(true);
                      setState(() => drag = offset);
                    },
                    onHorizontalDragUpdate: (e) {
                      final next = ((drag ?? 0) - e.delta.dx).clamp(0.0, width);
                      if (!armed && next >= threshold) {
                        TravelFeedback.mediumImpact();
                      }
                      setState(() {
                        drag = next;
                        armed = next >= threshold;
                      });
                    },
                    onHorizontalDragEnd: (e) {
                      final commit = armed;
                      final reveal =
                          !commit &&
                          ((e.primaryVelocity ?? 0) < -400 ||
                              ((e.primaryVelocity ?? 0) < 400 &&
                                  (drag ?? offset) > 42));
                      setState(() {
                        drag = null;
                        armed = false;
                      });
                      widget.slide(reveal);
                      if (commit) {
                        dismiss();
                      } else if (reveal) {
                        TravelFeedback.selectionClick();
                      }
                    },
                    onHorizontalDragCancel: () {
                      setState(() {
                        drag = null;
                        armed = false;
                      });
                      widget.slide(false);
                    },
                    child: AnimatedContainer(
                      duration: drag == null ? d : Duration.zero,
                      curve: DjlMotion.ease,
                      transform: Matrix4.translationValues(-offset, 0, 0),
                      color: DjlColor.paper,
                      child: AnimatedContainer(
                        duration: d,
                        color: widget.read ? DjlColor.paper : DjlColor.stub,
                        padding: const EdgeInsets.fromLTRB(10, 12, 0, 12),
                        child: Row(
                          children: [
                            Expanded(
                              child: Pressable.card(
                                onTap: widget.open
                                    ? () => widget.slide(false)
                                    : widget.onTap,
                                semanticLabel: [
                                  if (!widget.read) trCopy(c, 'Unread'),
                                  trCopy(c, item.title),
                                  trCopy(c, item.detail),
                                ].join(', '),
                                child: Row(
                                  children: [
                                    Stack(
                                      children: [
                                        _InboxArt(
                                          widget.kind,
                                          size: width < 330 ? 42 : 56,
                                        ),
                                        if (!widget.read)
                                          const Positioned(
                                            top: 0,
                                            right: 0,
                                            child: CircleAvatar(
                                              radius: 5,
                                              backgroundColor:
                                                  TravelPalette.favorite,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            trCopy(c, item.title),
                                            style: t.geist(
                                              16,
                                              widget.read ? 540 : 740,
                                              trackingEm: -.018,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            trCopy(c, item.detail),
                                            style: t.geist(
                                              14,
                                              450,
                                              color: t.secondary,
                                              height: 1.35,
                                            ),
                                          ),
                                          if (widget.kind == 'fare')
                                            Text(
                                              trCopy(c, 'Test fare'),
                                              style: t.caption,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            PopupMenuButton<String>(
                              tooltip: trCopy(c, 'Actions'),
                              icon: const TravelIcon(
                                TravelIcons.more,
                                size: 20,
                              ),
                              onSelected: (_) => dismiss(),
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text(
                                    remove,
                                    style: t.geist(
                                      15,
                                      570,
                                      color: DjlColor.error,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
