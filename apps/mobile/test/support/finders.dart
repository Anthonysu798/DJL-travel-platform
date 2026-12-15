// The finder contract (docs/design/mobile.md 11): one helper per kind of
// control a test looks for, matching the "Ticket and Ledger" components every
// screen shows. Screens change; the finders tests use do not. Every screen
// has moved, so P7 has removed the old-widget branches (the floating-label
// TextField, ChoiceChip, the DateControl and OutlinedButton cells, the
// DropdownButtonFormField pickers, SwitchListTile, ValidatedTextField and the
// OfferButton card). The Material types the components still build on stay:
// the buttons inside DjlPill and TextAction, FilterChip inside DjlChip,
// TextField inside BrandField, Switch, the Android NavigationBar and
// BackButton.
//
// Each helper returns the outermost matching control, so a test that reads a
// widget's properties gets the same widget it got from the type-bound finder
// it replaces (`tester.widget<FilledButton>(action(…))`).
import 'package:djl_travel/features/cars/presentation/pages/cars_page.dart'
    show CarResult;
import 'package:djl_travel/ui/cards.dart';
import 'package:djl_travel/ui/compact_search.dart';
import 'package:djl_travel/core/travel_icons.dart';
import 'package:djl_travel/ui/fields.dart';
import 'package:djl_travel/ui/money.dart';
import 'package:djl_travel/ui/pressable.dart';
import 'package:djl_travel/ui/price_stub.dart';
import 'package:djl_travel/ui/shell/shell.dart';
import 'package:djl_travel/ui/ticket.dart';
import 'package:djl_travel/ui/type.dart' show RouteText;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The kind of action a label names. DjlPill keeps the Material button
/// types: ink and lemon pills are [FilledButton]s, outline pills
/// [OutlinedButton]s, quiet pills [TextButton]s.
enum ActionKind {
  /// The one primary action: [FilledButton] (an ink or lemon pill).
  primary,

  /// An outline pill: [OutlinedButton].
  secondary,

  /// A quiet pill or text action: [TextButton] (`TextAction` builds on
  /// it).
  quiet,
}

/// The button labelled [label]: a [FilledButton], [OutlinedButton] or
/// [TextButton]. `DjlPill` and the quiet `TextAction` build on them, so the
/// helper returns the stock button inside them, the widget a test reads
/// (`tester.widget<TextButton>(action(…))`). [kind] narrows it where one
/// screen shows the same label twice (the sign-in mode switch and its
/// primary, "Create account").
Finder action(String label, {ActionKind? kind}) {
  bool matches(Widget widget) => switch (kind) {
    ActionKind.primary => widget is FilledButton,
    ActionKind.secondary => widget is OutlinedButton,
    ActionKind.quiet => widget is TextButton,
    null =>
      widget is FilledButton ||
          widget is OutlinedButton ||
          widget is TextButton,
  };
  return _outermost('action "$label"${kind == null ? '' : ' (${kind.name})'}', [
    find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate(matches),
    ),
  ]);
}

/// The chip labelled [label]: a [FilterChip]. `DjlChip` builds on
/// [FilterChip], so the helper returns that [FilterChip], the widget a test
/// reads (`tester.widget<FilterChip>(chip(…)).selected`).
Finder chip(String label) => _outermost('chip "$label"', [
  find.ancestor(of: find.text(label), matching: find.byType(FilterChip)),
]);

/// The text input labelled [label]: the [TextField] inside a `BrandField`,
/// whose label sits above it.
Finder field(String label) => _outermost('field "$label"', [
  find.descendant(
    of: find.byWidgetPredicate(
      (widget) => widget is BrandField && widget.label == label,
    ),
    matching: find.byType(TextField),
  ),
]);

/// The whole field labelled [label] with its message: a `BrandField`.
Finder fieldBlock(String label) => _outermost('field block "$label"', [
  find.byWidgetPredicate(
    (widget) => widget is BrandField && widget.label == label,
  ),
]);

/// Home's product choice labelled [label] ("Hotels", "Flights",
/// "Cars"): a tab of the `VerticalTabs` (or a segment of a
/// `VerticalSwitch`).
Finder vertical(String label) => _outermost('vertical "$label"', [
  find.descendant(
    of: find.byKey(const ValueKey('home-ticket')),
    matching: find.text(label),
  ),
  for (final type in const [VerticalTabs, VerticalSwitch])
    find.descendant(
      of: find.byType(type),
      matching: find.byWidgetPredicate(
        (widget) => widget is Pressable && widget.semanticLabel == label,
      ),
    ),
]);

