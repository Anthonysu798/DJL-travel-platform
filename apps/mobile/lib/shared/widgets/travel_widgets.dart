import 'package:djl_travel/core/i18n.dart';
import 'dart:ui' show SemanticsValidationResult;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../core/travel_format.dart';
import '../../core/travel_icons.dart';
import '../../core/travel_palette.g.dart';
import '../../ui/glyph.dart';
import '../../ui/layout.dart' show FullBleed;
import '../../ui/documents.dart'
    show DocumentTitle, KeptBinding, KeptText, SectionHead, plainText;
import '../../ui/money.dart' show Amount, DoubleRule;
import '../../ui/tokens.dart';
import '../../ui/type.dart';

export '../../core/clock.dart' show calendarDate;
export '../../core/travel_format.dart'
    show
        formatLocalTime,
        humanDate,
        humanDay,
        instantTime,
        zonedInstantTime,
        zonePlace;

/// A task page's scrolling column: the 20 pt gutter, at most 640 wide and
/// centred on wide screens, with room under the last item.
///
/// The column runs to the bottom edge, with the bottom inset (the home
/// indicator, or the floating iOS tab capsule in the shell) inside its
/// padding rather than as a band above it, so content scrolls under the
/// floating chrome and its scroll-edge fade and the last item still clears
/// it.
///
/// With a [footer] (the price stub, or the spacer under a floating one) the
/// page's [children] form their own list, keyed [bodyKey], and the footer
/// follows it outside that key: a test that scopes a finder to the page
/// body never finds the stub. Each child keeps its own semantics node, as
/// in a plain list.
///
/// With [bleed] the gutter is applied child by child, so a [FullBleed]
/// child runs to the list's edges and takes touches there (a results chip
/// row that scrolls sideways under the screen's edges, PM decision 108);
/// every other child sits on the gutter as before.
class TravelScroll extends StatelessWidget {
  const TravelScroll({
    required this.children,
    this.footer,
    this.bodyKey,
    this.bleed = false,
    super.key,
  });
  final List<Widget> children;

  /// Inset the children one by one, so a [FullBleed] among them runs to
  /// the list's edges.
  final bool bleed;

  /// After the page body, outside [bodyKey].
  final Widget? footer;

  /// The key of the page body's list when there is a [footer].
  final Key? bodyKey;

  static const _padding = EdgeInsets.fromLTRB(
    DjlSpace.gutter,
    DjlSpace.md,
    DjlSpace.gutter,
    DjlSpace.xxl,
  );

