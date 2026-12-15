import 'package:djl_travel/core/i18n.dart';
import 'package:flutter/material.dart';

import '../../../../core/travel_icons.dart';
import '../../../../ui/shell/shell.dart';
import '../../../../ui/ui.dart';
import '../../data/flights_repository.dart';

/// The airport picker (`/flights/airports`, docs/design/mobile.md 6.8): the
/// screen keeps its title, "Departure airport" or "Arrival airport" (its
/// landmark), and asks "Where from?" or "Where to?" over an autofocused,
/// clearable "Search city or airport code" field. Every airport is listed
/// before typing as a code-first row, the matched text set bold; the end
/// already chosen at the other side of the trip ([unavailable]) stays
/// listed, disabled ("Your departure" / "Your arrival"), so the list never
/// jumps. A search with no match shows the exact sentence in the first row's
/// place.
///
/// Choosing a row closes the picker with its code; Back (or the platform's
/// Cancel) closes it with nothing, so the ticket keeps its value. It closes
/// once: taps that arrive while it is closing are ignored.
class AirportPickerPage extends StatefulWidget {
  const AirportPickerPage({
    required this.title,
    required this.airports,
    this.prompt,
    this.unavailable,
    super.key,
  });

  final String title;
  final List<Airport> airports;

  /// The field's prompt; by default "Where from?" for the departure and
  /// "Where to?" for the arrival (PM decision 61).
  final String? prompt;

  /// The airport chosen at the other end and why it cannot be chosen here
  /// ("Your arrival" while picking the departure).
  final ({String code, String reason})? unavailable;

  static const departureTitle = 'Departure airport';
  static const arrivalTitle = 'Arrival airport';

  /// The prompt for a picker titled [title].
  static String promptFor(String title) =>
      title == arrivalTitle ? 'Where to?' : 'Where from?';

  static const noMatch = 'No matching airports. Try a city or airport code.';

  @override
  State<AirportPickerPage> createState() => _AirportPickerPageState();
}

class _AirportPickerPageState extends State<AirportPickerPage> {
  final _query = TextEditingController();
  final _focus = FocusNode();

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
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
    // The keyboard comes up with the picker (mobile.md 3.3).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.text;
    final matches = matchingAirports(widget.airports, query);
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
          Expanded(
            child: SafeArea(
              top: false,
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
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
                      BrandField(
                        controller: _query,
                        focusNode: _focus,
                        label:
                            widget.prompt ??
                            AirportPickerPage.promptFor(widget.title),
                        placeholder: 'Search city or airport code',
                        textInputAction: TextInputAction.search,
                        privateInput: false,
                        suffix: query.isEmpty
                            ? null
                            : IconButton(
                                // As every search field's clear control
                                // reads it (PM decision 129 (4)).
                                tooltip: trCopy(context, 'Clear search'),
                                onPressed: () {
                                  _query.clear();
                                  _focus.requestFocus();
                                },
                                icon: TravelIcon(
                                  TravelIcons.close,
                                  size: 18,
                                  color: DjlType.of(context).secondary,
                                  strokeWidth: 2,
                                ),
                              ),
                      ),
                      const SizedBox(height: DjlSpace.md),
                      if (matches.isEmpty)
                        const _NoMatch()
                      else
                        for (final (index, airport) in matches.indexed) ...[
                          if (index > 0) const Hairline(indent: 4),
                          _AirportRow(
                            airport: airport,
                            query: query,
                            reason: airport.code == widget.unavailable?.code
                                ? widget.unavailable!.reason
                                : null,
                            onTap: () => _close(airport.code),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The exact no-match sentence, in the first row's place, read politely.
class _NoMatch extends StatelessWidget {
  const _NoMatch();

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final style = t.geist(15.5, 520, height: 1.4, color: t.secondary);
    return Semantics(
      container: true,
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              TravelIcons.search,
              size: 18,
              line: style,
              color: t.secondary,
              strokeWidth: 1.7,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                trCopy(context, AirportPickerPage.noMatch),
                style: style,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One airport, code first (20 pt) with its name under it, the text the
/// traveler typed set bold. With a [reason] the row is the other end of the
/// trip: shown, dimmed, not choosable, read as "YYZ, Toronto Pearson, Your
/// departure, unavailable".
class _AirportRow extends StatelessWidget {
  const _AirportRow({
    required this.airport,
    required this.query,
    required this.onTap,
    this.reason,
  });

  final Airport airport;
  final String query;
  final VoidCallback onTap;
  final String? reason;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final enabled = reason == null;
    final ink = enabled ? DjlColor.ink : t.secondary;
    // From 130% text the reason moves under the airport, so the name keeps
    // the row's width instead of breaking beside it.
    final stacked = djlStacks(context);
    final reasonText = reason == null
        ? null
        : Text(trCopy(context, reason!), style: t.caption);
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  _highlight(
                    airport.code,
                    query,
                    t.geist(20, 640, height: 1.15, color: ink),
                    t.geist(20, 780, height: 1.15, color: ink),
                  ),
                ),
                const SizedBox(height: 2),
                Text.rich(
                  _highlight(
                    airport.name,
                    query,
                    t.geist(15, 450, height: 1.35, color: t.secondary),
                    t.geist(15, 700, height: 1.35, color: ink),
                  ),
                ),
                if (stacked && reasonText != null) ...[
                  const SizedBox(height: 2),
                  reasonText,
                ],
              ],
            ),
          ),
          if (!stacked && reasonText != null) ...[
            const SizedBox(width: DjlSpace.sm),
            reasonText,
          ],
        ],
      ),
    );
    final label = '${airport.code}, ${airport.name}';
    if (!enabled) {
      return Semantics(
        container: true,
        enabled: false,
        label: trCopy(context, '$label, $reason, unavailable'),
        excludeSemantics: true,
        child: row,
      );
    }
    return Pressable(
      onTap: onTap,
      semanticLabel: trCopy(context, label),
      pressedScale: DjlMotion.cardPressScale,
      alignment: AlignmentDirectional.centerStart,
      borderRadius: BorderRadius.circular(DjlRadius.row),
      child: row,
    );
  }
}

/// [text] with each case-insensitive occurrence of the trimmed [query] set
/// in [strong]: the matched text bold (mobile.md 6.8).
TextSpan _highlight(
  String text,
  String query,
  TextStyle base,
  TextStyle strong,
) {
  final needle = query.trim().toLowerCase();
  if (needle.isEmpty) return TextSpan(text: text, style: base);
  final haystack = text.toLowerCase();
  final spans = <TextSpan>[];
  var start = 0;
  while (true) {
    final at = haystack.indexOf(needle, start);
    if (at < 0) break;
    if (at > start) {
      spans.add(TextSpan(text: text.substring(start, at), style: base));
    }
    spans.add(
      TextSpan(text: text.substring(at, at + needle.length), style: strong),
    );
    start = at + needle.length;
  }
  if (start < text.length) {
    spans.add(TextSpan(text: text.substring(start), style: base));
  }
  return TextSpan(children: spans);
}