/// The section labelled [label] in the section bar: a
/// [NavigationDestination] (Android), a rail destination, or an item of the
/// iOS tab capsule.
Finder tab(String label) => _outermost('tab "$label"', [
  find.widgetWithText(NavigationDestination, label),
  find.descendant(of: find.byType(NavigationRail), matching: find.text(label)),
  find.descendant(
    of: find.byType(DjlTabBar),
    matching: find.byWidgetPredicate(
      (widget) => widget is Pressable && widget.semanticLabel == label,
    ),
  ),
]);

/// Every section in the section bar (Home, Explore, My Trips and Profile).
Finder tabs() => _outermost('section tabs', [
  find.byType(NavigationDestination),
  find.descendant(
    of: find.byType(NavigationRail),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Text &&
          const [
            'Home',
            'Explore',
            'My Trips',
            'Profile',
          ].contains(widget.data),
    ),
  ),
  find.descendant(
    of: find.byType(DjlTabBar),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is Pressable &&
          const [
            'Home',
            'Explore',
            'My Trips',
            'Profile',
          ].contains(widget.semanticLabel),
    ),
  ),
]);

/// The result card whose title is [title]: a stay or fare stub card, or the
/// car results' [CarResult]. A fare card's title is its stub's carrier line,
/// drawn with its words kept together (PM decision 93), so it is matched as
/// [keptText].
Finder resultCard(String title) => _outermost('result card "$title"', [
  find.ancestor(
    of: keptText(title),
    matching: find.byWidgetPredicate(
      (widget) =>
          widget is StayStubCard ||
          widget is FareStubCard ||
          widget is CarResult,
    ),
  ),
]);

/// A screen's landmark (mobile.md 3.5): its one title text, such as "Find a
/// stay", "Hotel details" or "Checkout".
Finder landmark(String text) => find.text(text);

/// A ticket cell whose words contain [text] ("Pick-up · YYZ", "Check-in",
/// "Depart"): a `TicketCell` read as its label, a middle dot and its value
/// (as drawn, or as spoken: a drawn "Sun, Feb 14" over "2027" reads "Sun,
/// Feb 14, 2027").
Finder cell(String text) => _outermost('cell "$text"', [
  find.byWidgetPredicate((w) {
    if (w is! CompactField) return false;
    final caption = w.caption ?? '';
    if (text == 'Guests') {
      return w.icon == TravelIcons.account && w.value.contains('room');
    }
    if (text == 'Passengers ·') return w.icon == TravelIcons.guests;
    if (text == 'Drop-off time' || text == 'Drop-off date') {
      return caption.startsWith('Return · ');
    }
    if (text == 'Pick-up time' || text == 'Pick-up date') {
      return caption.startsWith('Pick-up · ');
    }
    if (const ['Pick-up', 'From', 'To'].contains(text)) return caption == text;
    return caption == text ||
        w.value.contains(text) ||
        '$caption · ${w.value}'.contains(text) ||
        (w.spoken?.contains(text) ?? false);
  }),
  find.byWidgetPredicate(
    (widget) =>
        widget is TicketCell &&
        ('${widget.label} · ${widget.value ?? widget.placeholder ?? ''}'
                .contains(text) ||
            widget.semanticLabel.contains(text)),
  ),
]);

/// The on/off control labelled [label]: the [Switch] of a labelled switch
/// row (one merged node holding the label and the switch).
Finder toggle(String label) => _outermost('toggle "$label"', [
  find.descendant(
    of: find.widgetWithText(MergeSemantics, label),
    matching: find.byType(Switch),
  ),
]);

/// The control that goes back from a pushed screen: the Material
/// [BackButton] (Android), or the glass circle with the platform's "Back"
/// tooltip (iOS).
Finder backControl() => _outermost('back control', [
  find.byType(BackButton),
  find.byTooltip('Back'),
]);

/// The status pill reading [label] (a `StatusPill`): the receipt's booking
/// status, or the refund tracker's settled pill. The tracker repeats the
/// cancelled status and the settled refund as its step labels, which this
/// finder leaves out.
Finder statusPill(String label) => _outermost('status pill "$label"', [
  find.ancestor(of: find.text(label), matching: find.byType(StatusPill)),
]);

/// The price stub on detail and checkout.
Finder priceStub() => find.byType(PriceStub);