  @override
  Widget build(BuildContext context) {
    final footer = this.footer;
    final padding = _padding.copyWith(
      bottom: _padding.bottom + MediaQuery.paddingOf(context).bottom,
    );
    final body = bleed ? padding.copyWith(left: 0, right: 0) : padding;
    final children = bleed
        ? [for (final child in this.children) _inset(child)]
        : this.children;
    // The side insets (a landscape notch) stay a safe area; the bottom inset
    // is padding inside the list.
    return SafeArea(
      top: false,
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: footer == null
              ? ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: body,
                  children: children,
                )
              : CustomScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  slivers: [
                    SliverPadding(
                      padding: body.copyWith(bottom: 0),
                      sliver: SliverList(
                        key: bodyKey,
                        delegate: SliverChildListDelegate(children),
                      ),
                    ),
                    SliverPadding(
                      padding: padding.copyWith(top: 0),
                      sliver: SliverToBoxAdapter(child: footer),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  /// [child] on the gutter, keyed as [child] is, so the list still matches
  /// it by its key when the children around it change; a [FullBleed] child
  /// as it is.
  static Widget _inset(Widget child) => child is FullBleed
      ? child
      : Padding(
          key: switch (child.key) {
            final Key key => _InsetKey(key),
            null => null,
          },
          padding: const EdgeInsets.symmetric(horizontal: DjlSpace.gutter),
          child: child,
        );
}

/// The key of a child [TravelScroll] put on the gutter: its own key,
/// wrapped.
class _InsetKey extends ValueKey<Key> {
  const _InsetKey(super.value);
}

/// A heading: [large] for a page's title (title 1, 28 / 760), otherwise a
/// task section (19 / 700, always smaller than the money it introduces).
///
/// A large heading is a [DocumentTitle] under the 1.5x title cap (PM
/// decisions 75, 82, 109 and 124): it follows the reader's size up to the
/// cap, wraps between words only, and a single word wider than the column
/// is set just small enough to fit, never below the body size. A section
/// heading keeps the same cap ([FitText.title]).
class Heading extends StatelessWidget {
  const Heading(this.text, {this.large = false, super.key});
  final String text;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    return Semantics(
      header: true,
      child: large
          // A large title keeps the 1.5x title cap (PM decisions 109 and
          // 124), fitted to its widest word.
          ? MediaQuery.withClampedTextScaling(
              maxScaleFactor: DjlType.titleScaleCap,
              child: DocumentTitle(trCopy(context, text), style: t.title1),
            )
          // A section title keeps the 1.5x title cap (PM decision 124),
          // and never renders smaller than the 13 pt labels its section
          // introduces (PM decisions 132 (19) and 134 (1)).
          : FitText(
              trCopy(context, text),
              style: t.section,
              cap: SectionHead.capFor(
                MediaQuery.textScalerOf(context),
                t.section,
                t.caption,
              ),
            ),
    );
  }
}

/// The tone of a [Notice]: neutral (Desk), positive (Success: confirmed,
/// saved, settled) or error. Lemon never marks a status.
enum NoticeTone { neutral, positive, error }

/// A notice in the region it is about, read politely when it appears.
class Notice extends StatelessWidget {
  const Notice(this.message, {this.tone = NoticeTone.neutral, super.key});
  final String message;
  final NoticeTone tone;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final (background, foreground, glyph) = switch (tone) {
      // Neutral sits on the desk of task screens: Paper with a ring.
      NoticeTone.neutral => (DjlColor.paper, DjlColor.ink, TravelIcons.info),
      NoticeTone.positive => (
        DjlColor.successSurface,
        DjlColor.success,
        TravelIcons.included,
      ),
      NoticeTone.error => (
        DjlColor.errorSurface,
        DjlColor.error,
        TravelIcons.error,
      ),
    };
    final style = t.geist(15, 560, height: 1.4, color: foreground);
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: background,
          border: djlHighContrast(context)
              ? Border.all(color: foreground)
              : null,
          borderRadius: BorderRadius.circular(DjlRadius.control),
          boxShadow: tone == NoticeTone.neutral ? DjlShadow.ring() : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LineGlyph(
              glyph,
              size: 18,
              line: style,
              color: foreground,
              strokeWidth: 1.8,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(trCopy(context, message), style: style)),
          ],
        ),
      ),
    );
  }
}

final _amountPattern = RegExp(r'^-?([A-Z]{3}) \d{1,3}(?:,\d{3})*(?:\.(\d+))?$');

/// Whether [value] is an amount as [money] formats it: the code, then the
/// grouped figure with that currency's minor digits.
bool _isAmount(String value) {
  final match = _amountPattern.firstMatch(value);
  return match != null &&
      (match[2]?.length ?? 0) == currencyMinorDigits(match[1]!);
}

/// One line of a booking's details, as a ledger: an amount sits
/// right-aligned against its label (and drops under it when they do not
/// fit, or from 130% text); any other value ("Sample Traveler", "Free until
/// …") sits under its label, left-aligned, so no screen becomes a
/// right-aligned key and value table. [emphasis] marks a binding total.
class BookingLine extends StatelessWidget {
  const BookingLine(this.label, this.value, {this.emphasis = false, super.key});
  final String label;
  final String value;
  final bool emphasis;

  @override
  Widget build(BuildContext context) {
    final t = DjlType.of(context);
    final labelStyle = emphasis
        ? t.geist(16, 680, height: 1.35)
        : t.geist(15, 450, height: 1.35, color: t.secondary);
    final Widget line;
    if (_isAmount(value)) {
      final amount = Amount(
        value,
        figure: emphasis
            ? t.geist(20, 740, height: 1.2, trackingEm: -.02)
            : t.geist(15, 580, height: 1.35),
      );
      line = djlStacks(context)
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(trCopy(context, label), style: labelStyle),
                amount,
              ],
            )
          : Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: 12,
              children: [
                Text(trCopy(context, label), style: labelStyle),
                amount,
              ],
            );
    } else {
      line = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            trCopy(context, label),
            style: t.geist(13, 560, height: 1.3, color: t.secondary),
          ),
          const SizedBox(height: 2),
          // A closing "(Toronto time)" is kept whole on a line, read as the
          // exact words (PM decision 95).
          KeptText(
            trCopy(context, value),
            semanticsLabel: trCopy(context, plainText(value)),
            style: t.geist(15.5, emphasis ? 680 : 520, height: 1.4),
            binding: KeptBinding.sentence,
            plainWhenSafe: true,
          ),
        ],
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: SizedBox(width: double.infinity, child: line),
    );
  }
}

