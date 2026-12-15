import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_format.dart' show zonePlace;
import '../../../../core/travel_icons.dart';
import '../../../../ui/ui.dart';
import '../../../../ui/shell/shell.dart';
import '../../domain/rental_counters.dart';
import '../widgets/car_labels.dart';

/// The rental counter picker ("Pick-up location" / "Drop-off location",
/// mobile.md 6.9): an autofocused, clearable "Search city, airport or code",
/// every counter listed before typing under its country (sentence case, no
/// flags), code first with the zone as a place and the airport under it,
/// and the exact no-match sentence in the first row's place. The drop-off
/// picker is given only the pick-up's country. Closes with the chosen
/// counter's code; Back leaves the value unchanged. It closes once: taps
/// that arrive while it is closing are ignored.
class CounterPickerPage extends StatefulWidget {
  const CounterPickerPage({
    required this.title,
    required this.counters,
    super.key,
  });
  final String title;
  final List<RentalLocation> counters;

  @override
  State<CounterPickerPage> createState() => _CounterPickerPageState();
}

class _CounterPickerPageState extends State<CounterPickerPage> {
  final _query = TextEditingController();

  /// Whether the picker has started closing.
  bool _closing = false;

  /// Closes the picker once (finish review NF1), with the chosen [code] or
  /// with nothing (Cancel, Close). A second tap while it closes (Cancel
  /// twice, Cancel then a row, a row during the close) changes nothing, and
  /// a picker that is no longer the screen on top never pops another one.
  void _close([String? code]) {
    final route = ModalRoute.of(context);
    if (_closing || route == null || !route.isCurrent) return;
    _closing = true;
    Navigator.of(context).pop(code);
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final matches = widget.counters
        .where((counter) => counter.matches(_query.text))
        .toList();
    // Countries in the order their first counter is listed.
    final countries = <String, List<RentalLocation>>{};
    for (final counter in matches) {
      countries.putIfAbsent(counter.country, () => []).add(counter);
    }
    return Scaffold(
      backgroundColor: DjlColor.paper,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Presented as a sheet (PM decision 89): iOS Cancel under the
          // grabber, Android Close; both leave the value unchanged.
          DjlNavBar(
            title: trCopy(context, widget.title),
            background: DjlColor.paper,
            leading: DjlNavBar.sheetLeadingOf(context),
            onBack: _close,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              DjlSpace.gutter,
              DjlSpace.xs,
              DjlSpace.gutter,
              DjlSpace.sm,
            ),
            child: _SearchField(
              controller: _query,
              onChanged: (_) => setState(() {}),
            ),
          ),
          Expanded(
            child: SafeArea(
              top: false,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(
                  DjlSpace.gutter,
                  DjlSpace.xs,
                  DjlSpace.gutter,
                  DjlSpace.xxl,
                ),
                children: [
                  if (matches.isEmpty)
                    const InlineNotice(
                      'No matching rental counters. Try a city or airport code.',
                      tone: DjlTone.neutral,
                    ),
                  for (final MapEntry(key: country, value: counters)
                      in countries.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 16, 4, 6),
                      child: Semantics(
                        header: true,
                        child: Text(
                          trCopy(context, CarLabels.country(country)),
                          style: t.geist(14, 640, color: t.secondary),
                        ),
                      ),
                    ),
                    for (var i = 0; i < counters.length; i++) ...[
                      if (i > 0) const Hairline(indent: 4),
                      CounterRow(
                        counter: counters[i],
                        onTap: () => _close(counters[i].code),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The search field (BrandField: its label above, a Control Border
/// stroke), focused when the picker opens, with a clear button once
/// something is typed.
class _SearchField extends StatefulWidget {
  const _SearchField({required this.controller, required this.onChanged});

  final TextEditingController controller;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return BrandField(
      controller: controller,
      focusNode: _focus,
      label: 'Search city, airport or code',
      privateInput: false,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      suffix: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: trCopy(context, 'Clear search'),
              onPressed: () {
                controller.clear();
                widget.onChanged('');
              },
              icon: const TravelIcon(
                TravelIcons.close,
                size: 18,
                color: DjlColor.ink,
                strokeWidth: 1.8,
              ),
            ),
    );
  }
}

/// The counter's code and its zone as a place, "YYZ · Toronto time", on
/// one line where it fits. Where it does not (large text), the place moves
/// whole under the code, "time" never split from its place (PM decision
/// 132 (7)): "YYZ ·" over "Toronto time", which is set just small enough
/// to fit when even the place alone is wider than the line.
class _CodeAndPlace extends StatelessWidget {
  const _CodeAndPlace({required this.counter});

  final RentalLocation counter;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final codeStyle = t.geist(20, 740, height: 1.2);
    final placeStyle = t.geist(14, 500, height: 1.2, color: t.secondary);
    final place = zonePlace(counter.zone.id);
    final line = TextSpan(
      children: [
        TextSpan(text: trCopy(context, counter.code), style: codeStyle),
        TextSpan(text: trCopy(context, ' · $place'), style: placeStyle),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: line,
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          maxLines: 1,
        )..layout(maxWidth: constraints.maxWidth);
        final fits = !painter.didExceedMaxLines;
        painter.dispose();
        if (fits) return Text.rich(line);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: trCopy(context, counter.code),
                    style: codeStyle,
                  ),
                  TextSpan(text: ' ·', style: placeStyle),
                ],
              ),
            ),
            FitText(
              trCopy(context, CarLabels.zoneLabel(counter.zone.id)),
              semanticsLabel: trCopy(context, place),
              style: placeStyle,
            ),
          ],
        );
      },
    );
  }
}

/// One counter: "YYZ · Toronto time" (the code first, large, then its
/// zone as a place, never split before "time") over the airport's name.
/// One button read as both lines. The picker and Explore's cars board list counters with it.
class CounterRow extends StatelessWidget {
  const CounterRow({required this.counter, required this.onTap, super.key});

  final RentalLocation counter;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Pressable(
      onTap: onTap,
      pressedScale: DjlMotion.cardPressScale,
      alignment: AlignmentDirectional.centerStart,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _CodeAndPlace(counter: counter),
                  const SizedBox(height: 2),
                  Text(
                    trCopy(context, counter.label),
                    style: t.geist(15, 500, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(width: DjlSpace.sm),
            ExcludeSemantics(
              child: TravelIcon(
                TravelIcons.next,
                size: 18,
                color: t.secondary,
                strokeWidth: TravelIcons.restStroke,
                scaleWithText: true,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
