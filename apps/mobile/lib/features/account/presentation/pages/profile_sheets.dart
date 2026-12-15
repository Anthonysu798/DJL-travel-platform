part of 'profile_editor.dart';

Future<T?> showProfileSheet<T>(
  BuildContext context,
  Widget content, {
  bool sky = false,
}) {
  final reduced = DjlMotion.reduced(context);
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    elevation: 0,
    showDragHandle: false,
    barrierColor: TravelPalette.modalScrim,
    sheetAnimationStyle: reduced
        ? AnimationStyle.noAnimation
        : AnimationStyle(
            duration: DjlMotion.enter,
            reverseDuration: DjlMotion.status,
          ),
    constraints: const BoxConstraints(maxWidth: 540),
    builder: (c) {
      final theme = Theme.of(c);
      final dark = theme.brightness == Brightness.dark;
      final base = theme.colorScheme.surface;
      return SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(10, 0, 10, 10),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
          child: Material(
            color: base,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(30),
            child: Ink(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, .57],
                  colors: [
                    sky
                        ? (dark ? TravelPalette.navy : TravelPalette.skyPale)
                        : base,
                    base,
                  ],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: .22,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                  Flexible(child: content),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

Widget _sheetTitle(BuildContext context, String text) => Semantics(
  header: true,
  child: Text(
    trCopy(context, text),
    textAlign: TextAlign.center,
    style: const TextStyle(
      fontSize: 24,
      height: 1.2,
      fontWeight: FontWeight.w700,
      letterSpacing: -.75,
    ),
  ),
);

class _SavedSheet extends StatelessWidget {
  const _SavedSheet();
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FlightScene(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _sheetTitle(context, 'Profile updated'),
              const SizedBox(height: 8),
              Text(
                trCopy(context, 'Your changes are saved on this device.'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.42,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? DjlColor.onInkQuiet
                      : DjlColor.secondary,
                ),
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: () {
                  TravelFeedback.selectionClick();
                  Navigator.pop(context);
                },
                child: Text(trCopy(context, 'Done')),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One finite arrival. A tap sends the plane around again without delaying dismissal.
class _FlightScene extends StatefulWidget {
  const _FlightScene();
  @override
  State<_FlightScene> createState() => _FlightSceneState();
}

class _FlightSceneState extends State<_FlightScene>
    with SingleTickerProviderStateMixin {
  late final flight = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1050),
  );
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (DjlMotion.reduced(context)) {
      flight.value = 1;
    } else if (!started) {
      flight.forward();
    }
    started = true;
  }

  @override
  void dispose() {
    flight.dispose();
    super.dispose();
  }

  void replay() {
    if (DjlMotion.reduced(context) || flight.isAnimating) return;
    TravelFeedback.lightImpact();
    flight.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final quiet = DjlMotion.reduced(context);
    return Semantics(
      button: !quiet,
      label: quiet ? null : trCopy(context, 'Replay flight'),
      child: GestureDetector(
        key: const ValueKey('flight-art'),
        onTap: quiet ? null : replay,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          height: (MediaQuery.sizeOf(context).height * .235).clamp(
            120.0,
            188.0,
          ),
          child: AnimatedBuilder(
            animation: flight,
            child: Image.asset(
              'assets/images/home/profile-flight.webp',
              excludeFromSemantics: true,
              fit: BoxFit.contain,
            ),
            builder: (c, art) {
              final t = flight.value;
              final arrival = Curves.easeOutQuart.transform(t);
              final lift = math.sin(math.pi * t);
              return CustomPaint(
                painter: _Sky(t, dark),
                child: Center(
                  child: Transform.translate(
                    offset: Offset(
                      -56 * (1 - arrival),
                      24 * (1 - arrival) - 6 * lift,
                    ),
                    child: Transform.rotate(
                      angle: -.055 * lift,
                      child: Transform.scale(
                        scale: .84 + .16 * arrival,
                        child: art,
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
  }
}

class _Sky extends CustomPainter {
  const _Sky(this.t, this.dark);
  final double t;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final accent = dark ? DjlColor.lemon : TravelPalette.gold;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round
      ..color = (dark ? TravelPalette.surface : TravelPalette.profileBlue)
          .withValues(alpha: .38);
    final path = Path()
      ..moveTo(-3, h * .55)
      ..cubicTo(w * .22, h * .39, w * .23, h * .96, w * .52, h * .8)
      ..cubicTo(w * .78, h * .65, w * .91, h * .53, w + 2, h * .22);
    for (final metric in path.computeMetrics()) {
      for (double offset = 8 * t; offset < metric.length; offset += 8) {
        canvas.drawPath(metric.extractPath(offset, offset + 3), line);
      }
    }
    final paint = Paint();
    for (final (i, (x, y, r)) in const [
      (.12, .31, 6.0),
      (.22, .14, 3.5),
      (.85, .59, 6.0),
      (.74, .85, 3.5),
      (.89, .16, 4.0),
      (.16, .82, 3.0),
    ].indexed) {
      final wave = math.sin(math.pi * t * (i.isEven ? 1 : 2));
      canvas.save();
      canvas.translate(x * w, y * h - 8 * wave);
      canvas.rotate(.4 * wave);
      final radius = r * (1 + .35 * wave);
      paint.color = i % 3 == 0
          ? accent
          : (dark ? TravelPalette.surface : TravelPalette.profileQuiet);
      final star = Path()..moveTo(0, -radius);
      for (int n = 0; n < 4; n++) {
        final a = n * math.pi / 2;
        star.quadraticBezierTo(
          0,
          0,
          radius * math.cos(a),
          radius * math.sin(a),
        );
      }
      canvas.drawPath(star, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_Sky old) => old.t != t || old.dark != dark;
}

class _AvatarSheet extends StatefulWidget {
  const _AvatarSheet(this.current);
  final String current;
  @override
  State<_AvatarSheet> createState() => _AvatarSheetState();
}

class _AvatarSheetState extends State<_AvatarSheet> {
  late String selected = widget.current;
  void select(String item) {
    if (item == selected) return;
    TravelFeedback.selectionClick();
    setState(() => selected = item);
  }

  @override
  Widget build(BuildContext context) {
    final duration = DjlMotion.of(context, DjlMotion.fill);
    final theme = Theme.of(context);
    final list = [
      if (!avatars.contains(widget.current)) widget.current,
      ...avatars,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _sheetTitle(context, 'Profile photo'),
          const SizedBox(height: 14),
          GestureDetector(
            onHorizontalDragEnd: (d) {
              final speed = d.primaryVelocity ?? 0;
              if (speed.abs() > 80) {
                select(
                  list[(list.indexOf(selected) + (speed < 0 ? 1 : -1)) %
                      list.length],
                );
              }
            },
            child: AnimatedSwitcher(
              duration: duration,
              switchInCurve: DjlMotion.ease,
              transitionBuilder: (child, a) => ScaleTransition(
                scale: Tween<double>(begin: .82, end: 1).animate(a),
                child: FadeTransition(opacity: a, child: child),
              ),
              child: Center(
                key: ValueKey(list.indexOf(selected)),
                child: Portrait(selected, radius: 62),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 8,
            children: [
              for (final (i, item) in list.indexed)
                Semantics(
                  button: true,
                  selected: selected == item,
                  label: trCopy(context, switch (item) {
                    'pilot.png' => 'Pilot',
                    'boarding.png' => 'Suitcase',
                    'passport.webp' => 'Passport',
                    'bag.webp' => 'Travel bag',
                    _ => 'Your photo',
                  }),
                  child: InkWell(
                    key: ValueKey(
                      i == 0 && list.length > 4
                          ? 'avatar-custom'
                          : 'avatar-$item',
                    ),
                    customBorder: const CircleBorder(),
                    onTap: () => select(item),
                    child: AnimatedContainer(
                      duration: duration,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          width: 2,
                          color: item == selected
                              ? theme.colorScheme.primary
                              : Colors.transparent,
                        ),
                      ),
                      child: AnimatedScale(
                        duration: duration,
                        scale: item == selected ? 1 : .89,
                        child: Portrait(item, radius: 22),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 22),
          FilledButton(
            onPressed: () => Navigator.pop(context, selected),
            child: Text(trCopy(context, 'Use avatar')),
          ),
          const SizedBox(height: 4),
          TextButton.icon(
            onPressed: () => Navigator.pop(context, 'library'),
            icon: const TravelIcon(TravelIcons.gallery, size: 20),
            label: Text(trCopy(context, 'Choose from photos')),
          ),
          if (widget.current != avatars.first)
            TextButton(
              onPressed: () => Navigator.pop(context, avatars.first),
              child: Text(trCopy(context, 'Restore default')),
            ),
        ],
      ),
    );
  }
}