/// A chosen travel date as "Sat, Feb 6, 2027", the same on every screen.
String dateLabel(BuildContext context, DateTime date) => humanDay(date);

/// [minor] units of [currency] as the web's `money()` writes them
/// (apps/web/src/lib/format.ts: `Intl.NumberFormat("en-CA", {style:
/// "currency", currencyDisplay: "code"})`, PM decision 125 (2)): the ISO
/// code, a space, then the figure with en-CA digit grouping and the
/// currency's own number of minor digits: "USD 1,754.00", "CAD 0.05",
/// "JPY 175,400", "KWD 1.754"; a negative amount leads with its sign
/// ("-USD 5.00").
///
/// This is the app's one money formatter: every amount on every surface and
/// in every spoken label comes from it. The web separates code and figure
/// with a no-break space (U+00A0); the app draws a plain space, which
/// [Amount] sets as its own span and the kept-text rules bind where a line
/// must not break there (PM decision 93).
String money(int minor, String currency) {
  final digits = currencyMinorDigits(currency);
  var unit = 1;
  for (var i = 0; i < digits; i++) {
    unit *= 10;
  }
  final whole = minor.abs() ~/ unit;
  final fraction = minor.abs() % unit;
  final figure = digits == 0
      ? _grouped(whole)
      : '${_grouped(whole)}.${fraction.toString().padLeft(digits, '0')}';
  return '${minor < 0 ? '-' : ''}$currency $figure';
}

/// The digits after the decimal point an amount in [currency] carries, as
/// the web's `Intl` resolves them (ISO 4217 through CLDR): none for the yen
/// and its kind, three for the dinars, two for every other code.
int currencyMinorDigits(String currency) => _noMinorDigits.contains(currency)
    ? 0
    : _threeMinorDigits.contains(currency)
    ? 3
    : 2;

/// The codes `Intl.NumberFormat("en-CA")` formats with no minor digits.
const _noMinorDigits = {
  'AFN', 'ALL', 'BIF', 'CLP', 'COP', 'DJF', 'GNF', 'HUF', 'IDR', 'IQD', //
  'IRR', 'ISK', 'JPY', 'KMF', 'KPW', 'KRW', 'LAK', 'LBP', 'MGA', 'MMK', //
  'PYG', 'RWF', 'SLL', 'SOS', 'SYP', 'UGX', 'VND', 'VUV', 'XAF', 'XOF', //
  'XPF', 'YER',
};

/// The codes `Intl.NumberFormat("en-CA")` formats with three minor digits.
const _threeMinorDigits = {'BHD', 'JOD', 'KWD', 'LYD', 'OMR', 'TND'};

/// [value] with en-CA grouping: a comma between each group of three digits.
String _grouped(int value) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write(',');
    out.write(digits[i]);
  }
  return out.toString();
}

Future<DateTime?> pickTravelDate(
  BuildContext context, {
  required DateTime initial,
  required DateTime first,
}) {
  final last = DateTime(first.year + 2, first.month, first.day);
  final current = initial.isBefore(first) ? first : initial;
  final barrier = Theme.of(context).colorScheme.scrim.withValues(alpha: .55);
  if (Theme.of(context).platform != TargetPlatform.iOS) {
    return showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: current,
      barrierColor: barrier,
      firstDate: first,
      lastDate: last,
    );
  }
  var selected = current;
  return showCupertinoModalPopup<DateTime>(
    context: context,
    useRootNavigator: false,
    barrierDismissible: true,
    barrierColor: barrier,
    builder: (sheetContext) => DecoratedBox(
      decoration: const BoxDecoration(
        color: DjlColor.paper,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(DjlRadius.ticket),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              onPressed: () => Navigator.pop(sheetContext, selected),
              child: Text(trCopy(context, 'Use selected date')),
            ),
            SizedBox(
              height: 224,
              child: CupertinoDatePicker(
                mode: CupertinoDatePickerMode.date,
                minimumDate: first,
                maximumDate: last,
                initialDateTime: current,
                backgroundColor: DjlColor.paper,
                selectionOverlayBuilder:
                    (context, {required columnCount, required selectedIndex}) =>
                        CupertinoPickerDefaultSelectionOverlay(
                          background: DjlColor.lemon.withValues(alpha: .6),
                          capStartEdge: selectedIndex == 0,
                          capEndEdge: selectedIndex == columnCount - 1,
                        ),
                onDateTimeChanged: (value) => selected = value,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class AdaptivePair extends StatelessWidget {
  const AdaptivePair({required this.first, required this.second, super.key});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 270 ||
            MediaQuery.textScalerOf(context).scale(14) > 21) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [first, const SizedBox(height: 8), second],
          );
        }
        return Row(
          children: [
            Expanded(child: first),
            const SizedBox(width: 8),
            Expanded(child: second),
          ],
        );
      },
    );
  }
}