/// A stamp's value reading [text] (a `StampRow`, "Quote expires"): the
/// stamp keeps a closing parenthetical on one line with no-break spaces
/// ("(Toronto\u00A0time)", F1d), so it is matched with those read as
/// spaces. The words are compared exactly.
Finder stampValue(String text) => find.byWidgetPredicate(
  (widget) => widget is Text && widget.data?.replaceAll('\u00A0', ' ') == text,
  description: 'stamp value "$text"',
);

/// A text reading [text] as drawn with its words kept together (PM
/// decisions 93 and 95): a price stub caption, a search stub or stub line
/// whose units are bound with no-break spaces ("1\u00A0passenger") and a
/// compact range's word joiner, or a sentence whose closing place is kept
/// whole ("(Toronto\u00A0time)"). The no-break spaces are read as spaces and
/// the word joiners dropped; the words are compared exactly. A `Text.rich`
/// is read as its plain text.
Finder keptText(String text) => find.byWidgetPredicate((widget) {
  final drawn = switch (widget) {
    Text(:final data?) => data,
    Text(:final textSpan?) => textSpan.toPlainText(),
    _ => null,
  };
  return drawn != null &&
      drawn.replaceAll('\u00A0', ' ').replaceAll('\u2060', '') == text;
}, description: 'kept text "$text"');

/// A line with a route arrow ("YYZ → BZE", "Sat, Feb 6, 10:00 → Tue, Feb
/// 9, 10:00") as `RouteText` draws it (PM decision 107): each arrow is the
/// stroke-rounded glyph, set with the words it binds as one unit, never a
/// U+2192 character. Matched on the line's words, with its no-break spaces
/// read as spaces and its word joiners dropped, as [keptText] reads them.
Finder routeText(String text) => find.byWidgetPredicate(
  (widget) =>
      widget is RouteText &&
      widget.text.replaceAll('\u00A0', ' ').replaceAll('\u2060', '') == text,
  description: 'route text "$text"',
);

/// The control that closes a picker presented as a sheet (PM decision 89):
/// the iOS sheet's "Cancel" (or "Close") text action, or the Android
/// full-screen dialog's Close.
Finder sheetDismissControl() => _outermost('sheet dismiss control', [
  find.widgetWithText(TextButton, 'Cancel'),
  find.widgetWithText(TextButton, 'Close'),
  find.byTooltip('Close'),
]);

/// The node whose spoken label is exactly [label], where a screen draws the
/// words in parts but reads them as one sentence (a fare timeline stop:
/// "Depart Sun, Feb 7, 2027 · 08:10" over a large "08:10" and its day).
/// Matched on the widget tree, so semantics need not be enabled.
Finder spoken(String label) => find.byWidgetPredicate(
  (widget) => widget is Semantics && widget.properties.label == label,
  description: 'spoken "$label"',
);

/// [finder] inside the page body (key `page-body`), leaving out the price
/// stub that repeats a total (PM decision 61). A page without that key is
/// searched whole.
Finder inPage(Finder finder) => _InPage(finder);

/// The page body every screen with a price stub keys (mobile.md 5).
const pageBodyKey = ValueKey('page-body');

/// The union of [finders], in tree order, keeping only the outermost
/// element where one match sits inside another.
Finder _outermost(String description, List<FinderBase<Element>> finders) =>
    _Union(description, finders);

class _Union extends Finder {
  _Union(this._description, this._finders);

  final String _description;
  final List<FinderBase<Element>> _finders;

  @override
  String get description => _description;

  @override
  Iterable<Element> get allCandidates {
    final found = <Element>{
      for (final finder in _finders) ...finder.evaluate(),
    };
    if (found.isEmpty) return const [];
    final ordered = collectAllElementsFrom(
      WidgetsBinding.instance.rootElement!,
      skipOffstage: false,
    ).where(found.contains);
    return [
      for (final element in ordered)
        if (!_inside(element, found)) element,
    ];
  }

  static bool _inside(Element element, Set<Element> found) {
    var nested = false;
    element.visitAncestorElements((ancestor) {
      nested = found.contains(ancestor);
      return !nested;
    });
    return nested;
  }

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) =>
      candidates;
}

class _InPage extends Finder {
  _InPage(this._finder);

  final Finder _finder;

  static final _body = find.byKey(pageBodyKey);

  @override
  String get description =>
      '${_finder.describeMatch(Plurality.many)} in the page body';

  @override
  Iterable<Element> get allCandidates => _body.evaluate().isEmpty
      ? _finder.evaluate()
      : find.descendant(of: _body, matching: _finder).evaluate();

  @override
  Iterable<Element> findInCandidates(Iterable<Element> candidates) =>
      candidates;
}