class DateControl extends StatelessWidget {
  const DateControl({
    required this.label,
    required this.date,
    required this.onPressed,
    this.focusNode,
    this.error,
    super.key,
  });
  final String label;
  final DateTime date;
  final VoidCallback? onPressed;
  final FocusNode? focusNode;

  /// The message shown under this control, or null when it is valid. While
  /// set, the control gets the red error outline and carries the message in
  /// its own semantics.
  final String? error;

  @override
  Widget build(BuildContext context) {
    return InvalidControlSemantics(
      error: error,
      child: OutlinedButton(
        onPressed: onPressed,
        focusNode: focusNode,
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(DjlRadius.control)),
          ),
          side: errorOutline(error),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              trCopy(context, label),
              style: DjlType.of(context).ticketLabel.copyWith(
                color: error == null ? null : DjlColor.error,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              trCopy(context, dateLabel(context, date)),
              style: DjlType.of(context).geist(16, 650, height: 1.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// The outline of a button-like field control (dates, airports) that is in
/// error: the same 2px error red a text field uses. Null keeps the themed
/// outline.
BorderSide? errorOutline(String? error) => error == null
    ? null
    : const BorderSide(color: TravelPalette.error, width: 2);

/// Ties a field message shown under a button-like control to the control
/// itself. A text field announces its own error; a button does not, so a
/// screen reader user focused on "Check-in" would otherwise not hear why the
/// search was refused. While [error] is set, the control is marked invalid
/// and reads the message as its hint ("Error: …"), the platform equivalent
/// of aria-invalid with aria-describedby on the web.
class InvalidControlSemantics extends StatelessWidget {
  const InvalidControlSemantics({
    required this.error,
    required this.child,
    super.key,
  });

  final String? error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final error = this.error;
    // The wrapper is present whether or not there is an error, so showing a
    // message never rebuilds the control and never drops its focus.
    return MergeSemantics(
      child: Semantics(
        validationResult: error == null
            ? SemanticsValidationResult.none
            : SemanticsValidationResult.invalid,
        hint: trCopy(context, error == null ? null : 'Error: $error'),
        child: child,
      ),
    );
  }
}

class StayPrice extends StatelessWidget {
  const StayPrice({
    required this.payNow,
    required this.payAtProperty,
    required this.currency,
    this.onlineLabel = 'Pay now',
    super.key,
  });

  final int payNow;
  final int payAtProperty;
  final String currency;
  final String onlineLabel;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        BookingLine(onlineLabel, money(payNow, currency)),
        BookingLine('Pay at property', money(payAtProperty, currency)),
        const SizedBox(height: 6),
        const DoubleRule(),
        const SizedBox(height: 4),
        BookingLine(
          'Stay total',
          money(payNow + payAtProperty, currency),
          emphasis: true,
        ),
      ],
    );
  }
}

/// A whole result card as one button: it scales to 0.98 while pressed
/// (static under reduced motion) and reads its content as one node.
class OfferButton extends StatefulWidget {
  const OfferButton({required this.onTap, required this.child, super.key});

  final VoidCallback onTap;
  final Widget child;

  @override
  State<OfferButton> createState() => _OfferButtonState();
}

class _OfferButtonState extends State<OfferButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down && !DjlMotion.reduced(context)
              ? DjlMotion.cardPressScale
              : 1,
          duration: DjlMotion.press,
          curve: DjlMotion.ease,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (down) {
              if (mounted && down != _down) setState(() => _down = down);
            },
            borderRadius: BorderRadius.circular(DjlRadius.card),
            excludeFromSemantics: true,
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
